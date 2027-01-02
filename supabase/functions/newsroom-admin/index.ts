// Backend of admin.instanews.live/admin and of phone notifications.
//
// Public actions:   login, subscribe, unsubscribe
// Admin session:    status, fetch-news, publish, discard, notify, settle-report
// Database cron:    tick (x-cron-secret), when an hour has passed since the
//                   last update, whether that one was manual or automatic
// Newsroom:         highlight (x-newsroom-key), the story of the hour
//
// verify_jwt is off: readers have no accounts and the admin signs in here.

import { createClient } from "npm:@supabase/supabase-js@2.80.0";
import webpush from "npm:web-push@3.6.7";

const REPO = "GANTLA-RAVIKUMAR/pulseswipe";
const WORKFLOW = "daily-newsroom.yml";
const SITE = "https://instanews.live";
const ORIGINS = [SITE, "https://admin.instanews.live"];
const SESSION_HOURS = 24 * 7;
const CATEGORIES = ["local", "stock", "sports", "movies", "tech", "jobs"];

const env = (name: string) => Deno.env.get(name) ?? "";

function serviceKey(): string {
  try {
    const keys = JSON.parse(env("SUPABASE_SECRET_KEYS"));
    if (keys.default) return keys.default;
  } catch { /* older projects only have the variable below */ }
  return env("SUPABASE_SERVICE_ROLE_KEY");
}

const db = createClient(env("SUPABASE_URL"), serviceKey(), {
  auth: { persistSession: false, autoRefreshToken: false },
});

class Refusal extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

// deno-lint-ignore no-explicit-any
function must<T>(result: { data: T; error: any }): T {
  if (result.error) throw new Error(result.error.message);
  return result.data;
}

// -- Admin session ----------------------------------------------------------

const utf8 = new TextEncoder();

async function hmac(text: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    utf8.encode(env("ADMIN_SESSION_SECRET")),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const bytes = new Uint8Array(await crypto.subtle.sign("HMAC", key, utf8.encode(text)));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

/** Compares through HMAC, so timing reveals nothing about either value. */
async function same(a: string, b: string): Promise<boolean> {
  return (await hmac(a)) === (await hmac(b));
}

async function login(username: string, password: string, ip: string) {
  if (!env("ADMIN_SESSION_SECRET") || !env("ADMIN_PASSWORD")) {
    throw new Refusal(503, "Admin login is not configured yet.");
  }
  const since = new Date(Date.now() - 15 * 60_000).toISOString();
  const failures = must(
    await db.from("admin_login_failures").select("ip").gte("at", since).limit(200),
  ) as { ip: string }[];
  if (failures.filter((f) => f.ip === ip).length >= 5 || failures.length >= 50) {
    throw new Refusal(429, "Too many wrong attempts. Try again in 15 minutes.");
  }
  const userOk = await same(username.trim().toLowerCase(), env("ADMIN_USERNAME").toLowerCase());
  const passwordOk = await same(password, env("ADMIN_PASSWORD"));
  if (!userOk || !passwordOk) {
    must(await db.from("admin_login_failures").insert({ ip }));
    throw new Refusal(401, "Wrong username or password.");
  }
  const expires = Date.now() + SESSION_HOURS * 3_600_000;
  return { token: `${expires}.${await hmac(`session:${expires}:${env("ADMIN_PASSWORD")}`)}` };
}

async function requireAdmin(req: Request) {
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer /, "");
  const [expires, signature] = token.split(".");
  if (
    !signature || !env("ADMIN_SESSION_SECRET") || !(Number(expires) > Date.now()) ||
    !(await same(signature, await hmac(`session:${expires}:${env("ADMIN_PASSWORD")}`)))
  ) {
    throw new Refusal(401, "Please sign in again.");
  }
}

// -- Newsroom ---------------------------------------------------------------

