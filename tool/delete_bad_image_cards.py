#!/usr/bin/env python3
"""Delete today's automation rows (wrong stock image) via the secret key.

Reads ids from automation/output/news-<today>.json. Values never printed.
"""
import json
from datetime import date
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parent.parent


def load_env():
    env = {}
    for line in (ROOT / ".env.local").read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            key, value = line.split("=", 1)
            env[key.strip()] = value.strip().strip('"').strip("'")
    return env


def main() -> int:
    env = load_env()
    base = env["SUPABASE_URL"].rstrip("/")
    secret = env["SUPABASE_SECRET_KEY"]
    out = json.loads(
        (ROOT / "automation" / "output" / f"news-{date.today().isoformat()}.json").read_text(
            encoding="utf-8"
        )
    )
    headers = {"apikey": secret, "Authorization": f"Bearer {secret}"}
    for card in out.get("cards", []):
        resp = requests.delete(
            f"{base}/rest/v1/news_cards",
            params={"id": f"eq.{card['id']}"},
            headers=headers,
            timeout=20,
        )
        print(f"deleted {card['id']}: HTTP {resp.status_code}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
