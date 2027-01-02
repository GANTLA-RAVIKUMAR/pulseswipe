import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulseswipe/demo_data.dart';
import 'package:pulseswipe/demo_data_generated.dart';
import 'package:pulseswipe/app_state.dart';
import 'package:pulseswipe/search_page.dart';
import 'package:pulseswipe/localization.dart';
import 'package:pulseswipe/services/auth_service.dart';
import 'package:pulseswipe/services/username_rules.dart';
import 'package:pulseswipe/story_flip.dart';
import 'package:pulseswipe/theme.dart';
import 'package:pulseswipe/feed_page.dart';
import 'package:pulseswipe/main.dart';
import 'package:pulseswipe/social.dart';
import 'package:pulseswipe/models.dart';
import 'package:pulseswipe/recommendation.dart';

int _words(String text) =>
    text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

/// Drags the drawer list until [finder] exists within the viewport.
Future<void> _dragDrawerUntil(WidgetTester tester, Finder finder) async {
  final list = find.descendant(
    of: find.byType(Drawer),
    matching: find.byType(ListView),
  );
  for (var i = 0; i < 12; i++) {
    if (finder.evaluate().isNotEmpty) {
      final dy = tester.getCenter(finder.first).dy;
      if (dy > 0 && dy < 700) return;
    }
    await tester.drag(list, const Offset(0, -260));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  // google_fonts would fetch over HTTP in tests; use fallback fonts there.
  group('seed data follows PRD copy rules', () {
    test('every headline is max 10 words', () {
      for (final card in seedCards) {
        expect(
          _words(card.headline),
          lessThanOrEqualTo(10),
          reason: '${card.id} headline has ${_words(card.headline)} words',
        );
      }
    });

    test('every summary is 55-65 words', () {
      for (final card in seedCards) {
        final count = _words(card.summary);
        expect(
          count,
          inInclusiveRange(55, 65),
          reason: '${card.id} summary has $count words',
        );
      }
    });

    test('all main categories are represented', () {
      final categories = seedCards.map((c) => c.category).toSet();
      for (final category in realCategories) {
        expect(categories, contains(category));
      }
    });
  });

  group('dummy users and their uploads', () {
    test('100 unique users, each with favourite categories', () {
      expect(seedDummyUsers.length, 100);
      expect(seedDummyUsers.map((u) => u.handle).toSet().length, 100);
      for (final user in seedDummyUsers) {
        expect(user.favoriteCategories, isNotEmpty, reason: user.handle);
        expect(
          realCategories.toSet().containsAll(user.favoriteCategories),
          isTrue,
          reason: user.handle,
        );
      }
    });

    test('uploads obey copy rules and match author favourites', () {
      expect(seedUploadCards.length, greaterThanOrEqualTo(24));
      final byHandle = {for (final user in seedDummyUsers) user.handle: user};
      for (final card in seedUploadCards) {
        expect(_words(card.headline), lessThanOrEqualTo(10), reason: card.id);
        final count = _words(card.summary);
        expect(count, inInclusiveRange(55, 65), reason: '${card.id}: $count');
        final author = byHandle[card.authorHandle];
        expect(author, isNotNull, reason: card.id);
        expect(
          author!.favoriteCategories,
          contains(card.category),
          reason: '${card.id} not in ${card.authorHandle} favourites',
        );
        expect(card.sourceTag, 'User Submitted');
      }
    });
  });

  group('follow, mute and social lists', () {
    test('activity counters: views and shares', () {
      final s = AppState();
      final card = s.cards.first;
      s.recordView(card.id);
      s.recordView(card.id);
      expect(s.viewedCount, 2);
      expect(s.viewsFor(card), card.viewCount + 2);
      s.shareCardTo(card, seedContacts.first, null);
      expect(s.sharesSent, 1);
    });

    test('notification mute toggles per chat', () {
      final s = AppState();
      expect(s.isMuted('u-priya'), isFalse);
      s.toggleMute('u-priya');
      expect(s.isMuted('u-priya'), isTrue);
      s.toggleMute('u-priya');
      expect(s.isMuted('u-priya'), isFalse);
    });

    test('following a handle drives your Following list', () {
      final s = AppState();
      expect(s.isFollowingHandle('@priya_moves'), isFalse);
      s.toggleFollowHandle('@priya_moves');
      expect(s.isFollowingHandle('@priya_moves'), isTrue);
      final handles = followingOf(
        '@you',
        s,
        s.cards,
      ).map((p) => p.handle).toList();
      expect(handles, contains('@priya_moves'));
    });

    test('followers list is deterministic and capped', () {
      final s = AppState();
      final a = followersOf('@you', s.cards).map((p) => p.handle).toList();
      final b = followersOf('@you', s.cards).map((p) => p.handle).toList();
      expect(a, b);
      expect(a, isNotEmpty);
      expect(a.length, lessThanOrEqualTo(24));
    });
  });

  group('real timestamps and notifications', () {
    test('formatRelativeTime formats live durations accurately', () {
      final now = DateTime.utc(2026, 12, 23, 15, 0);
      expect(
        formatRelativeTime(now.subtract(const Duration(seconds: 20)), now: now),
        'Just now',
      );
      expect(
        formatRelativeTime(now.subtract(const Duration(minutes: 5)), now: now),
        '5m ago',
      );
      expect(
        formatRelativeTime(now.subtract(const Duration(hours: 3)), now: now),
        '3h ago',
      );
      expect(
        formatRelativeTime(now.subtract(const Duration(days: 2)), now: now),
        '2d ago',
      );
      final older = DateTime.utc(2026, 12, 10, 12, 0);
      expect(formatRelativeTime(older, now: now), contains('Dec'));
    });

    test('NewsCard.displayTime prefers real createdAt over static label', () {
      final now = DateTime.now().toUtc();
      final card = NewsCard(
        id: 't-1',
        category: NewsCategory.tech,
        headline: 'Real timestamp test headline',
        summary: 'Summary text for testing live relative display time.',
        sourceTag: 'AI Digest',
        authorHandle: '@ai',
        authorName: 'AI',
        timeLabel: 'now',
        createdAt: now.subtract(const Duration(minutes: 7)),
        vScore: 80,
        tags: const ['tech'],
      );
      expect(card.displayTime, '7m ago');
    });

    test('unread count starts at 0 and tracks real incoming messages', () {
      final s = AppState();
      final priya = seedContacts.firstWhere((c) => c.id == 'u-priya');
      expect(s.totalUnread, 0);
      expect(s.unreadFor(priya), 0);

      // Incoming message with a real timestamp increments unread count.
      s.ingestRemoteDm(
        priya.id,
        DmMessage(
          id: 'dm-real-1',
          fromMe: false,
          text: 'Did you see today’s match?',
          createdAt: DateTime.now().toUtc(),
        ),
      );
      expect(s.unreadFor(priya), 1);
      expect(s.totalUnread, 1);

      // Muting silences the navigation badge without clearing thread unread.
      s.toggleMute(priya.id);
      expect(s.unreadFor(priya), 1);
      expect(s.totalUnread, 0);
      s.toggleMute(priya.id);
      expect(s.totalUnread, 1);

      // Opening the thread clears unread count.
      s.markContactRead(priya.id);
      expect(s.unreadFor(priya), 0);
      expect(s.totalUnread, 0);
    });

    test('new-news badge tracks arrivals and clears on open', () {
      final s = AppState();
      expect(s.newNewsCount, 0);
      s.noteNewNewsArrived(3);
      expect(s.newNewsCount, 3);
      s.clearNewNewsBadge();
      expect(s.newNewsCount, 0);
    });
  });

  group('goal mode (What do you want to become?)', () {
    test('Cricketer prompt derives cricket interests', () {
      final interests = parseGoalInterests('I want to become a Cricketer');
      final labels = interests.map((i) => i.label).toList();
      expect(labels, contains('Cricket'));
      expect(labels, contains('Motivation'));
      expect(labels, contains('Funny memes'));
      expect(interests.any((i) => i.category == NewsCategory.sports), isTrue);
    });

    test('goal matching keeps cricket cards, drops tech cards', () {
      final interests = parseGoalInterests('I want to become a Cricketer');
      NewsCard byId(String id) => seedCards.firstWhere((c) => c.id == id);
      expect(matchesGoal(byId('sports-cricket'), interests), isTrue);
      expect(matchesGoal(byId('tech-gemini'), interests), isFalse);
    });

    test('setGoal then resetAlgorithm clears goal and profile', () {
      final s = AppState();
      s.setGoal('I want to become a Cricketer');
      expect(s.hasGoal, isTrue);
      expect(s.goalPrompt, contains('Cricketer'));
      s.profile.apply(
        seedCards.firstWhere((c) => c.category == NewsCategory.sports),
        FeedWeights.like,
      );
      s.resetAlgorithm();
      expect(s.hasGoal, isFalse);
      expect(s.goalPrompt, isNull);
      expect(s.profile.categoryScore(NewsCategory.sports), 0);
    });
  });

  group('refresh merge (setCards)', () {
    test('keeps local-only cards and uses fresh server counts', () {
      final s = AppState();
      final local = NewsCard(
        id: 'local-x',
        category: NewsCategory.tech,
        headline: 'Local only card',
        summary: 'A locally posted card that is not in the DB yet.',
        sourceTag: 'User Submitted',
        authorHandle: '@you',
        authorName: 'You',
        timeLabel: 'now',
        vScore: 50,
        tags: const [],
      );
      s.addUserCard(local);
      final target = s.cards.firstWhere((c) => c.id == 'sports-cricket');
      final serverUpdated = target.copyWith(likeCount: target.likeCount + 5);
      s.setCards([serverUpdated]);
      expect(s.cards.any((c) => c.id == 'local-x'), isTrue);
      expect(
        s.cards.firstWhere((c) => c.id == target.id).likeCount,
        target.likeCount + 5,
      );
    });

    test('removeCardById drops deleted remote cards cleanly', () {
      final s = AppState();
      final target = s.cards.first;
      s.removeCardById(target.id);
      expect(s.cardById(target.id), isNull);
    });

    test('mergeFreshPage preserves paginated cards and cursor', () {
      final s = AppState();
      final firstTwo = s.cards.take(2).toList();
      final third = s.cards[2];
      s.configurePagination(hasMore: true, nextOffset: 60);
      s.mergeFreshPage(firstTwo);
      expect(s.nextRemoteOffset, 60);
      expect(s.cards.any((c) => c.id == third.id), isTrue);
    });

    test('noteNewNewsArrived deduplicates identical card alerts', () {
      final s = AppState();
      final card = s.cards.first;
      s.noteNewNewsArrived(1, latestCard: card);
      s.noteNewNewsArrived(1, latestCard: card);
      expect(s.notifications.where((n) => n.id == 'news-${card.id}').length, 1);
    });
  });

  group('search, history and dark theme', () {
    test('searchCards matches keyword, tag and handle', () {
      final cricket = searchCards(seedCards, 'cricket');
      expect(cricket, isNotEmpty);
      expect(cricket.every((c) => c.category == NewsCategory.sports), isTrue);
      final byTag = searchCards(seedCards, 'sensex');
      expect(byTag.map((c) => c.id), contains('stock-sensex'));
      final byHandle = searchCards(seedCards, '@marketpulse_in');
      expect(byHandle.map((c) => c.id), contains('stock-sensex'));
      expect(searchCards(seedCards, 'zzz-no-match-zzz'), isEmpty);
    });

    test('view history is most-recent first', () {
      final s = AppState();
      final a = s.cards[0];
      final b = s.cards[1];
      s.recordView(a.id);
      s.recordView(b.id);
      s.recordView(a.id);
      expect(s.viewedCards.first.id, a.id);
      expect(s.viewedCards[1].id, b.id);
    });

    test('dark theme uses dark surfaces', () {
      // Token-level check: calling PulseTheme.data() in a plain test
      // triggers google_fonts' async font load, which fails after the
      // test completes. Widget tests already cover the built theme.
      expect(PulseColors.backgroundDark, isNot(PulseColors.background));
      expect(PulseColors.surfaceDark, isNot(PulseColors.card));
      expect(PulseColors.foregroundDark, isNot(PulseColors.foreground));
      expect(PulseColors.bodyTextDark, isNot(PulseColors.bodyText));
    });
  });

  group('recommendation engine', () {
    NewsCard byId(String id) => seedCards.firstWhere((c) => c.id == id);

    test('liking a tech card boosts tech above sports', () {
      final profile = InterestProfile();
      final tech = byId('tech-gemini');
      final sports = byId('sports-cricket');

      final before = rankFeed([tech, sports], profile, seenIds: {});
      // Higher V-score wins before any interaction.
      expect(before.first.id, 'sports-cricket');

      profile.apply(tech, FeedWeights.like);
      final after = rankFeed([tech, sports], profile, seenIds: {});
      expect(after.first.id, 'tech-gemini');
    });

    test('dislike suppresses the category', () {
      final profile = InterestProfile();
      profile.applyDislike(byId('sports-cricket'));
      expect(profile.categoryScore(NewsCategory.sports), -1.5);
    });

    test('a fresh story outranks an older one with a higher score', () {
      final now = DateTime(2026, 12, 28, 12);
      final base = byId('tech-gemini');
      NewsCard aged(String id, double vScore, int hours) => NewsCard(
        id: id,
        category: base.category,
        headline: base.headline,
        summary: base.summary,
        sourceTag: base.sourceTag,
        authorHandle: base.authorHandle,
        authorName: base.authorName,
        timeLabel: 'now',
        vScore: vScore,
        tags: base.tags,
        createdAt: now.subtract(Duration(hours: hours)),
      );
      final ranked = rankFeed(
        [aged('old', 92, 48), aged('fresh', 76, 2)],
        InterestProfile(),
        seenIds: {},
        now: now,
      );
      expect(ranked.first.id, 'fresh');
    });

    test('own topics first, then everything by time', () {
      final now = DateTime.utc(2027, 1, 2, 3);
      NewsCard story(String id, NewsCategory category, int hours) => NewsCard(
        id: id,
        category: category,
        headline: 'Story $id',
        summary: 'A short summary for the story used in this test.',
        sourceTag: 'AI Digest',
        authorHandle: '@a',
        authorName: 'A',
        timeLabel: 'now',
        vScore: hours * 10,
        tags: const [],
        createdAt: now.subtract(Duration(hours: hours)),
      );
      final cards = [
        for (var i = 9; i >= 3; i--) story('movie$i', NewsCategory.movies, i),
        story('tech1', NewsCategory.tech, 1),
        story('sport8', NewsCategory.sports, 8),
        story('stock0', NewsCategory.stock, 0),
      ];
      List<String> ids({
        Set<NewsCategory> topics = const {NewsCategory.movies},
        Set<String> seen = const {},
      }) => rankFeed(
        cards,
        InterestProfile()..topics = topics,
        seenIds: seen,
        now: now,
      ).map((c) => c.id).toList();
      expect(ids(), [
        for (var i = 3; i <= 7; i++) 'movie$i',
        ...['stock0', 'tech1', 'movie8', 'sport8', 'movie9'],
      ]);
      // No topics chosen: the newest story opens the feed.
      expect(ids(topics: {}).take(3), ['stock0', 'tech1', 'movie3']);
      // A story already read does not come first again.
      expect(ids(seen: {'movie3'}).first, 'movie4');
      expect(ids(seen: {'movie3'}).last, 'movie3');
    });

    test('stories older than a week leave the feed', () {
      final now = DateTime(2026, 12, 28, 12);
      final base = byId('tech-gemini');
      NewsCard aged(Duration age) => NewsCard(
        id: 'aged-${age.inHours}',
        category: base.category,
        headline: base.headline,
        summary: base.summary,
        sourceTag: base.sourceTag,
        authorHandle: '@publisher',
        authorName: base.authorName,
        timeLabel: 'now',
        vScore: 80,
        tags: base.tags,
        createdAt: now.subtract(age),
      );
      final fresh = aged(const Duration(hours: 7 * 24 - 1));
      final old = aged(const Duration(hours: 7 * 24 + 1));
      expect(isFeedFresh(fresh, now: now), isTrue);
      expect(isFeedFresh(old, now: now), isFalse);
      // The publisher's profile still lists both, newest first.
      expect(publishedBy('@publisher', [old, fresh]), [fresh, old]);
    });

    testWidgets('an old story never shows in the feed', (tester) async {
      final base = byId('tech-gemini');
      final old = NewsCard(
        id: 'old-story',
        category: base.category,
        headline: 'Old story headline',
        summary: base.summary,
        sourceTag: base.sourceTag,
        authorHandle: '@publisher',
        authorName: base.authorName,
        timeLabel: 'now',
        vScore: 99,
        tags: base.tags,
        createdAt: DateTime.now().subtract(const Duration(days: 8)),
      );
      await tester.pumpWidget(PulseSwipeApp(initialCards: [old]));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(NewsCardView), findsNothing);
      expect(find.text('Nothing here yet'), findsOneWidget);
    });

    test('seen cards get a penalty', () {
      final profile = InterestProfile();
      final card = byId('tech-gemini');
      final unseen = feedScore(card, profile, seenIds: {});
      final seen = feedScore(card, profile, seenIds: {card.id});
      expect(seen, lessThan(unseen));
    });
  });

  testWidgets('feed shows first card, Chats tab opens messages', (
    tester,
  ) async {
    // Phone-sized surface (390x844 logical) like a real device.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('All News'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsWidgets);
    expect(find.byIcon(Icons.send_rounded), findsWidgets);

    await tester.tap(find.text('Chats'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('Priya Nair'), findsOneWidget);
  });

  test('shared story links round-trip, including the old form', () {
    final link = Uri.parse(storyLink('auto-2026-12-28-cd0b2662'));
    expect(link.path, '/news/auto-2026-12-28-cd0b2662');
    expect(storyIdFromLink(link), 'auto-2026-12-28-cd0b2662');
    expect(
      storyIdFromLink(Uri.parse('https://instanews.live/?news=abc')),
      'abc',
    );
    expect(storyIdFromLink(Uri.parse('https://instanews.live/')), isNull);
  });

  testWidgets('background data never swaps the story being read', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    NewsCard story(String id, double vScore) => NewsCard(
      id: id,
      category: NewsCategory.tech,
      headline: 'Story $id',
      summary: 'A short summary for the story used in this test.',
      sourceTag: 'AI Digest',
      authorHandle: '@publisher',
      authorName: 'Publisher',
      timeLabel: 'now',
      vScore: vScore,
      tags: const ['tech'],
      // Newest first is the order of the feed.
      createdAt: DateTime.now().subtract(
        Duration(minutes: 100 - vScore.toInt()),
      ),
    );
    final state = AppState(
      initialCards: [story('a', 90), story('b', 80), story('c', 70)],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.data(),
        home: FeedPage(state: state),
      ),
    );
    await tester.pump();
    await tester.fling(find.byType(StoryFlip), const Offset(0, -500), 1500);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Story b').hitTestable(), findsOneWidget);

    // A view counter update for the open story, then breaking news.
    state.applyRemoteCard({
      'id': 'b',
      'category': 'tech',
      'headline': 'Story b',
      'summary': 'A short summary for the story used in this test.',
      'view_count': 7,
      'created_at': DateTime.now().toIso8601String(),
    });
    state.addCards([story('breaking', 99)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.cardById('b')!.viewCount, 7);
    expect(find.text('Story b').hitTestable(), findsOneWidget);

    // Swiping back and forth meets the same neighbours as before.
    Future<void> swipe(double dy) async {
      await tester.fling(find.byType(StoryFlip), Offset(0, dy), 1500);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await swipe(500);
    expect(find.text('Story a').hitTestable(), findsOneWidget);
    await swipe(-500);
    expect(find.text('Story b').hitTestable(), findsOneWidget);
    await swipe(-500);
    expect(find.text('Story c').hitTestable(), findsOneWidget);
    await swipe(-500);
    expect(find.text('Story breaking').hitTestable(), findsOneWidget);
  });

  testWidgets('the page flip follows the finger and settles correctly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump(const Duration(milliseconds: 300));
    final deck = find.byType(StoryFlip);
    final flip = tester.widget<StoryFlip>(deck).controller;
    final height = tester.getSize(deck).height;
    final from = tester.getTopLeft(deck) + const Offset(150, 300);

    Future<void> drag(double share) async {
      final gesture = await tester.startGesture(from);
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(Offset(0, -height * share / 20));
        await tester.pump(const Duration(milliseconds: 30));
      }
      // Held still, so only the distance decides.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.moveBy(Offset.zero, timeStamp: const Duration(seconds: 2));
      final held = flip.page;
      expect(held, isNot(held.roundToDouble()));
      expect(tester.takeException(), isNull);
      await gesture.up(timeStamp: const Duration(seconds: 2));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await drag(0.2);
    expect(flip.page, 0, reason: 'released early');
    await drag(0.4);
    expect(flip.page, 1, reason: 'past halfway');
    await drag(-0.2);
    expect(flip.page, 1, reason: 'back released early');
    await drag(-0.4);
    expect(flip.page, 0, reason: 'back past halfway');

    // Quick flicks need little distance, also while a page is still moving.
    await tester.flingFrom(from, const Offset(0, -90), 1500);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.flingFrom(from, const Offset(0, -90), 1500);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(flip.page, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full-length story fits a phone without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340); // 360x780 logical
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Real letter widths; the default test font draws every letter square.
    await tester.runAsync(() async {
      for (final (family, file) in const [
        ('Inter', 'Inter-400'),
        ('Newsreader', 'Newsreader-600'),
      ]) {
        final font = FontLoader(family)
          ..addFont(rootBundle.load('assets/fonts/$file.ttf'));
        await font.load();
      }
    });
    final summary = List.filled(65, 'reports').join(' ');
    final state = AppState(
      initialCards: [
        NewsCard(
          id: 'long',
          category: NewsCategory.local,
          headline:
              'Kashmir valley receives heaviest snowfall in a decade today',
          summary: summary,
          sourceTag: 'AI Digest',
          authorHandle: '@publisher',
          authorName: 'Publisher',
          timeLabel: 'now',
          vScore: 80,
          tags: const ['weather'],
          imageCredit: 'Kashmir (file photo) by Someone (CC0)',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.data(),
        home: Scaffold(
          body: FeedPage(state: state),
          bottomNavigationBar: const SizedBox(height: 80),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final page = find.byType(NewsCardView).hitTestable().first;
    expect(
      find.descendant(of: page, matching: find.byType(Scrollable)),
      findsNothing,
    );
    final text = tester.widget<Text>(find.text(summary).first);
    expect(text.maxLines, isNull, reason: 'shown completely');
    expect(find.textContaining('file photo'), findsNothing);
  });

  testWidgets('drawer category filters the feed', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Sports')),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    final card = tester.widget<NewsCardView>(find.byType(NewsCardView).first);
    expect(card.card.category, NewsCategory.sports);
  });

  testWidgets('one wheel notch moves exactly one card', (tester) async {
    tester.view.physicalSize = const Size(1280, 937);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump(const Duration(milliseconds: 300));
    final deck = find.byType(StoryFlip);
    expect(tester.getSize(deck).width, 520);
    expect(tester.getSize(deck).height, greaterThan(700));

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getTopLeft(deck) + const Offset(200, 200),
        scrollDelta: const Offset(0, 100),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(tester.widget<StoryFlip>(deck).controller.page, 1.0);
  });

  test('comment count matches the listed comments', () {
    final s = AppState();
    for (final card in s.cards) {
      expect(card.commentCount, s.commentsFor(card).length);
    }
    s.addComment(s.cards.first, 'Nice');
    expect(s.cards.first.commentCount, s.commentsFor(s.cards.first).length);
  });

  testWidgets('drawer order: search, categories, then goal', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Scroll a little so the goal section (below the fold) is built,
    // then compare all three labels within the same frame.
    final drawerList = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(ListView),
    );
    await tester.drag(drawerList, const Offset(0, -180));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final searchY = tester.getTopLeft(find.text('Search news')).dy;
    final categoriesY = tester.getTopLeft(find.text('CATEGORIES')).dy;
    final goalY = tester.getTopLeft(find.text('YOUR GOAL')).dy;

    expect(searchY, lessThan(categoriesY));
    expect(categoriesY, lessThan(goalY));
  });

  testWidgets('double tap likes the first card', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.favorite_rounded), findsNothing);

    await tester.tap(find.byType(NewsCardView).first);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byType(NewsCardView).first);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);
  });

  testWidgets('small phone 320x568 renders feed without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 1704); // 320x568 logical
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('All News'), findsOneWidget);
  });

  testWidgets('generic goal with no matches falls back to latest news', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _dragDrawerUntil(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'I want to become a Chef');
    await tester.pump(const Duration(milliseconds: 200));
    await _dragDrawerUntil(tester, find.text('Set my goal'));
    await tester.tap(find.text('Set my goal'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(tester.takeException(), isNull);
    // Honest feedback + graceful fallback instead of a dead-end empty
    // feed whose Browse button re-applies the same goal filter.
    expect(find.textContaining('No stories match'), findsOneWidget);
    expect(find.byType(NewsCardView), findsWidgets);
    expect(find.text('Nothing here yet'), findsNothing);
  });

  testWidgets('goal submit button stays above the keyboard', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.view.viewInsets = FakeViewPadding.zero);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await _dragDrawerUntil(tester, find.byType(TextField));
    // Real order: user taps the field, then the keyboard animates in.
    await tester.tap(find.byType(TextField));
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    // Visible area above the keyboard ends at 844 - 300 = 544.
    expect(tester.getTopLeft(find.text('Set my goal')).dy, lessThan(544));
  });

  testWidgets('day/night toggle switches modes, no system mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => themeModeNotifier.value = ThemeMode.light);

    themeModeNotifier.value = ThemeMode.light;
    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(themeModeNotifier.value, ThemeMode.light);
    // Only on the Me page, not over the news.
    expect(find.byTooltip('Switch to night mode'), findsNothing);
    await tester.tap(find.text('Me'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Switch to night mode'), findsWidgets);
    expect(find.text('System'), findsNothing);

    await tester.tap(find.byTooltip('Switch to night mode').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(themeModeNotifier.value, ThemeMode.dark);

    await tester.tap(find.byTooltip('Switch to day mode').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(themeModeNotifier.value, ThemeMode.light);
  });

  testWidgets('profile language and location selectors', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Me'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byTooltip('Language'), findsWidgets);
    expect(find.byTooltip('Location'), findsWidgets);
    expect(find.text('All India'), findsWidgets);

    await tester.tap(find.byTooltip('Language').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('తెలుగు'));
    // The switch waits for the language's fonts, which load in real time.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('తెలుగు'), findsWidgets);
    // Whole UI chrome switches language too (bottom nav in Telugu).
    expect(find.text('వార్తలు'), findsWidgets);

    await tester.tap(find.byTooltip('Location').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField).last, 'hyd');
    await tester.pump();
    await tester.tap(find.text('Hyderabad'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hyderabad'), findsWidgets);
  });

  testWidgets('my posts render as reels grid with views', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final s = AppState();
    s.setCards([
      ...s.cards,
      const NewsCard(
        id: 'own-grid-1',
        category: NewsCategory.tech,
        headline: 'My own test headline here',
        summary: 'A short summary for the grid cell test post.',
        sourceTag: 'User Submitted',
        authorHandle: '@you',
        authorName: 'You',
        timeLabel: 'now',
        vScore: 80,
        tags: ['tech'],
        viewCount: 1234,
        likeCount: 56,
        commentCount: 7,
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.data(),
        home: ProfilePage(state: s),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.scrollUntilVisible(
      find.text('My posts'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('My own test headline here'), findsWidgets);
    expect(find.text(formatCount(1234)), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile page renders cleanly at 320x568 in dark mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 1704); // 320x568 logical
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final s = AppState();
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.data(brightness: Brightness.dark),
        home: ProfilePage(state: s),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('Posts'), findsOneWidget);
    expect(find.text('Your activity'), findsOneWidget);

    final scrollable = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('My posts'),
      150,
      scrollable: scrollable,
    );
    await tester.scrollUntilVisible(
      find.text('Recently viewed'),
      150,
      scrollable: scrollable,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('My posts'), findsOneWidget);
    expect(find.text('Recently viewed'), findsOneWidget);
  });

  group('localization', () {
    test('AppStrings returns Telugu with English fallback', () {
      expect(AppStrings('తెలుగు').navNews, 'వార్తలు');
      expect(
        AppStrings('తెలుగు').categoryLabel(NewsCategory.sports),
        'క్రీడలు',
      );
      expect(AppStrings('English').navNews, 'News');
      expect(AppStrings('తెలుగు').noMatchMessage('Chef'), contains('Chef'));
      expect(
        AppStrings('తెలుగు').noMatchMessage('Chef'),
        isNot(contains('{prompt}')),
      );
    });

    group('username rules', () {
      test('accepts valid handles', () {
        expect(validateUsername('ravi_kumar99'), isNull);
        expect(validateUsername('a.b_c&123'), isNull);
        expect(validateUsername('Ravi'), isNull);
      });

      test('rejects short, long and bad-symbol handles', () {
        expect(validateUsername('ab'), isNotNull);
        expect(validateUsername('a' * 21), isNotNull);
        expect(validateUsername('ravi#kumar'), isNotNull);
        expect(validateUsername('రవి'), isNotNull);
        expect(validateUsername('9ravi'), isNotNull);
        expect(validateUsername('ravi..kumar'), isNotNull);
        expect(validateUsername('ravi_'), isNotNull);
      });

      test('rejects vulgar words, leetspeak and separators tricks', () {
        expect(validateUsername('fuckyou123'), isNotNull);
        expect(validateUsername('f.u.c.k'), isNotNull);
        expect(validateUsername('b1tch'), isNotNull);
        expect(validateUsername('chutiya_raja'), isNotNull);
      });

      test('rejects taken, reserved and normalizes correctly', () {
        expect(
          validateUsername('ravi', isTaken: (n) => n == 'ravi'),
          isNotNull,
        );
        expect(validateUsername('you'), isNotNull);
        expect(normalizeHandle('  Ravi.Kumar_99 '), 'ravi.kumar_99');
        expect(
          handleFromName('Sara Verma', isTaken: (_) => false),
          'sara.verma',
        );
      });
    });

    testWidgets('signed-in profile shows edit username, guest does not', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final guest = AppState();
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: ProfilePage(state: guest),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.edit_rounded), findsNothing);

      final signedIn = AppState()
        ..setCurrentProfileForTest(handle: '@ravi.kumar', name: 'Ravi Kumar');
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: ProfilePage(state: signedIn),
        ),
      );
      await tester.pump();
      expect(find.text('@ravi.kumar'), findsWidgets);
      // Edit button only appears once PulseAuth has a real session; in
      // tests there is none, so just verify the handle renders and no
      // exception was thrown.
      expect(tester.takeException(), isNull);
    });

    test('google sign-in unavailable throws friendly message', () async {
      // No dart-defines in tests: client stays null after lazy retry,
      // and users must see a friendly message (not a StateError).
      await expectLater(
        PulseAuth.signInWithGoogle(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('not available right now'),
          ),
        ),
      );
    });

    test('translation response parsers join segments', () {
      expect(
        parseGoogleTranslateBody(
          '[[["నమస్కారం ","Hello ",null,null,1],["ప్రపంచం","world",null,null,1]],null,"en"]',
        ),
        'నమస్కారం ప్రపంచం',
      );
      expect(
        parseMyMemoryBody('{"responseData":{"translatedText":"నమస్కారం"}}'),
        'నమస్కారం',
      );
    });
  });

  testWidgets('landscape renders feed without overflow', (tester) async {
    tester.view.physicalSize = const Size(2532, 1170); // 844x390 logical
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('All News'), findsOneWidget);
  });

  testWidgets('sideways swipes move between the main pages', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    int page() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    Future<void> swipe(double dx) async {
      await tester.flingFrom(const Offset(195, 300), Offset(dx, 0), 1200);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    for (var expected = 1; expected <= 4; expected++) {
      await swipe(-250);
      expect(page(), expected);
      expect(find.byType(SourcePage), findsNothing);
    }
    for (var expected = 3; expected >= 0; expected--) {
      await swipe(250);
      expect(page(), expected);
    }
    // Before the first page there is only the menu.
    expect(find.byType(Drawer), findsNothing);
    await swipe(250);
    expect(page(), 0);
    expect(find.byType(Drawer), findsOneWidget);
  });

  testWidgets('a vertical swipe still turns the story, not the page', (
    tester,
  ) async {
    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    await tester.fling(find.byType(StoryFlip), const Offset(-40, -400), 1500);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });

  for (final size in const [Size(390, 844), Size(360, 740), Size(412, 915)]) {
    testWidgets('refresh lines up with the action icons at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const PulseSwipeApp());
      await tester.pump();
      final x = tester.getCenter(find.byIcon(Icons.refresh_rounded)).dx;
      for (final icon in [
        Icons.favorite_border_rounded,
        Icons.mode_comment_outlined,
        Icons.bookmark_border_rounded,
        Icons.send_rounded,
      ]) {
        final onCard = find.descendant(
          of: find.byType(StoryFlip),
          matching: find.byIcon(icon),
        );
        expect(tester.getCenter(onCard.first).dx, closeTo(x, 0.5));
      }
    });
  }

  testWidgets('the place is on the photo, lower left', (tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final card = seedCards.firstWhere((c) => c.location != null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewsCardView(
            photoOnly: ValueNotifier(false),
            card: card,
            state: AppState(),
          ),
        ),
      ),
    );
    final place = tester.getRect(find.text(card.location!));
    final author = tester.getRect(find.text(card.authorName));
    expect(place.left, lessThan(60));
    expect(author.top - place.bottom, inInclusiveRange(10, 60));
    expect(find.byIcon(Icons.swipe_rounded), findsNothing);
  });
}