async function github(path: string, body?: unknown) {
  const token = env("GITHUB_NEWSROOM_TOKEN");
  const response = await fetch(`https://api.github.com/repos/${REPO}/actions/${path}`, {
    method: body ? "POST" : "GET",
    headers: {
      accept: "application/vnd.github+json",
      "user-agent": "instanews-newsroom",
      "x-github-api-version": "2022-11-28",
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!response.ok) {
    console.error("GitHub", path, response.status, (await response.text()).slice(0, 300));
    throw new Refusal(502, `GitHub refused the request (${response.status}).`);
  }
  return response.status === 204 ? null : await response.json().catch(() => null);
}

async function startNewsroom(perCategory: number, trigger: "manual" | "auto") {
  if (!env("GITHUB_NEWSROOM_TOKEN")) {
    throw new Refusal(503, "The GitHub key is not connected yet.");
  }
  // One winner when a click and the timer meet, or on a double click.
  const started = must(
    await db.rpc("claim_newsroom_run", { p_trigger: trigger }),
  ) as boolean;
  if (!started) throw new Refusal(409, "An update was started just now. Give it a minute.");
  await github(`workflows/${WORKFLOW}/dispatches`, {
    ref: "main",
    // By hand: wait for the admin to publish. Timer: straight to readers.
    inputs: { per_category: String(perCategory), draft: String(trigger === "manual") },
  });
}

async function status() {
  const weekAgo = new Date(Date.now() - 7 * 86_400_000).toISOString();
  const [state, recent, waiting, feed, phones, reports, runs] = await Promise.all([
    db.from("newsroom_state").select("last_started_at,last_trigger,next_due_at").single(),
    db.from("news_cards")
      .select("id,headline,summary,category,added_at,image_url")
      .like("id", "auto-%").is("archived_at", null).eq("draft", false)
      .order("added_at", { ascending: false }).order("v_score", { ascending: false }).limit(25),
    db.from("news_cards")
      .select("id,headline,summary,category,added_at,image_url,source_url,source_tag,author_name,author_handle,location")
      .eq("draft", true).is("archived_at", null)
      .order("added_at", { ascending: false }).order("v_score", { ascending: false }).limit(100),
    db.from("news_cards").select("category").is("archived_at", null).eq("draft", false).gte("created_at", weekAgo).limit(1000),
    db.from("push_subscriptions").select("endpoint", { count: "exact", head: true }),
    db.from("reports")
      .select("target_type,target_id,card_id,reason,details,content,author_handle,created_at")
      .is("settled_at", null).order("created_at", { ascending: false }).limit(200),
    github(`workflows/${WORKFLOW}/runs?per_page=6`).catch(() => null),
  ]);
  const stories = must(recent) as { added_at: string }[];
  const inFeed = must(feed) as { category: string }[];
  const last = stories[0]?.added_at ?? null;
  return {
    now: new Date().toISOString(),
    connected: Boolean(env("GITHUB_NEWSROOM_TOKEN")),
    lastUpdate: last,
    lastUpdateCount: last
      ? stories.filter((s) => Math.abs(Date.parse(s.added_at) - Date.parse(last)) < 60_000).length
      : 0,
    nextUpdate: must(state)!.next_due_at,
    lastStartedAt: must(state)!.last_started_at,
    lastTrigger: must(state)!.last_trigger,
    feed: Object.fromEntries(CATEGORIES.map((c) => [c, inFeed.filter((r) => r.category === c).length])),
    phones: phones.count ?? 0,
    stories,
    drafts: must(waiting),
    reports: groupReports(must(reports) as Report[]),
    // deno-lint-ignore no-explicit-any
    runs: (runs?.workflow_runs ?? []).map((r: any) => ({
      status: r.status,
      conclusion: r.conclusion,
      startedAt: r.run_started_at,
      finishedAt: r.updated_at,
    })),
  };
}

/** Publishes or throws away waiting stories; returns how many. */
async function settleDrafts(ids: unknown, publish: boolean): Promise<number> {
  const list = Array.isArray(ids) ? ids.map(String).slice(0, 100) : [];
  if (!list.length) throw new Refusal(400, "Choose at least one story.");
  const now = new Date().toISOString();
  const changed = must(
    await db.from("news_cards")
      // Thrown away stories stay archived, so they are never fetched again.
      .update(publish ? { draft: false, added_at: now } : { archived_at: now })
      .in("id", list).eq("draft", true).is("archived_at", null).select("id"),
  ) as unknown[];
  if (publish && changed.length) {
    // Pages for shared links, and the other languages; the next hourly run
    // makes them if this fails.
    for (const work of ["deploy-web.yml", "translate.yml"]) {
      await github(`workflows/${work}/dispatches`, { ref: "main" })
        .catch((error) => console.error(work, String(error)));
    }
  }
  return changed.length;
}

// -- Reports ----------------------------------------------------------------

type Report = {
  target_type: string;
  target_id: string;
  card_id: string;
  reason: string;
  details: string | null;
  content: string;
  author_handle: string;
  created_at: string;
};

/** One entry per reported thing, most reported first. */
function groupReports(rows: Report[]) {
  const things = new Map<string, {
    type: string; id: string; cardId: string; content: string; author: string; latest: string;
    count: number; reasons: Record<string, number>; details: string[];
  }>();
  for (const r of rows) {
    const key = `${r.target_type}:${r.target_id}`;
    const thing = things.get(key) ?? {
      type: r.target_type, id: r.target_id, cardId: r.card_id, content: r.content,
      author: r.author_handle, latest: r.created_at, count: 0, reasons: {}, details: [],
    };
    thing.count++;
    thing.reasons[r.reason] = (thing.reasons[r.reason] ?? 0) + 1;
    if (r.details && thing.details.length < 10) thing.details.push(r.details);
    things.set(key, thing);
  }
  return [...things.values()].sort((a, b) => b.count - a.count || b.latest.localeCompare(a.latest));
}

/** Takes the reported thing down, or keeps it; either way the report is done. */
async function settleReport(type: string, id: string, remove: boolean) {
  const now = new Date().toISOString();
  if (type !== "post" && type !== "comment") throw new Refusal(400, "Unknown report.");
  if (remove && type === "comment") {
    must(await db.from("card_comments").delete().eq("id", id).select("id"));
  } else if (remove) {
    // Hidden from every reader, and never fetched or published again.
    must(await db.from("news_cards").update({ draft: true, archived_at: now }).eq("id", id).select("id"));
  }
  const settled = must(
    await db.from("reports").update({ settled_at: now, removed: remove })
      .eq("target_type", type).eq("target_id", id).is("settled_at", null).select("id"),
  ) as unknown[];
  return { count: settled.length };
}

// -- Notifications ----------------------------------------------------------

/** Only real browser push services: this server posts to the address. */
function isPushService(endpoint: string): boolean {
  try {
    const url = new URL(endpoint);
    return url.protocol === "https:" && [
      "fcm.googleapis.com",
      "push.apple.com",
      "push.services.mozilla.com",
      "notify.windows.com",
    ].some((host) => url.hostname === host || url.hostname.endsWith(`.${host}`));
  } catch {
    return false;
  }
}

// deno-lint-ignore no-explicit-any
async function subscribe(subscription: any) {
  const endpoint = String(subscription?.endpoint ?? "");
  const p256dh = String(subscription?.keys?.p256dh ?? "");
  const auth = String(subscription?.keys?.auth ?? "");
  if (
    endpoint.length > 1000 || !isPushService(endpoint) ||
    !/^[\w-]{80,100}=*$/.test(p256dh) || !/^[\w-]{16,40}=*$/.test(auth)
  ) {
    throw new Refusal(400, "Not a valid push subscription.");
  }
  must(await db.from("push_subscriptions").upsert({ endpoint, p256dh, auth }));
}

async function notify(title: string, body: string, cardId: string | null, image?: string) {
  title = title.trim().slice(0, 100);
  body = body.trim().slice(0, 240);
  if (!title) throw new Refusal(400, "Write a title first.");
  const minuteAgo = new Date(Date.now() - 30_000).toISOString();
  const again = must(
    await db.from("notifications").select("id").eq("title", title).gte("created_at", minuteAgo).limit(1),
  ) as unknown[];
  if (again.length) throw new Refusal(409, "This notification was already sent just now.");

  // Phones with the app open show this one at once; it also stays in the bell list.
  must(await db.from("notifications").insert({ kind: "news", title, body, target_id: cardId }));

  webpush.setVapidDetails(SITE, env("VAPID_PUBLIC_KEY"), env("VAPID_PRIVATE_KEY"));
  const payload = JSON.stringify({
    title,
    body,
    url: cardId ? `${SITE}/?news=${encodeURIComponent(cardId)}` : `${SITE}/`,
    image,
  });
  let sent = 0, failed = 0;
  const gone: string[] = [];
  for (let from = 0;; from += 500) {
    const page = must(
      await db.from("push_subscriptions").select("endpoint,p256dh,auth")
        .order("endpoint").range(from, from + 499),
    ) as { endpoint: string; p256dh: string; auth: string }[];
    for (let i = 0; i < page.length; i += 50) {
      await Promise.all(page.slice(i, i + 50).map(async (s) => {
        try {
          await webpush.sendNotification(
            { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
            payload,
            { TTL: 12 * 3600, urgency: "high", timeout: 10_000 },
          );
          sent++;
        } catch (error) {
          const code = (error as { statusCode?: number }).statusCode;
          if (code === 404 || code === 410) gone.push(s.endpoint);
          else {
            failed++;
            console.error("Push failed", new URL(s.endpoint).hostname, code ?? String(error));
          }
        }
      }));
    }
    if (page.length < 500) break;
  }
  for (let i = 0; i < gone.length; i += 50) {
    must(await db.from("push_subscriptions").delete().in("endpoint", gone.slice(i, i + 50)));
  }
  return { sent, failed, removed: gone.length };
}

// Automatic notifications: more than this and people block them for good.
const HIGHLIGHTS_PER_DAY = 6;
const HIGHLIGHT_GAP_HOURS = 2;
const HIGHLIGHT_FROM = 7, HIGHLIGHT_UNTIL = 22; // o'clock in India

/** Sends the newsroom's pick, unless it is night or one went out recently. */
async function highlight(title: string, body: string, cardId: string) {
  const hour = new Date(Date.now() + 5.5 * 3_600_000).getUTCHours();
  if (hour < HIGHLIGHT_FROM || hour >= HIGHLIGHT_UNTIL) return { skipped: "night in India" };
  const dayAgo = new Date(Date.now() - 24 * 3_600_000).toISOString();
  // Ones sent by hand on the admin site count too.
  const recent = must(
    await db.from("notifications").select("created_at").eq("kind", "news")
      .gte("created_at", dayAgo).order("created_at", { ascending: false }).limit(50),
  ) as { created_at: string }[];
  if (recent.length >= HIGHLIGHTS_PER_DAY) return { skipped: "enough for today" };
  if (recent[0] && Date.now() - Date.parse(recent[0].created_at) < (HIGHLIGHT_GAP_HOURS * 60 - 5) * 60_000) {
    return { skipped: "one was sent recently" };
  }
  const card = must(
    await db.from("news_cards").select("image_url").eq("id", cardId)
      .eq("draft", false).is("archived_at", null).maybeSingle(),
  ) as { image_url: string | null } | null;
  if (!card) throw new Refusal(404, "No such story.");
  // The JPEG that automation/run_newsroom.py keeps beside each photo.
  const image = card.image_url?.replace(/(\/newsroom\/[0-9a-f]+)\.webp$/, "$1-share.jpg");
  return await notify(title, body, cardId, image ?? undefined);
}

// -- Entry ------------------------------------------------------------------

// deno-lint-ignore no-explicit-any
async function handle(req: Request, body: any): Promise<unknown> {
  switch (body.action) {
    case "login": {
      const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || "unknown";
      return await login(String(body.username ?? ""), String(body.password ?? ""), ip.slice(0, 60));
    }
    case "subscribe":
      await subscribe(body.subscription);
      return { ok: true };
    case "unsubscribe":
      must(await db.from("push_subscriptions").delete().eq("endpoint", String(body.endpoint ?? "")));
      return { ok: true };
    case "tick": {
      const secret = req.headers.get("x-cron-secret") ?? "";
      const known = secret &&
        must(await db.rpc("is_newsroom_cron_secret", { p_secret: secret }));
      if (!known) throw new Refusal(401, "Not allowed.");
      await startNewsroom(1, "auto");
      return { ok: true };
    }
    case "highlight": {
      const key = req.headers.get("x-newsroom-key") ?? "";
      if (!key || !(await same(key, serviceKey()))) throw new Refusal(401, "Not allowed.");
      return await highlight(
        String(body.title ?? ""),
        String(body.body ?? ""),
        String(body.cardId ?? "").slice(0, 100),
      );
    }
  }
  await requireAdmin(req);
  switch (body.action) {
    case "status":
      return await status();
    case "fetch-news": {
      const count = Math.min(5, Math.max(1, Math.round(Number(body.perCategory) || 1)));
      await startNewsroom(count, "manual");
      return { ok: true };
    }
    case "publish":
      return { count: await settleDrafts(body.ids, true) };
    case "discard":
      return { count: await settleDrafts(body.ids, false) };
    case "settle-report":
      return await settleReport(String(body.type ?? ""), String(body.id ?? "").slice(0, 100), body.remove === true);
    case "notify":
      return await notify(
        String(body.title ?? ""),
        String(body.body ?? ""),
        body.cardId ? String(body.cardId).slice(0, 100) : null,
      );
  }
  throw new Refusal(400, "Unknown action.");
}

Deno.serve(async (req) => {
  const origin = req.headers.get("origin") ?? "";
  const headers = {
    "access-control-allow-origin": ORIGINS.includes(origin) ? origin : SITE,
    "access-control-allow-headers": "authorization, content-type, apikey",
    "access-control-allow-methods": "POST",
    "cache-control": "no-store",
    vary: "origin",
  };
  if (req.method === "OPTIONS") return new Response(null, { headers });
  try {
    if (req.method !== "POST") throw new Refusal(405, "POST only.");
    const text = await req.text();
    if (text.length > 10_000) throw new Refusal(413, "Too large.");
    let body;
    try {
      body = JSON.parse(text);
    } catch {
      throw new Refusal(400, "Invalid JSON.");
    }
    return Response.json(await handle(req, body ?? {}), { headers });
  } catch (error) {
    if (error instanceof Refusal) {
      return Response.json({ error: error.message }, { status: error.status, headers });
    }
    console.error(error);
    return Response.json({ error: "Something went wrong. Try again." }, { status: 500, headers });
  }
});
