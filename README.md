# PulseSwipe (Instanews)

Live at **https://instanews.live** — short AI news, swiped in seconds.

Social-first AI short-news **Flutter** app (Web, Android, iOS) backed by **Supabase** (Postgres, Auth, Storage, Realtime) and a scheduled **Python + Gemini** daily newsroom worker. Without Supabase keys, the app automatically falls back to built-in demo seed data so it always runs locally and in CI.

---

## Architecture

```
Flutter App (lib/)
  ├── Feed (vertical swipe, Goal mode, keyboard shortcuts, pagination)
  ├── Ranking Engine (weighted affinity + 24h dislike suppression + 15% discovery slot)
  ├── Chats (rich news cards, DM threads, live unread counts, mute)
  ├── Post News (local rule check, camera/gallery picker, Storage upload)
  ├── Localization (8 UI languages + runtime translation parser)
  └── Data Layer
        ├── SharedPreferences (likes, saves, dislikes, follows, mutes, goal, prefs, read times)
        └── SupabaseNewsRepository (news_cards, card_comments, dm_messages, user_interactions)
                ▲
                │  server-side secret key (CI only)
Daily Newsroom (automation/run_newsroom.py) — RSS/Gemini editor → Supabase
```

| Path | Purpose |
|---|---|
| `lib/main.dart` | App shell (`News`, `Chats`, `Post`, `Saved`, `Me`), global error boundary, DM realtime listener, profile screen |
| `lib/feed_page.dart` | Vertical swipe deck, double-tap like burst, keyboard shortcuts (`↑/↓`, `J/K`, `L`, `S`, `R`), pagination, retry banner, share & comments sheets |
| `lib/recommendation.dart` | Weighted engine (`Save +1.0`, `Share +0.9`, `Like +0.8`, `Comment +0.5`, `Dislike −0.9` + 24h suppression, 15% discovery slot) & Goal mode |
| `lib/app_state.dart` | Reactive state, local persistence (`SharedPreferences`), pagination metadata, comment/interaction/DM sync |
| `lib/services/supabase_client.dart` | Single Supabase seam; rejects `sb_secret_*` keys at startup and falls back to in-memory storage if browser storage is blocked |
| `lib/services/news_repository.dart` | `NewsRepository` abstraction, `NewsPage` pagination DTO, `DemoNewsRepository`, and `SupabaseNewsRepository` |
| `lib/services/auth_service.dart` | Google OAuth sign-in via Supabase Auth |
| `lib/services/profile_service.dart` | Profile row linking + username edit with 24h cooldown and DB trigger error mapping |
| `lib/services/username_rules.dart` | Client-side handle rules mirrored by Postgres trigger |
| `lib/post_page.dart` | Citizen composer with photo picker, word counters, local rule check, Storage upload, and Supabase insert |
| `lib/chat_pages.dart` | DM list, rich news-card threads, reactions, reply-to-card, full-card reader |
| `lib/localization.dart` | 8-language UI strings + Google/MyMemory translation parsers |
| `lib/demo_data*.dart` | Demo seed cards (≤10-word headlines, 55–65-word summaries enforced by tests) and 100 generated demo users |
| `supabase/migrations/` | Versioned Postgres schema, RLS policies, grants, indexes, handle validation trigger, and realtime publication |
| `automation/run_newsroom.py` | Scheduled Python worker fetching RSS/news, editing with Gemini, and inserting into `news_cards` |
| `tool/dashboard_server.py` | Local admin dashboard (Basic Auth + random credentials) |
| `.github/workflows/` | `ci.yml` (analyze, test, web build, Supabase reset/advisors), `deploy-web.yml` (GitHub Pages), `daily-newsroom.yml`, `supabase-deploy.yml` |

---

## Local Setup

### Prerequisites
- Flutter stable (`Dart >=3.14.0`)
- Optional: Python 3.12 (for `automation/`), Docker (for local Supabase or container web preview)

