// Creates reader accounts with a username and a password: no email, phone
// number or one-time code.
//
// Supabase signs people in by email, so each account gets a made-up address
// that never receives mail. Letting readers type a real one without checking
// it would let anybody register somebody else's address and share the account
// when the owner later uses "Continue with Google".
//
// Logging in happens in the app (public.login_id + password sign-in).
// verify_jwt is off: people signing up have no session yet.

import { createClient } from "npm:@supabase/supabase-js@2.80.0";

const ORIGINS = ["https://instanews.live", "http://localhost:8790"];
const DOMAIN = "users.instanews.live";
// Mobile networks put many people behind one address.
const PER_ADDRESS_HOUR = 20;
const PER_DAY = 1000;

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

/** Codes the app has words for. */
class Refusal extends Error {
  constructor(readonly status: number, readonly code: string) {
    super(code);
  }
}

async function addressKey(req: Request): Promise<string> {
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim();
  const bytes = new Uint8Array(
    await crypto.subtle.digest("SHA-256", new TextEncoder().encode(serviceKey() + ip)),
  );
  return Array.from(bytes.slice(0, 12), (b) => b.toString(16).padStart(2, "0")).join("");
}

async function countSignups(since: number, address?: string): Promise<number> {
  let query = db.from("account_signups").select("id", { count: "exact", head: true })
    .gte("at", new Date(Date.now() - since).toISOString());
  if (address) query = query.eq("address", address);
  const { count, error } = await query;
  if (error) throw new Error(error.message);
  return count ?? 0;
}

async function signUp(body: Record<string, unknown>, address: string) {
  const username = String(body.username ?? "").trim().replace(/^@/, "").toLowerCase();
  const password = String(body.password ?? "");
  const name = String(body.name ?? "").replace(/\s+/g, " ").trim().slice(0, 60) || username;
  if (
    !/^[a-z][a-z0-9._&]{2,19}$/.test(username) || /[._&]{2,}/.test(username) || /[._]$/.test(username)
  ) throw new Refusal(400, "username_bad");
  // 72 bytes is all the password hash looks at.
  if (password.length < 8 || new TextEncoder().encode(password).length > 72) {
    throw new Refusal(400, "password_short");
  }
  if (password.toLowerCase() === username) throw new Refusal(400, "password_same");

  if (
    await countSignups(3_600_000, address) >= PER_ADDRESS_HOUR ||
    await countSignups(86_400_000) >= PER_DAY
  ) throw new Refusal(429, "try_later");

  const taken = await db.from("profiles").select("id").eq("handle_normalized", `@${username}`).limit(1);
  if (taken.error) throw new Error(taken.error.message);
  if (taken.data.length) throw new Refusal(409, "username_taken");

  const email = `${crypto.randomUUID()}@${DOMAIN}`;
  const created = await db.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { name },
  });
  if (created.error) {
    if (created.error.code === "weak_password") throw new Refusal(400, "password_short");
    throw new Error(created.error.message);
  }
  const id = created.data.user.id;
  const profile = await db.from("profiles").insert({ id, auth_uid: id, name, handle: `@${username}` });
  if (profile.error) {
    await db.auth.admin.deleteUser(id);
    if (profile.error.code === "23505") throw new Refusal(409, "username_taken");
    // The database's own rules: reserved and abusive names.
    if (["22023", "23514"].includes(profile.error.code)) throw new Refusal(400, "username_refused");
    throw new Error(profile.error.message);
  }
  await db.from("account_signups").insert({ address });
  return { email };
}

Deno.serve(async (req) => {
  const origin = req.headers.get("origin") ?? "";
  const headers = {
    "content-type": "application/json",
    "cache-control": "no-store",
    "access-control-allow-origin": ORIGINS.includes(origin) ? origin : ORIGINS[0],
    "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
    vary: "origin",
  };
  if (req.method === "OPTIONS") return new Response(null, { headers });
  try {
    if (req.method !== "POST") throw new Refusal(405, "try_later");
    const text = await req.text();
    if (text.length > 2000) throw new Refusal(413, "try_later");
    let body;
    try {
      body = JSON.parse(text);
    } catch {
      throw new Refusal(400, "try_later");
    }
    return new Response(JSON.stringify(await signUp(body ?? {}, await addressKey(req))), { headers });
  } catch (error) {
    if (error instanceof Refusal) {
      return new Response(JSON.stringify({ error: error.code }), { status: error.status, headers });
    }
    console.error(error);
    return new Response(JSON.stringify({ error: "try_later" }), { status: 500, headers });
  }
});
