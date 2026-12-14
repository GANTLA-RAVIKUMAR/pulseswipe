#!/usr/bin/env python3
"""Local-only PulseSwipe dashboard.

Serves http://127.0.0.1:8765 with live status for every API this
project uses. Keys are read from .env.local on THIS machine and are
never sent to the browser — the page only receives status codes,
counts, and short details. Nothing here is deployed/published.

Run:  python tool/dashboard_server.py
Open: http://localhost:8765
"""

import argparse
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


# Serialize CLI subprocesses: gh/gddy share the Windows credential
# store, and parallel calls intermittently fail to read it.
_CLI_LOCK = threading.Lock()


def run_cmd(args, env, timeout=30):
    full_env = dict(os.environ)
    orig_path = next(
        (v for k, v in full_env.items() if k.lower() == "path"), ""
    )
    for key in list(full_env):
        if key.lower() == "path":
            del full_env[key]
    gddy_dir = Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "gddy"
    full_env["Path"] = str(gddy_dir) + ";" + orig_path
    full_env.update({k: v for k, v in env.items() if v})
    if args and args[0] == "gddy":
        candidate = gddy_dir / "gddy.exe"
        if candidate.exists():
            args = [str(candidate), *args[1:]]
    with _CLI_LOCK:
        proc = subprocess.run(
            args, capture_output=True, text=True, timeout=timeout, env=full_env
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
            f"Workflow file present={workflow} · no local output yet (run: python automation/run_newsroom.py --dry-run --limit 3)",
        )
    latest = files[-1]
    try:
        cards = len(json.loads(latest.read_text(encoding="utf-8")).get("cards", []))
    except Exception:
        cards = "?"
    return result(
        "Daily automation",
        "ok",
        f"Last local output {latest.name} · {cards} cards · schedule 06:00 IST in GitHub Actions",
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


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):  # keep console clean
        pass

    def do_GET(self):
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
        else:
            self.send_response(404)
            self.end_headers()


def main() -> int:
    parser = argparse.ArgumentParser(description="Local PulseSwipe API dashboard")
    parser.add_argument("--port", type=int, default=8765)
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
