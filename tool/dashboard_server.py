#!/usr/bin/env python3
"""Local-only PulseSwipe dashboard.

Serves http://127.0.0.1:8000 with live status for every API this
project uses. Keys are read from .env.local on THIS machine and are
never sent to the browser — the page only receives status codes,
counts, and short details. Nothing here is deployed/published.

Opened on this PC (localhost) it needs no password. Any other way in,
such as admin.instanews.live through a Cloudflare Tunnel, requires HTTP
Basic Auth. Credentials are the randomly
generated ADMIN_USERNAME / ADMIN_PASSWORD in .env.local — created
on first run if missing — with constant-time comparison and a
5-failures/15-minutes lockout per IP.

Run:  python tool/dashboard_server.py
Open: http://localhost:8000
"""

import argparse
import base64
import hmac
import json
import os
import re
import subprocess
import threading
import time
import sys
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import hashlib
from datetime import datetime, timezone
from urllib.parse import parse_qs, urlparse

import secrets
import string

import requests

ROOT = Path(__file__).resolve().parent.parent
HTML_PATH = ROOT / "tool" / "dashboard.html"
REPO = "GANTLA-RAVIKUMAR/pulseswipe"


def load_env():
    env = {}
    path = ROOT / ".env.local"
    if path.exists():
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                env[key.strip()] = value.strip().strip('"').strip("'")
    return env


# --- Admin Basic Auth credentials (generated once, stored in .env.local) ---
def _load_or_create_admin_credentials():
    env = load_env()
    user = (env.get("ADMIN_USERNAME") or "").strip()
    password = (env.get("ADMIN_PASSWORD") or "").strip()
    if user and password:
        return user, password
    user = "ops_" + "".join(
        secrets.choice(string.ascii_lowercase + string.digits) for _ in range(12)
    )
    alphabet = string.ascii_letters + string.digits + "!@#$%^&*-_"
    password = "".join(secrets.choice(alphabet) for _ in range(28))
    try:
        with open(ROOT / ".env.local", "a", encoding="utf-8") as fh:
            fh.write(f"\nADMIN_USERNAME={user}\nADMIN_PASSWORD={password}\n")
    except OSError:
        pass
    return user, password


ADMIN_USERNAME, ADMIN_PASSWORD = _load_or_create_admin_credentials()

_AUTH_FAILS = {}
_AUTH_LOCK = threading.Lock()


def _auth_blocked(ip):
    now = time.time()
    with _AUTH_LOCK:
        attempts = [t for t in _AUTH_FAILS.get(ip, []) if now - t < 900]
        if attempts:
            _AUTH_FAILS[ip] = attempts
        elif ip in _AUTH_FAILS:
            del _AUTH_FAILS[ip]
        return len(attempts) >= 5


def _auth_record(ip, ok):
    with _AUTH_LOCK:
        if ok:
            _AUTH_FAILS.pop(ip, None)
        else:
            _AUTH_FAILS.setdefault(ip, []).append(time.time())


# Serialize CLI subprocesses: gh/gddy share the Windows credential
# store, and parallel calls intermittently fail to read it.
_CLI_LOCK = threading.Lock()


