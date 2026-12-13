# Instanews

Live at **https://instanews.live** (short AI news, swiped in seconds).

Social-first AI short news — Flutter prototype (Phase 1 reader + full UI demo).

Vertical swipe cards (Way2News-style), category drawer, Like / Dislike /
Comment / Save / Share dock, a weighted recommendation engine, Instagram-style
DM sharing with rich news cards, and a Post News composer — all running on
built-in demo data, structured so Firebase/Gemini can replace it later.

## Run it

```powershell
cd C:\Users\gantl\Documents\PulseSwipe
flutter run -d chrome        # laptop demo
flutter run                  # connect a phone/emulator
```

Try: swipe up/down through cards → tap ❤️/🔖 to teach the feed → tap the
paper-plane **Share** button and send a card to a friend → open **Chats**
to see it as a rich card → tap it to read full-screen → **Post** tab to
publish your own card → **Me** tab to see your interest profile move.

Gestures on the feed: **swipe left** = source page, **swipe right** =
category drawer (All News, Local, Stock Market, Sports, Movies, Tech,
Following). The ⟳ button re-ranks the feed from your interactions.

## What's inside

| File | Purpose |
|---|---|
| `lib/main.dart` | App shell: News / Chats / Post / Saved / Me tabs |
| `lib/feed_page.dart` | Swipe deck, card anatomy, action dock, share + comment sheets, source page, category drawer |
| `lib/recommendation.dart` | Weighted engine: Save +1.0, Share +0.9, Like +0.8, Comment +0.5, Dislike −0.9 + 24h category suppression; `0.35 × Vscore` + social boost − seen penalty; 15% discovery slot |
| `lib/app_state.dart` | In-memory state: cards, profile, likes/saves, comments, DM threads |
| `lib/demo_data.dart` | 14 seed cards (headline ≤10 words, summary 55–65 words — enforced by tests), 8 contacts, seeded DMs/comments |
| `lib/chat_pages.dart` | DM list, chat threads (rich cards, 🔥😂😮 reactions, reply-to-card), full-card detail |
| `lib/post_page.dart` | Post News composer: cover picker, word counters, category/location/tags, simulated AI pre-check |
| `lib/services/news_repository.dart` | Data-source interface — demo today, Firebase/Gemini later |

## Honest limitations (prototype)

- Data is **demo seed data in memory** — likes, DMs and posts reset when
  the app restarts. No accounts, no server yet.
- Cover visuals are gradient + icon placeholders (no real photos/Reels).
- Source page and WhatsApp/Instagram buttons are demo stubs; **Copy link**
  really copies to the clipboard.
- The Post News "AI pre-check" is simulated (length + banned-word +
  duplicate-headline checks), not a real ML model.

## Next steps (real data pipeline)

1. **Firebase**: implement `FirebaseNewsRepository` (Firestore `newsCards`
   realtime feed + Auth + Storage for media) behind the existing interface.
2. **Gemini editor agent**: a small Python/Node worker that takes raw
   stories, writes ≤10-word headlines + 60-word summaries with Gemini
   (current SDKs: `google-genai` / `@google/genai`, Interactions API), and
   publishes `NewsCard` documents.
3. **Trend scout**: X API + reputable RSS/approved scrapers (respecting
   platform ToS), dedupe by embeddings, compute `Vscore`.
4. Persist `InterestProfile` + interactions server-side; move the ranking
   in `recommendation.dart` to the backend (same formulas, tested here).

## Verify

```bash
flutter analyze   # info-level material_ui deprecation notices only
flutter test      # 7 tests: copy rules, ranking engine, UI navigation
flutter build web
```
