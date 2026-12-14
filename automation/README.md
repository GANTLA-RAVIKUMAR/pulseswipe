# PulseSwipe daily newsroom automation

Publishes **daily news cards by your 100 dummy users**, each in their
favourite categories, written by Gemini from openly available news.

## How it works

```
RSS / Google News RSS (per category)  ─┐
  or --search: Gemini + google_search ─┴→ Gemini editor (structured JSON)
      headline ≤10 words · summary 55–65 words · needs_review guard
        → author rotation (100 dummy users, daily seed, favourite-category match)
        → insert into Supabase news_cards (secret key, server-side only)
        → local copy: automation/output/news-<date>.json
```

Sources are public RSS feeds (BBC sections + Google News topic searches).
Instagram/X are **not scraped** — those platforms require official API
access or paid providers and forbid scraping in their ToS. The `--search`
mode uses Gemini's Google Search grounding instead, which is the
legitimate way to follow "trending on the internet".

## Run it

```powershell
cd PulseSwipe
pip install -r automation\requirements.txt
python automation\run_newsroom.py --dry-run            # no keys: fetch + dedupe + mock cards
python automation\run_newsroom.py --limit 12           # RSS mode (needs GEMINI_API_KEY)
python automation\run_newsroom.py --search --limit 5   # trending via Gemini search per category
```

Keys (never commit, never paste in chat):

| Variable | Where | Used for |
|---|---|---|
| `GEMINI_API_KEY` | `.env.local` / CI secret | Gemini editor calls |
| `GEMINI_MODEL` | optional, default `gemini-4-hydrogen` | model override |
| `SUPABASE_URL` | `.env.local` / CI secret | project URL |
| `SUPABASE_SECRET_KEY` (`sb_secret_…`) | **server/CI only** | inserting cards (bypasses RLS as the pipeline) |

Validate keys without printing them: `powershell -File tool\check_api_keys.ps1`

## Schedule (GitHub Actions)

`.github/workflows/daily-newsroom.yml` runs daily at 06:00 IST
(00:30 UTC) and on manual dispatch. It needs these repo secrets
(Settings → Secrets and variables → Actions):
`GEMINI_API_KEY`, `SUPABASE_URL`, `SUPABASE_SECRET_KEY`.
Until they are set, the scheduled run fails with a clear message —
set the secrets, then re-run it from the Actions tab.

## Notes

- Author rotation is deterministic per date: shuffle the 100 users with
  a daily seed, then prefer users whose favourite categories match.
- Near-duplicate headlines (same story in several feeds) are dropped
  before editing; cards that fail word-count rules get one Gemini
  rewrite, then are skipped and logged.
- Idempotent: card ids are `auto-<date>-<hash>` with
  ignore-duplicates on insert, so re-running a day is safe.

## Instagram (optional, Apify)

Instagram has no free public API for other people's Reels — the official
Graph API only covers Business/Creator accounts you own and authorize.
This worker therefore has an **opt-in Apify path** (paid provider):

1. Create an account/token at https://apify.com (Instagram Scraper actor).
2. In `.env.local` (local) or CI secrets (scheduled): `APIFY_TOKEN=...`
   and optionally `INSTAGRAM_ACTOR_ID=` (default `apify~instagram-scraper`)
   and `INSTAGRAM_CATEGORY=` (default `local`).
3. Run with `--instagram` (or set `ENABLE_INSTAGRAM=1`): captions are
   fetched via Apify's API and flow through the same Gemini editor,
   dedupe, rotation, and publish steps as RSS stories.

Without a token the path prints “Instagram skipped” and the daily
RSS/Gemini pipeline is unaffected.