def run_cmd(args, env, timeout=30):
    full_env = dict(os.environ)
    orig_path = next(
        (v for k, v in full_env.items() if k.lower() == "path"), ""
    )
    if sys.platform == "win32":
        for key in list(full_env):
            if key.lower() == "path":
                del full_env[key]
        local_app_data = os.environ.get("LOCALAPPDATA", "")
        gddy_dir = Path(local_app_data) / "Programs" / "gddy" if local_app_data else None
        if gddy_dir and gddy_dir.exists():
            full_env["Path"] = f"{gddy_dir}{os.pathsep}{orig_path}"
            if args and args[0] == "gddy":
                candidate = gddy_dir / "gddy.exe"
                if candidate.exists():
                    args = [str(candidate), *args[1:]]
        else:
            full_env["Path"] = orig_path
    full_env.update({k: v for k, v in env.items() if v})
    with _CLI_LOCK:
        proc = subprocess.run(
            args, capture_output=True, text=True, timeout=timeout, env=full_env,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
    return proc.returncode, (proc.stdout or "") + (proc.stderr or "")


def result(name, status, detail, extra=None):
    return {"name": name, "status": status, "detail": detail, "extra": extra or {}}


def check_supabase(env):
    url = env.get("SUPABASE_URL", "").rstrip("/")
    key = env.get("SUPABASE_PUBLISHABLE_KEY", "")
    if not url or not key:
        return result("Supabase", "warn", "URL / publishable key missing in .env.local")
    if key.startswith("sb_secret_"):
        return result("Supabase", "down", "ERROR: secret key in client config — never allowed")
    headers = {"apikey": key, "Prefer": "count=exact"}
    try:
        counts = {}
        for table in ("news_cards", "profiles"):
            resp = requests.get(f"{url}/rest/v1/{table}?select=id", headers=headers, timeout=15)
            if resp.status_code != 200:
                return result("Supabase", "down", f"{table} HTTP {resp.status_code}")
            content_range = resp.headers.get("Content-Range", "")
            counts[table] = content_range.split("/")[-1] if "/" in content_range else "?"
        latest = requests.get(
            f"{url}/rest/v1/news_cards",
            params={"select": "headline,author_handle", "order": "created_at.desc", "limit": "1"},
            headers={"apikey": key},
            timeout=15,
        ).json()
        latest_line = (
            f"Latest: {latest[0]['headline'][:70]} (@{latest[0]['author_handle'].lstrip('@')})"
            if latest
            else "No cards yet"
        )
        return result(
            "Supabase",
            "ok",
            f"HTTP 200 · news_cards={counts.get('news_cards')} · profiles={counts.get('profiles')}",
            {"latest": latest_line, "project_url": url},
        )
    except Exception as exc:
        return result("Supabase", "down", f"Request failed ({type(exc).__name__})")


def check_gemini(env):
    key = env.get("GEMINI_API_KEY", "")
    if not key:
        return result("Gemini (newsroom)", "warn", "GEMINI_API_KEY missing in .env.local")
    try:
        resp = requests.get(
            "https://generativelanguage.googleapis.com/v1beta/models",
            headers={"x-goog-api-key": key},
            timeout=15,
        )
        status = "ok" if resp.status_code == 200 else "down"
        return result("Gemini (newsroom)", status, f"GET /models HTTP {resp.status_code}")
    except Exception as exc:
        return result("Gemini (newsroom)", "down", f"Request failed ({type(exc).__name__})")


def check_vapi(env):
    key = env.get("VAPI_API_KEY", "")
    if not key:
        return result("Vapi (voice)", "warn", "Optional — no VAPI_API_KEY set")
    try:
        resp = requests.get(
            "https://api.vapi.ai/assistant",
            headers={"Authorization": f"Bearer {key}"},
            timeout=15,
        )
        status = "ok" if resp.status_code == 200 else "down"
        return result("Vapi (voice)", status, f"GET /assistant HTTP {resp.status_code}")
    except Exception as exc:
        return result("Vapi (voice)", "down", f"Request failed ({type(exc).__name__})")


def check_apify(env):
    token = env.get("APIFY_TOKEN", "")
    if not token:
        return result("Instagram via Apify", "warn", "Optional — APIFY_TOKEN not set (RSS/Google News active instead)")
    try:
        resp = requests.get(
            "https://api.apify.com/v2/users/me", params={"token": token}, timeout=15
        )
        status = "ok" if resp.status_code == 200 else "down"
        return result("Instagram via Apify", status, f"GET /users/me HTTP {resp.status_code}")
    except Exception as exc:
        return result("Instagram via Apify", "down", f"Request failed ({type(exc).__name__})")


def check_site():
    details = {}
    try:
        resp = requests.get("http://instanews.live/", timeout=15, allow_redirects=True)
        details["http"] = resp.status_code
        details["title_ok"] = "<title>Instanews</title>" in resp.text
    except Exception as exc:
        details["http_error"] = type(exc).__name__
    try:
        resp = requests.get("https://instanews.live/", timeout=15, allow_redirects=True)
        details["https"] = resp.status_code
        https_ok = resp.status_code == 200
    except Exception as exc:
        details["https_error"] = type(exc).__name__
        https_ok = False
    if details.get("http") == 200 and https_ok:
        return result("Website instanews.live", "ok", "HTTP 200 · HTTPS 200", details)
    if details.get("http") == 200:
        return result(
            "Website instanews.live",
            "warn",
            "HTTP 200 · HTTPS pending (GitHub certificate provisioning)",
            details,
        )
    return result("Website instanews.live", "down", f"HTTP check failed: {details}", details)


def check_github(env):
    code, out = run_cmd(["gh", "auth", "status"], env)
    if not (code == 0 and "Logged in" in out):
        time.sleep(0.5)  # one retry: credential-store contention is flaky
        code, out = run_cmd(["gh", "auth", "status"], env)
    logged_in = code == 0 and "Logged in" in out
    account = ""
    m = re.search(r"account\s+(\S+)", out)
    if m:
        account = m.group(1)
    _, secret_out = run_cmd(["gh", "secret", "list", "--repo", REPO], env)
    secret_names = [
        line.split("\t")[0].strip()
        for line in secret_out.splitlines()
        if line.strip() and not line.startswith("gh:")
    ]
    needed = {"GEMINI_API_KEY", "SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEY", "SUPABASE_SECRET_KEY"}
    missing = sorted(needed - set(secret_names))
    if not logged_in:
        return result("GitHub", "down", "gh CLI not logged in")
    status = "ok" if not missing else "warn"
    detail = f"@{account} · secrets: {', '.join(secret_names) or 'none'}"
    if missing:
        detail += f" · missing: {', '.join(missing)}"
    return result("GitHub", status, detail)


def check_godaddy(env):
    try:
        code, out = run_cmd(["gddy", "auth", "status"], env)
        data = json.loads(out[out.index("{"):]) if "{" in out else {}
        prod = next((e for e in data.get("data", []) if e.get("env") == "prod"), {})
        identity = prod.get("identity", "")
        if not identity or prod.get("expired"):
            time.sleep(0.5)  # one retry (see check_github)
            code, out = run_cmd(["gddy", "auth", "status"], env)
            data = json.loads(out[out.index("{"):]) if "{" in out else {}
            prod = next((e for e in data.get("data", []) if e.get("env") == "prod"), {})
            identity = prod.get("identity", "")
        if not identity or prod.get("expired"):
            return result("GoDaddy", "warn", "Not authenticated (run a gddy command to sign in, or set GDDY_PAT)")
        _, domain_out = run_cmd(["gddy", "domain", "get", "instanews.live"], env)
        domain_status = "?"
        try:
            dj = json.loads(domain_out[domain_out.index("{"):])
            d = dj.get("data") or dj
            domain_status = d.get("status", "?")
        except Exception:
            pass
        return result(
            "GoDaddy",
            "ok",
            f"identity: {identity} · instanews.live status: {domain_status}",
        )
    except Exception as exc:
        return result("GoDaddy", "down", f"CLI check failed ({type(exc).__name__})")


def check_automation(env):
    out_dir = ROOT / "automation" / "output"
    files = sorted(out_dir.glob("news-*.json")) if out_dir.exists() else []
    workflow = (ROOT / ".github" / "workflows" / "daily-newsroom.yml").exists()
    if not files:
        return result(
            "Daily automation",
            "warn",
            f"Workflow file present={workflow} · no local output yet (run: python automation/run_newsroom.py --dry-run)",
        )
    latest = files[-1]
    try:
        cards = len(json.loads(latest.read_text(encoding="utf-8")).get("cards", []))
    except Exception:
        cards = "?"
    return result(
        "Daily automation",
        "ok",
        f"Last local output {latest.name} · {cards} cards · runs about 05:47 and 16:47 IST in GitHub Actions",
    )


def check_supabase_link(env):
    ref_file = ROOT / "supabase" / ".temp" / "project-ref"
    if ref_file.exists():
        return result("Supabase CLI link", "ok", f"Linked project present ({ref_file.read_text().strip()})")
    return result("Supabase CLI link", "warn", "Not linked locally (run: supabase link --project-ref <ref>)")


def collect_status():
    env = load_env()
    checks = [
        lambda: check_supabase(env),
        lambda: check_gemini(env),
        lambda: check_site(),
        lambda: check_github(env),
        lambda: check_godaddy(env),
        lambda: check_vapi(env),
        lambda: check_apify(env),
        lambda: check_automation(env),
        lambda: check_supabase_link(env),
    ]
    with ThreadPoolExecutor(max_workers=6) as pool:
        results = list(pool.map(lambda fn: fn(), checks))
    return {"checks": results}


# ---------------------------------------------------------------------------
# Admin panel API (localhost only; mutations use the Supabase SECRET key
# server-side from .env.local — it is never sent to the browser).
# ---------------------------------------------------------------------------

ADMIN_CATEGORIES = ("local", "stock", "sports", "movies", "tech")


def _sb_admin_env():
    env = load_env()
    url = env.get("SUPABASE_URL", "").rstrip("/")
    secret = env.get("SUPABASE_SECRET_KEY", "")
    if not url or not secret or secret.startswith("sb_publishable_"):
        return None, None, "Supabase secret key not configured on server (.env.local)"
    headers = {"apikey": secret, "Authorization": f"Bearer {secret}"}
    return url, headers, ""


def _sb_fail(prefix, resp):
    return {"ok": False, "error": f"{prefix} failed (HTTP {resp.status_code}): {resp.text[:200]}"}


def admin_users(search=""):
    url, headers, err = _sb_admin_env()
    if err:
        return 500, {"ok": False, "error": err}
    try:
        prof = requests.get(
            f"{url}/rest/v1/profiles",
            params={"select": "id,name,handle,city,favorite_categories,created_at",
                    "order": "created_at.asc", "limit": "500"},
            headers=headers, timeout=30,
        )
        if prof.status_code != 200:
            return 500, _sb_fail("List users", prof)
        cards = requests.get(
            f"{url}/rest/v1/news_cards",
            params={"select": "author_handle", "limit": "1000"},
            headers=headers, timeout=30,
        )
        counts = {}
        if cards.status_code == 200:
            for c in cards.json():
                handle = c.get("author_handle") or ""
                counts[handle] = counts.get(handle, 0) + 1
        q = (search or "").strip().lower()
        users = []
        for p in prof.json():
            haystack = f"{p.get('name', '')} {p.get('handle', '')} {p.get('city', '')}".lower()
            if q and q not in haystack:
                continue
            users.append({**p, "post_count": counts.get(p.get("handle", ""), 0)})
        return 200, {"ok": True, "users": users, "total": len(users)}
    except Exception as exc:
        return 500, {"ok": False, "error": f"List users failed ({type(exc).__name__})"}


def _fetch_cards_for_stats(url, headers):
    fields = "id,category,headline,author_handle,time_label,like_count,comment_count,share_count,created_at"
    resp = requests.get(
        f"{url}/rest/v1/news_cards",
        params={"select": fields + ",view_count", "order": "created_at.desc", "limit": "1000"},
        headers=headers, timeout=30,
    )
    if resp.status_code == 200:
        return resp.json(), True, None
    resp2 = requests.get(
        f"{url}/rest/v1/news_cards",
        params={"select": fields, "order": "created_at.desc", "limit": "1000"},
        headers=headers, timeout=30,
    )
    if resp2.status_code != 200:
        return None, False, resp
    return resp2.json(), False, None


def admin_stats():
    url, headers, err = _sb_admin_env()
    if err:
        return 500, {"ok": False, "error": err}
    try:
        prof = requests.get(
            f"{url}/rest/v1/profiles",
            params={"select": "handle", "limit": "1000"},
            headers=headers, timeout=30,
        )
        if prof.status_code != 200:
            return 500, _sb_fail("Count users", prof)
        cards, views_available, bad_resp = _fetch_cards_for_stats(url, headers)
        if cards is None:
            return 500, _sb_fail("List cards", bad_resp)
        today = datetime.now(timezone.utc).date().isoformat()
        total_views = sum(int(c.get("view_count") or 0) for c in cards)
        by_category = {}
        for c in cards:
            by_category[c.get("category") or "?"] = by_category.get(c.get("category") or "?", 0) + 1
        auto_dates = [c["id"][5:15] for c in cards if str(c.get("id", "")).startswith("auto-")]
        top = sorted(
            cards,
            key=lambda c: (int(c.get("view_count") or 0), int(c.get("like_count") or 0)),
            reverse=True,
        )[:8] if views_available else sorted(
            cards, key=lambda c: int(c.get("like_count") or 0), reverse=True
        )[:8]
        return 200, {
            "ok": True,
            "totals": {
                "users": len(prof.json()),
                "cards": len(cards),
                "views": total_views,
                "views_available": views_available,
                "likes": sum(int(c.get("like_count") or 0) for c in cards),
                "comments": sum(int(c.get("comment_count") or 0) for c in cards),
                "shares": sum(int(c.get("share_count") or 0) for c in cards),
                "auto_today": sum(1 for c in cards if str(c.get("id", "")).startswith(f"auto-{today}-")),
                "auto_total": len(auto_dates),
                "latest_auto_date": max(auto_dates) if auto_dates else None,
            },
            "by_category": by_category,
            "top_posts": [
                {"id": c.get("id"), "headline": c.get("headline"), "category": c.get("category"),
                 "author_handle": c.get("author_handle"), "views": int(c.get("view_count") or 0),
                 "likes": int(c.get("like_count") or 0)}
                for c in top
            ],
            "latest_posts": [
                {"id": c.get("id"), "headline": c.get("headline"), "category": c.get("category"),
                 "author_handle": c.get("author_handle"), "time_label": c.get("time_label"),
                 "views": int(c.get("view_count") or 0), "likes": int(c.get("like_count") or 0),
                 "comments": int(c.get("comment_count") or 0)}
                for c in cards[:8]
            ],
        }
    except Exception as exc:
        return 500, {"ok": False, "error": f"Traffic stats failed ({type(exc).__name__})"}


def admin_post_news(payload):
    url, headers, err = _sb_admin_env()
    if err:
        return 500, {"ok": False, "error": err}
    headline = str(payload.get("headline") or "").strip()
    summary = str(payload.get("summary") or "").strip()
    category = str(payload.get("category") or "").strip()
    handle = str(payload.get("author_handle") or "").strip()
    if len(headline) < 5 or len(headline) > 200:
        return 400, {"ok": False, "error": "Headline must be 5-200 characters"}
    if len(summary) < 30 or len(summary) > 2000:
        return 400, {"ok": False, "error": "Summary must be 30-2000 characters"}
    if category not in ADMIN_CATEGORIES:
        return 400, {"ok": False, "error": "Pick a valid category"}
    if not handle.startswith("@"):
        return 400, {"ok": False, "error": "Pick an author"}
    tags_raw = payload.get("tags") or []
    if isinstance(tags_raw, str):
        tags = [t.strip().lower() for t in tags_raw.split(",") if t.strip()]
    else:
        tags = [str(t).strip().lower() for t in tags_raw if str(t).strip()]
    tags = tags[:5] or [category]
    try:
        lookup = requests.get(
            f"{url}/rest/v1/profiles",
            params={"select": "name,handle,city", "handle": f"eq.{handle}", "limit": "1"},
            headers=headers, timeout=30,
        )
        if lookup.status_code != 200:
            return 500, _sb_fail("Author lookup", lookup)
        found = lookup.json()
        if not found:
            return 404, {"ok": False, "error": f"Author {handle} not found"}
        author = found[0]
        today = datetime.now(timezone.utc).date().isoformat()
        digest = hashlib.sha256(f"{headline}|{time.time()}".encode()).hexdigest()[:8]
        row = {
            "id": f"admin-{today}-{digest}",
            "category": category,
            "headline": headline,
            "summary": summary,
            "source_tag": "Instanews Admin",
            "author_handle": author.get("handle"),
            "author_name": author.get("name"),
            "time_label": "now",
            "v_score": 80,
            "tags": tags,
            "location": str(payload.get("location") or "").strip() or None,
            "shared_by_handle": None,
            "like_count": 0,
            "comment_count": 0,
            "share_count": 0,
            "cover_index": int(digest[:2], 16) % 4,
            "image_url": str(payload.get("image_url") or "").strip() or None,
            "image_credit": None,
            "source_url": str(payload.get("source_url") or "").strip() or None,
        }
        resp = requests.post(
            f"{url}/rest/v1/news_cards?on_conflict=id",
            headers={**headers, "Content-Type": "application/json",
                     "Prefer": "resolution=ignore-duplicates,return=representation"},
            json=[row], timeout=30,
        )
        if resp.status_code >= 300:
            return 500, _sb_fail("Publish news", resp)
        return 200, {"ok": True, "id": row["id"], "headline": headline}
    except Exception as exc:
        return 500, {"ok": False, "error": f"Publish news failed ({type(exc).__name__})"}


def _deleted_count(resp):
    content_range = resp.headers.get("Content-Range", "")
    if "/" in content_range:
        try:
            return int(content_range.split("/")[-1])
        except ValueError:
            return 0
    return 0


def admin_delete_user(payload):
    url, headers, err = _sb_admin_env()
    if err:
        return 500, {"ok": False, "error": err}
    handle = str(payload.get("handle") or "").strip()
    if not handle.startswith("@") or len(handle) < 2:
        return 400, {"ok": False, "error": "Valid @handle required"}
    delete_posts = bool(payload.get("delete_posts"))
    try:
        lookup = requests.get(
            f"{url}/rest/v1/profiles",
            params={"select": "handle", "handle": f"eq.{handle}", "limit": "1"},
            headers=headers, timeout=30,
        )
        if lookup.status_code != 200:
            return 500, _sb_fail("User lookup", lookup)
        if not lookup.json():
            return 404, {"ok": False, "error": f"User {handle} not found"}
        posts_deleted = 0
        if delete_posts:
            resp = requests.delete(
                f"{url}/rest/v1/news_cards",
                params={"author_handle": f"eq.{handle}"},
                headers={**headers, "Prefer": "count=exact"}, timeout=30,
            )
            if resp.status_code >= 300:
                return 500, _sb_fail("Delete posts", resp)
            posts_deleted = _deleted_count(resp)
        resp = requests.delete(
            f"{url}/rest/v1/profiles",
            params={"handle": f"eq.{handle}"},
            headers={**headers, "Prefer": "count=exact"}, timeout=30,
        )
        if resp.status_code >= 300:
            return 500, _sb_fail("Delete user", resp)
        return 200, {"ok": True, "handle": handle,
                     "deleted_profiles": _deleted_count(resp),
                     "deleted_posts": posts_deleted}
    except Exception as exc:
        return 500, {"ok": False, "error": f"Delete user failed ({type(exc).__name__})"}


def admin_delete_post(payload):
    url, headers, err = _sb_admin_env()
    if err:
        return 500, {"ok": False, "error": err}
    post_id = str(payload.get("id") or "").strip()
    if not post_id:
        return 400, {"ok": False, "error": "Post id required"}
    try:
        resp = requests.delete(
            f"{url}/rest/v1/news_cards",
            params={"id": f"eq.{post_id}"},
            headers={**headers, "Prefer": "count=exact"}, timeout=30,
        )
        if resp.status_code >= 300:
            return 500, _sb_fail("Delete post", resp)
        return 200, {"ok": True, "id": post_id, "deleted": _deleted_count(resp)}
    except Exception as exc:
        return 500, {"ok": False, "error": f"Delete post failed ({type(exc).__name__})"}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):  # keep console clean
        pass

    def _send_json(self, status, data):
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _is_local(self):
        """True for a browser on this PC, false for anything proxied here."""
        host = (urlparse(f"http://{self.headers.get('Host', '').strip()}").hostname or "").lower()
        proxied = any(
            self.headers.get(name)
            for name in ("Cf-Connecting-Ip", "Cf-Ray", "X-Forwarded-For", "Forwarded")
        )
        return host in ("127.0.0.1", "localhost", "::1") and not proxied

    def _require_auth(self):
        if self._is_local():
            return True
        ip = self.client_address[0]
        if _auth_blocked(ip):
            self._send_json(429, {"ok": False, "error": "Too many failed login attempts. Try again in 15 minutes."})
            return False
        ok = False
        header = self.headers.get("Authorization", "")
        if header.startswith("Basic "):
            try:
                decoded = base64.b64decode(header[6:], validate=True).decode("utf-8")
                user, password = decoded.split(":", 1)
                ok = hmac.compare_digest(user, ADMIN_USERNAME) and hmac.compare_digest(password, ADMIN_PASSWORD)
            except Exception:
                ok = False
        _auth_record(ip, ok)
        if ok:
            return True
        body = b"Authentication required"
        self.send_response(401)
        self.send_header("WWW-Authenticate", 'Basic realm="Instanews Admin", charset="UTF-8"')
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        return False

    def do_GET(self):
        if not self._require_auth():
            return
        if self.path in ("/", "/index.html"):
            body = HTML_PATH.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/api/status":
            body = json.dumps(collect_status()).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        elif self.path.startswith("/api/admin/users"):
            search = parse_qs(urlparse(self.path).query).get("search", [""])[0]
            status, data = admin_users(search)
            self._send_json(status, data)
        elif self.path == "/api/admin/stats":
            status, data = admin_stats()
            self._send_json(status, data)
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        if not self._require_auth():
            return
        routes = {
            "/api/admin/post-news": admin_post_news,
            "/api/admin/delete-user": admin_delete_user,
            "/api/admin/delete-post": admin_delete_post,
        }
        if self.path not in routes:
            self._send_json(404, {"ok": False, "error": "Unknown endpoint"})
            return
        host_header = self.headers.get("Host", "").strip()
        parsed_host = (urlparse(f"http://{host_header}").hostname or "").lower()
        if parsed_host not in ("127.0.0.1", "localhost", "::1"):
            self._send_json(403, {"ok": False, "error": "Admin actions are localhost-only"})
            return
        origin = self.headers.get("Origin") or ""
        if origin:
            # Exact match incl. port: other local web apps are not trusted.
            if urlparse(origin).netloc.lower() != host_header.lower():
                self._send_json(403, {"ok": False, "error": "Cross-origin POST rejected"})
                return
        try:
            length = int(self.headers.get("Content-Length") or 0)
            if length < 0 or length > 1_048_576:
                self._send_json(413, {"ok": False, "error": "Request body too large"})
                return
            payload = json.loads(self.rfile.read(length) or b"{}")
            if not isinstance(payload, dict):
                raise ValueError("JSON object expected")
        except Exception:
            self._send_json(400, {"ok": False, "error": "Invalid JSON body"})
            return
        status, data = routes[self.path](payload)
        self._send_json(status, data)


def main() -> int:
    parser = argparse.ArgumentParser(description="Local PulseSwipe API dashboard")
    parser.add_argument("--port", type=int, default=8000)
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"Dashboard: http://localhost:{args.port}  (Ctrl+C to stop)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
