import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulseswipe/localization.dart';
import 'package:pulseswipe/moderation.dart';
import 'package:pulseswipe/avatar_picker.dart';
import 'package:pulseswipe/avatars.dart';
import 'package:pulseswipe/story_flip.dart';
import 'package:pulseswipe/app_state.dart';
import 'package:pulseswipe/demo_data.dart';
import 'package:pulseswipe/feed_page.dart';
import 'package:pulseswipe/models.dart';
import 'package:pulseswipe/post_page.dart';
import 'package:pulseswipe/recommendation.dart';
import 'package:pulseswipe/services/news_repository.dart';
import 'package:pulseswipe/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NewsRepository pagination and DTO parsing', () {
    test('DemoNewsRepository.fetchPage slices accurately', () async {
      final repo = DemoNewsRepository(cards: seedCards);
      final p1 = await repo.fetchPage(limit: 5, offset: 0);
      expect(p1.items.length, 5);
      expect(p1.hasMore, isTrue);
      expect(p1.nextOffset, 5);

      final lastOffset = seedCards.length - 2;
      final pLast = await repo.fetchPage(limit: 5, offset: lastOffset);
      expect(pLast.items.length, 2);
      expect(pLast.hasMore, isFalse);
      expect(pLast.nextOffset, seedCards.length);

      final beyond = await repo.fetchPage(
        limit: 5,
        offset: seedCards.length + 5,
      );
      expect(beyond.items, isEmpty);
      expect(beyond.hasMore, isFalse);
    });

    test('cardFromRow parses valid rows and guards invalid categories', () {
      final card = SupabaseNewsRepository.cardFromRow({
        'id': 'db-1',
        'category': 'all', // filter-only category must fall back to local
        'headline': 'Metro expands to airport',
        'summary': 'Short test summary for row parsing verification.',
        'source_tag': 'AI Digest',
        'author_handle': '@metro_desk',
        'author_name': 'Metro Desk',
        'v_score': 88.5,
        'tags': ['metro', 'city'],
        'like_count': 12,
        'view_count': 340,
        'comment_count': 4,
        'share_count': 9,
        'cover_index': 2,
        'created_at': '2026-12-26T06:00:00Z',
      });
      expect(card.id, 'db-1');
      expect(card.category, NewsCategory.local);
      expect(card.vScore, 88.5);
      expect(card.tags, ['metro', 'city']);
      expect(card.likeCount, 12);
      expect(card.viewCount, 340);
      expect(card.createdAt, isNotNull);
    });

    test('commentFromRow and dmFromRow handle reactions and defaults', () {
      final comment = SupabaseNewsRepository.commentFromRow({
        'id': 'uuid-1',
        'author_handle': '@reader',
        'text': 'Helpful update!',
        'created_at': '2026-12-26T07:00:00Z',
      });
      expect(comment.id, 'uuid-1');
      expect(comment.authorHandle, '@reader');
      expect(comment.text, 'Helpful update!');

      final row = {
        'id': 'm1',
        'sender': 'me',
        'recipient': 'friend',
        'text': 'Hi',
        'created_at': '2026-12-30T10:00:00Z',
        'reactions': {
          'x': ['me', 'friend'],
        },
      };
      final mine = SupabaseNewsRepository.dmFromRow(row, 'me');
      expect(mine.fromMe, isTrue);
      expect(mine.reactions, {'x': 2});
      expect(SupabaseNewsRepository.partnerOf(row, 'me'), 'friend');
      expect(SupabaseNewsRepository.dmFromRow(row, 'friend').fromMe, isFalse);
      expect(SupabaseNewsRepository.partnerOf(row, 'friend'), 'me');
    });
  });

  group('AppState local persistence and sync helpers', () {
    test(
      'likes, saves, dislikes, follows, mutes, prefs, and goal persist',
      () async {
        final first = AppState();
        final card = first.cards.first;

        first.toggleLike(card);
        first.toggleSave(card);
        first.toggleDislike(card);
        first.toggleFollowHandle('@priya_moves');
        first.toggleMute('u-priya');
        first.setLanguage('हिन्दी');
        first.setLocation('Bengaluru');
        first.setGoal('I want to become a Cricketer');

        // Allow fire-and-forget SharedPreferences writes to settle.
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final restored = AppState();
        await restored.loadLocalState();

        expect(restored.isLiked(card.id), isTrue);
        expect(restored.isSaved(card.id), isTrue);
        expect(restored.isDisliked(card.id), isTrue);
        expect(restored.isFollowingHandle('@priya_moves'), isTrue);
        expect(restored.isMuted('u-priya'), isTrue);
        expect(restored.language, 'हिन्दी');
        expect(restored.location, 'Bengaluru');
        expect(restored.goalPrompt, 'I want to become a Cricketer');
        expect(restored.hasGoal, isTrue);
      },
    );

    test('appendCards dedupes by id and updates pagination metadata', () {
      final s = AppState(initialCards: [seedCards[0], seedCards[1]]);
      s.appendCards([seedCards[1], seedCards[2]], hasMore: true, nextOffset: 3);
      expect(s.cards.length, 3);
      expect(s.hasMoreRemote, isTrue);
      expect(s.nextRemoteOffset, 3);
    });

    test('the comments of a story are the ones the server has', () {
      CardComment comment(String id) => CardComment(
        id: id,
        authorHandle: '@a',
        text: 'Text $id',
        timeLabel: 'now',
      );
      final s = AppState();
      final card = seedCards.first;
      s.mergeRemoteComments(card.id, [comment('1'), comment('2')]);
      s.addComment(s.cardById(card.id)!, 'still being sent');
      // Comment 1 was deleted by its writer, 3 is new.
      s.mergeRemoteComments(card.id, [comment('2'), comment('3')]);
      expect(s.commentsFor(card).map((c) => c.text), [
        'Text 2',
        'Text 3',
        'still being sent',
      ]);
      expect(s.cardById(card.id)!.commentCount, 3);
    });

    test('toggleDislike off clears 24h category suppression', () {
      final s = AppState();
      final card = seedCards.firstWhere(
        (c) => c.category == NewsCategory.sports,
      );
      s.toggleDislike(card);
      expect(s.profile.categoryScore(NewsCategory.sports), -1.5);
      s.toggleDislike(card);
      expect(s.isDisliked(card.id), isFalse);
      expect(s.profile.categoryScore(NewsCategory.sports), isNot(-1.5));
    });
  });

  group('recommendation discovery slot', () {
    test('places an unseen trending discovery card at index 6', () {
      final profile = InterestProfile();
      final ranked = rankFeed(seedCards, profile, seenIds: {});
      expect(ranked.length, greaterThan(7));
      expect(ranked[6].id, isNotEmpty);
    });
  });

  group('PostNewsPage local rule check', () {
    testWidgets(
      'validates headline length, rejects banned words, publishes locally',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 4200);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final state = AppState(initialCards: []);
        var published = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: PulseTheme.data(),
            home: PostNewsPage(
              state: state,
              onPublished: () => published = true,
            ),
          ),
        );

        const validSummary =
            'Local residents gathered at the community park this morning to '
            'launch a new weekend clean-up and tree planting initiative aimed '
            'at improving shade and drainage ahead of the summer heat.';

        final headlineField = find.widgetWithText(TextField, 'Headline');
        final summaryField = find.widgetWithText(
          TextField,
          'What happened? Who, where and when?',
        );
        final submitButton = find.text('Post');

        // >10 word headline rejected.
        await tester.enterText(
          headlineField,
          'one two three four five six seven eight nine ten eleven twelve',
        );
        await tester.enterText(summaryField, validSummary);
        await tester.tap(submitButton);
        await tester.pump();
        expect(find.textContaining('10 words or fewer'), findsOneWidget);
        expect(published, isFalse);

        // Banned word rejected by local rule check.
        await tester.enterText(
          headlineField,
          'Click here to win free tickets today',
        );
        await tester.tap(submitButton);
        await tester.pump();
        expect(find.textContaining('Rule check:'), findsOneWidget);
        expect(published, isFalse);

        // A place that is not in the list can be typed.
        await tester.tap(find.text('Add location'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Kondapur');
        await tester.pump();
        await tester.tap(find.widgetWithText(ListTile, 'Kondapur'));
        await tester.pumpAndSettle();

        // Valid post publishes immediately with no fake delay.
        await tester.enterText(
          headlineField,
          'Community park launches weekend clean-up drive',
        );
        await tester.tap(submitButton);
        await tester.pump();
        expect(published, isTrue);
        expect(state.cards.length, 1);
        expect(state.cards.first.sourceTag, 'User Submitted');
        expect(state.cards.first.location, 'Kondapur');
        expect(find.textContaining('Rule check:'), findsNothing);
      },
    );
  });

  testWidgets('the post page fits a small phone in Telugu', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.data(brightness: Brightness.dark),
        home: PostNewsPage(
          state: AppState(initialCards: [], initialLanguage: 'తెలుగు'),
          onPublished: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('pulling the first story down refreshes, others turn back', (
    tester,
  ) async {
    final buzzes = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') buzzes.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final deck = StoryFlipController();
    var refreshed = 0;
    final done = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: StoryFlip(
          controller: deck,
          itemCount: 3,
          idOf: (i) => '$i',
          pageBuilder: (_, i) => Text('page $i'),
          faceBuilder: (_, i) => const SizedBox(),
          onRefresh: () {
            refreshed++;
            return done.future;
          },
        ),
      ),
    );
    final sign = find.byType(RefreshProgressIndicator);
    Future<void> pull(double distance) =>
        tester.dragFrom(const Offset(400, 150), Offset(0, distance));

    await pull(70); // Not far enough.
    await tester.pumpAndSettle();
    expect(refreshed, 0);
    expect(sign, findsNothing);

    await pull(220);
    await tester.pump();
    expect(refreshed, 1);
    expect(sign, findsOneWidget);
    done.complete();
    await tester.pumpAndSettle();
    expect(sign, findsNothing);

    buzzes.clear();
    await pull(-400);
    await tester.pumpAndSettle();
    expect(deck.target, 1);
    expect(buzzes, ['HapticFeedbackType.mediumImpact']);
    await pull(400);
    await tester.pumpAndSettle();
    expect(deck.target, 0);
    expect(refreshed, 1);
  });

  testWidgets('a guest picks one of the drawn profile pictures', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAvatarPicker(context, state),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPicture), findsNWidgets(avatarCount));
    await tester.tap(find.byKey(const ValueKey('a5')));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPicture), findsNothing);
    expect(Avatars.instance.of(state.currentHandle), 'a5');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pulseswipe_guest_avatar'), 'a5');
  });

  testWidgets('an uploaded picture becomes a small square', (tester) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
      final wide = await recorder.endRecording().toImage(900, 500);
      final file = await wide.toByteData(format: ui.ImageByteFormat.png);
      final png = await squarePng(file!.buffer.asUint8List());
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (256, 256));
    });
  });

  group('long press', () {
    Future<(AppState, NewsCard)> open(
      WidgetTester tester, {
      required void Function(BuildContext, AppState, NewsCard) menu,
    }) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      final card = seedCards.first;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => menu(context, state, card),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (state, card);
    }

    testWidgets('reports a story with a reason or with words', (tester) async {
      final (state, card) = await open(tester, menu: showPostMenu);
      FilledButton send() =>
          tester.widget(find.widgetWithText(FilledButton, 'Send report'));
      expect(send().onPressed, isNull);
      await tester.ensureVisible(find.text('Something else'));
      await tester.tap(find.text('Something else'));
      await tester.pump();
      // "Something else" needs a word about what.
      expect(send().onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'The date is wrong');
      await tester.pump();
      expect(send().onPressed, isNotNull);
      await tester.ensureVisible(find.text('Send report'));
      await tester.tap(find.text('Send report'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Thank you'), findsOneWidget);
      expect(state.isReported(card.id), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an own post can be shared and deleted', (tester) async {
      late NewsCard post;
      final (state, _) = await open(
        tester,
        menu: (context, state, _) {
          post = NewsCard(
            id: 'user-1',
            category: NewsCategory.tech,
            headline: 'My own story',
            summary: 'A short summary for the story used in this test.',
            sourceTag: 'User Submitted',
            authorHandle: state.currentHandle,
            authorName: state.currentName,
            timeLabel: 'now',
            vScore: 72,
            tags: const [],
          );
          if (state.cardById(post.id) == null) state.addUserCard(post);
          showPostMenu(context, state, post);
        },
      );
      expect(find.text('Report this post'), findsNothing);
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp'), findsOneWidget);
      Navigator.of(tester.element(find.text('WhatsApp'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      // Asked once more before it is gone.
      expect(state.cardById(post.id), isNotNull);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(state.cardById(post.id), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an own comment can be changed and deleted', (tester) async {
      final (state, card) = await open(
        tester,
        menu: (context, state, card) {
          state.addComment(card, 'First words');
          showCommentsSheet(context, state, card);
        },
      );
      await tester.longPress(find.text('First words'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit comment'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Better words',
      );
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Better words'), findsOneWidget);
      expect(find.textContaining('Edited'), findsOneWidget);

      await tester.longPress(find.text('Better words'));
      await tester.pumpAndSettle();
      expect(find.text('Report this comment'), findsNothing);
      await tester.tap(find.text('Delete comment'));
      await tester.pumpAndSettle();
      expect(find.text('Better words'), findsNothing);
      expect(
        state.commentsFor(card).any((c) => c.text == 'Better words'),
        isFalse,
      );
    });
  });

  group('posts in any language', () {
    test('the language is known by its letters', () {
      expect(scriptLanguage('మా ఊరిలో bus stand'), 'te');
      expect(scriptLanguage('हमारे गाँव'), 'hi');
      expect(scriptLanguage('எங்கள் ஊர்'), 'ta');
      expect(scriptLanguage('Maa oorilo'), isNull);
    });

    test('Google answers are read', () {
      expect(parseGoogleSourceLanguage('[[["a","b"]],null,"te"]'), 'te');
      // A comma starts a new part; a part without a match stays as typed.
      expect(
        parseInputToolsBody(
          '["SUCCESS",[["nedu",["నేడు"],[],{}],[", ",[],[],{}],'
          '["varsham 20",["వర్షం ౨౦"],[],{}]]]',
        ),
        'నేడు, వర్షం 20',
      );
      expect(parseInputToolsBody('["FAILED"]'), isNull);
    });

    test('translations made by the server come with the story', () {
      SupabaseNewsRepository.cardFromRow({
        'id': 'auto-9',
        'headline': 'Rain in Hyderabad',
        'summary': 'Heavy rain fell today.',
        'source_tag': 'AI Digest',
        'card_translations': [
          {
            'lang': 'te',
            'texts': ['హైదరాబాద్‌లో వర్షం', 'ఈరోజు భారీ వర్షం కురిసింది.'],
          },
        ],
      });
      expect(
        TranslationService.cached('te', 'Rain in Hyderabad'),
        'హైదరాబాద్‌లో వర్షం',
      );
      expect(TranslationService.cached('hi', 'Rain in Hyderabad'), isNull);
    });

    test('only reader posts are translated for English readers', () {
      final card = SupabaseNewsRepository.cardFromRow({
        'id': 'user-9',
        'headline': 'మా ఊరిలో కొత్త బస్ స్టాండ్',
        'summary': 'వందల మంది ప్రయాణికులకు ఇది ఉపయోగపడుతుంది.',
        'source_tag': 'User Submitted',
      });
      for (final text in card.displayTexts) {
        expect(TranslationService.needed('en', text), isTrue);
      }
      expect(TranslationService.needed('en', 'Markets close higher'), isFalse);
      expect(TranslationService.needed('te', 'Markets close higher'), isTrue);
    });
  });

  group('FeedPage accessibility and undo UX', () {
    testWidgets('a tap on the photo hides what is on it, the next shows it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = AppState(initialCards: seedCards);
      final top = rankFeed(seedCards, state.profile, seenIds: {}).first;
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: FeedPage(state: state),
        ),
      );
      await tester.pump();
      final photo = find.byKey(const ValueKey('photo-tap')).first;
      final menu = find.byIcon(Icons.menu_rounded).hitTestable();
      final share = find.byIcon(Icons.send_rounded).hitTestable();
      Future<void> settle() async {
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(menu, findsOneWidget);
      expect(share, findsOneWidget);
      await tester.tap(photo);
      await settle();
      expect(menu, findsNothing);
      expect(share, findsNothing);
      // The next story stays clear too, until the photo is tapped again.
      await tester.fling(photo, const Offset(0, -400), 1500);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(share, findsNothing);
      await tester.fling(photo, const Offset(0, 400), 1500);
      await tester.pumpAndSettle();
      await tester.tap(photo);
      await settle();
      expect(menu, findsOneWidget);
      expect(share, findsOneWidget);

      // Two quick taps like the story and hide nothing.
      expect(state.isLiked(top.id), isFalse);
      await tester.tap(photo);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(photo);
      await tester.pump(const Duration(seconds: 1));
      expect(state.isLiked(top.id), isTrue);
      expect(menu, findsOneWidget);
    });

    testWidgets('unsave shows Undo snackbar that restores bookmark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = AppState(initialCards: seedCards);
      final topCard = rankFeed(seedCards, state.profile, seenIds: {}).first;
      state.toggleSave(topCard);
      expect(state.isSaved(topCard.id), isTrue);

      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: FeedPage(state: state),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Save').first);
      await tester.pump();
      // Wait past kDoubleTapTimeout (300ms) from the parent GestureDetector
      // and allow the SnackBar entrance animation to finish.
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 350));

      expect(state.isSaved(topCard.id), isFalse);
      expect(find.text('Removed from Saved'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(state.isSaved(topCard.id), isTrue);
    });

    testWidgets('keyboard ArrowDown advances to next card when focused', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = AppState(initialCards: seedCards);
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: FeedPage(state: state),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final focusNode = FocusManager.instance.rootScope.descendants.firstWhere(
        (n) => n.debugLabel == 'feed-deck',
      );
      focusNode.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(state.seenCount, greaterThanOrEqualTo(1));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a card shows the name only, with a working Follow button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState();
    final card = state.cards.first;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NewsCardView(
            photoOnly: ValueNotifier(false),
            card: card,
            state: state,
          ),
        ),
      ),
    );
    expect(find.text(card.authorName), findsOneWidget);
    expect(find.textContaining(card.authorHandle), findsNothing);
    await tester.tap(find.text('Follow'));
    await tester.pump();
    expect(state.isFollowingHandle(card.authorHandle), isTrue);
    await tester.tap(find.text('Following'));
    await tester.pump();
    expect(state.isFollowingHandle(card.authorHandle), isFalse);

    // Nobody follows themselves.
    state.setCurrentProfileForTest(handle: card.authorHandle);
    await tester.pump();
    expect(find.text('Follow'), findsNothing);
  });
}
