#!/usr/bin/env python3
"""Verify today's automation output landed in Supabase (values hidden)."""
import json
import sys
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
    base = env.get("SUPABASE_URL", "").rstrip("/")
    key = env.get("SUPABASE_PUBLISHABLE_KEY", "")
    if not base or not key:
        print("Supabase not configured in .env.local")
        return 1
    headers = {"apikey": key}
    out_path = ROOT / "automation" / "output" / f"news-{date.today().isoformat()}.json"
    data = json.loads(out_path.read_text(encoding="utf-8"))
    cards = data.get("cards", [])
    print(f"local output cards: {len(cards)}")
    for card in cards:
        resp = requests.get(
            f"{base}/rest/v1/news_cards",
            params={
                "select": "id,headline,author_handle,category,image_url,image_credit",
                "id": f"eq.{card['id']}",
            },
            headers=headers,
            timeout=20,
        )
        rows = resp.json() if resp.status_code == 200 else []
        has_image = bool(rows and rows[0].get("image_url"))
        print(f"DB lookup HTTP {resp.status_code}: {rows}")
        if has_image:
            head = requests.head(rows[0]["image_url"], timeout=15, allow_redirects=True)
            print(f"image HEAD: HTTP {head.status_code} {head.headers.get('Content-Type')}")
    count = requests.get(
        f"{base}/rest/v1/news_cards?select=id",
        headers={**headers, "Prefer": "count=exact"},
        timeout=20,
    )
    print("total news_cards:", count.headers.get("Content-Range"))
    return 0 if cards and count.status_code == 200 else 1


if __name__ == "__main__":
    raise SystemExit(main())