### 1. Run the Flutter app (demo mode — no keys needed)
```bash
flutter pub get
flutter run -d chrome
```

### 2. Run connected to Supabase (optional)
Copy `.env.example` to `.env.local` (gitignored) and fill in your **publishable** key (`sb_publishable_...`), never a secret key:
```bash
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_REPLACE_ME
```

### 3. Preview with Docker (after `flutter build web`)
```bash
flutter build web --base-href "/"
docker build -t pulseswipe .
docker run -p 8080:80 pulseswipe
# Open http://localhost:8080
```

### 4. Run the Python newsroom in dry-run mode
```bash
pip install -r automation/requirements.txt
python automation/run_newsroom.py --dry-run
```

---

## Environment Variables

See [.env.example](.env.example). Never commit real values.

| Variable | Where | Purpose |
|---|---|---|
| `SUPABASE_URL` | App `--dart-define` & CI | Supabase project URL |
| `SUPABASE_PUBLISHABLE_KEY` | App `--dart-define` & CI | Public client key (`sb_publishable_...`; `sb_secret_*` is rejected at startup) |
| `GEMINI_API_KEY` | `.env.local` / CI only | Gemini editor calls in `daily-newsroom.yml` |
| `GEMINI_MODEL` | Optional | Model override for `automation/run_newsroom.py` |
| `SUPABASE_SECRET_KEY` | `.env.local` / CI only | Server-side key for newsroom inserts |
| `SUPABASE_ACCESS_TOKEN` | CI only | Required for automated `supabase-deploy.yml` pushes |
| `SUPABASE_DB_PASSWORD` | CI only | Postgres password for `supabase db push` |
| `SUPABASE_PROJECT_ID` | CI only | Target project ref for `supabase link` |
| `APIFY_TOKEN` / `INSTAGRAM_ACTOR_ID` | Optional | Opt-in Apify Instagram scraper flag |
| `VAPI_API_KEY` | Optional | Checked by `tool/check_api_keys.ps1` (unused by Flutter client) |

---

## Scripts & Verification

```bash
flutter pub get
flutter analyze --no-fatal-infos   # info-level material_ui deprecations only
flutter test                       # unit + widget tests
flutter build web --base-href "/"  # production web bundle
```

Keyboard shortcuts on the web/desktop feed: `↓` / `J` next card, `↑` / `K` previous card, `L` like, `S` save, `R` refresh.

---

## Honest Limitations

- **Guest/demo RLS:** To keep guest mode working without forced sign-in, prototype policies allow `anon` inserts into `news_cards` (`User Submitted`), `card_comments`, `dm_messages`, and `user_interactions`. Tighten to `auth.uid()` ownership when moving to sign-in-only mode.
- **Local rule check on Post News:** Citizen post validation is a deterministic rule check (word length, banned words, exact duplicate headlines) — not an ML moderation model.
- **Demo social graph:** The 100 generated users and follower/following counts in `lib/social.dart` are deterministic demo data when browsing outside signed-in profiles.
- **No `pgTAP` tests yet:** `supabase/tests/` is still a TODO in `ci.yml`.
- **Material UI migration notices:** `flutter analyze` emits info-level deprecation notices for `package:flutter/material.dart` (tracked with `--no-fatal-infos`).

---

## Post-Merge Checklist

1. **GitHub Secrets:** Set `SUPABASE_ACCESS_TOKEN` (the other 6 secrets — `GEMINI_API_KEY`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SUPABASE_PROJECT_ID`, `SUPABASE_DB_PASSWORD` — are already configured) if you want `supabase-deploy.yml` to push migrations automatically.
2. **Apply new migration:** Run `supabase/migrations/20261226090000_realtime_and_indexes.sql` via `supabase-deploy.yml` (manual dispatch) or `supabase db push` so the composite pagination index and `supabase_realtime` publication entries exist remotely.
3. **Verify GitHub Pages deploy:** Confirm the `Deploy web (GitHub Pages)` workflow succeeds on `main` and https://instanews.live serves the updated build.
