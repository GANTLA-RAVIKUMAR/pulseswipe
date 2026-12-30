import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulseswipe/app_state.dart';
import 'package:pulseswipe/chat_pages.dart';
import 'package:pulseswipe/demo_data.dart';
import 'package:pulseswipe/demo_data_generated.dart';
import 'package:pulseswipe/main.dart';
import 'package:pulseswipe/models.dart';
import 'package:pulseswipe/notifications_page.dart';
import 'package:pulseswipe/services/news_repository.dart';
import 'package:pulseswipe/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Real-time notification bug fixes', () {
    test('totalUnread counts messages from the 100 community users and respects mute', () {
      final s = AppState();
      final user = seedDummyUsers.first;
      final contact = user.toContact();

      expect(s.contactById(user.id)?.id, user.id);
      s.ingestRemoteDm(
        user.id,
        DmMessage(
          id: 'dm-dummy-1',
          fromMe: false,
          text: 'Hey from community user!',
          createdAt: DateTime.now().toUtc(),
        ),
      );
      expect(s.unreadFor(contact), 1);
      expect(s.totalUnread, 1);
      expect(s.unreadNotificationCount, 1);
      expect(s.consumePendingAlert()?.targetId, user.id);

      // Muting silences badge across community user threads too.
      s.toggleMute(user.id);
      expect(s.totalUnread, 0);
    });

    test(
      'incoming DM while chat is already open auto-marks read with no toast',
      () {
        final s = AppState();
        final priya = seedContacts.firstWhere((c) => c.id == 'u-priya');
        s.setActiveContact(priya.id);

        s.ingestRemoteDm(
          priya.id,
          DmMessage(
            id: 'dm-open-1',
            fromMe: false,
            text: 'Reading live right now',
            createdAt: DateTime.now().toUtc(),
          ),
        );

        expect(s.unreadFor(priya), 0);
        expect(s.totalUnread, 0);
        expect(s.unreadNotificationCount, 0);
        expect(s.consumePendingAlert(), isNull);
      },
    );

    test(
      'new story arriving while Feed tab is active skips stale nav badge',
      () {
        final s = AppState();
        s.setFeedTabActive(true);
        s.noteNewNewsArrived(2, latestCard: seedCards.first);
        expect(s.newNewsCount, 0);
        // Notification center records it already read because user is on Feed.
        expect(s.notifications.length, 1);
        expect(s.notifications.first.isRead, isTrue);

        s.setFeedTabActive(false);
        s.noteNewNewsArrived(1, latestCard: seedCards[1]);
        expect(s.newNewsCount, 1);
        expect(s.unreadNotificationCount, 1);
      },
    );

    test('ingestRemoteDm sorts by createdAt and dedupes by id', () {
      final s = AppState();
      final t1 = DateTime.utc(2026, 12, 26, 8, 0);
      final t2 = DateTime.utc(2026, 12, 26, 8, 5);
      s.ingestRemoteDm(
        'u-rahul',
        DmMessage(id: 'm2', fromMe: false, text: 'second', createdAt: t2),
      );
      s.ingestRemoteDm(
        'u-rahul',
        DmMessage(id: 'm1', fromMe: false, text: 'first', createdAt: t1),
      );
      s.ingestRemoteDm(
        'u-rahul',
        DmMessage(id: 'm1', fromMe: false, text: 'dup', createdAt: t1),
      );
      final msgs = s.threadFor('u-rahul');
      expect(msgs.length, 2);
      expect(msgs.first.text, 'first');
      expect(msgs.last.text, 'second');
    });

    test('toggleDmReaction and updateRemoteDmReactions update live state', () {
      final s = AppState();
      final msg = DmMessage(
        id: 'dm-react-1',
        fromMe: false,
        text: 'Nice story',
        createdAt: DateTime.now().toUtc(),
      );
      s.ingestRemoteDm('u-priya', msg);
      s.toggleDmReaction('u-priya', msg, '🔥');
      expect(s.hasReacted('dm-react-1', '🔥'), isTrue);
      expect(msg.reactions['🔥'], 1);

      s.toggleDmReaction('u-priya', msg, '🔥');
      expect(s.hasReacted('dm-react-1', '🔥'), isFalse);
      expect(msg.reactions.containsKey('🔥'), isFalse);

      s.updateRemoteDmReactions('u-priya', 'dm-react-1', {'😮': 3});
      expect(s.threadFor('u-priya').last.reactions['😮'], 3);
    });

    test('live mode never injects fake dummy comments onto real cards', () {
      final live = AppState(initialCards: [seedCards.first]);
      expect(live.isLiveMode, isTrue);
      expect(live.commentsFor(live.cards.first), isEmpty);

      live.setCurrentProfileForTest(handle: '@you');
      live.ingestRemoteComment(
        live.cards.first.id,
        CardComment(
          id: 'c-live-1',
          authorHandle: '@reader',
          text: 'Real comment!',
          timeLabel: 'now',
          createdAt: DateTime.now().toUtc(),
        ),
      );
      expect(live.commentsFor(live.cards.first).length, 1);
      // Since card is not authored by @you and @you hasn't commented, no spam alert.
      expect(live.unreadNotificationCount, 0);
    });

    test('comment from someone else on own post creates live notification', () {
      final own = NewsCard(
        id: 'own-post-1',
        category: NewsCategory.tech,
        headline: 'My own live post headline',
        summary: 'Summary text for testing real comment notifications.',
        sourceTag: 'User Submitted',
        authorHandle: '@alice',
        authorName: 'Alice',
        timeLabel: 'now',
        vScore: 70,
        tags: const ['tech'],
      );
      final s = AppState(initialCards: [own])
        ..setCurrentProfileForTest(handle: '@alice', name: 'Alice');

      s.ingestRemoteComment(
        own.id,
        CardComment(
          id: 'c-own-1',
          authorHandle: '@bob',
          text: 'Great report!',
          timeLabel: 'now',
          createdAt: DateTime.now().toUtc(),
        ),
      );

      expect(s.unreadNotificationCount, 1);
      expect(s.notifications.first.kind, NotificationKind.comment);
      expect(s.consumePendingAlert()?.body, contains('Great report!'));
    });

    test('notificationFromRow parses DB rows and mark-read persists', () async {
      final parsed = SupabaseNewsRepository.notificationFromRow({
        'id': 'n-1',
        'kind': 'comment',
        'title': 'New comment',
        'body': 'Someone replied',
        'target_id': 'tech-gemini',
        'actor_handle': '@bob',
        'is_read': false,
        'created_at': '2026-12-26T08:30:00Z',
      });
      expect(parsed.kind, NotificationKind.comment);
      expect(parsed.actorHandle, '@bob');

      final first = AppState();
      first.loadRemoteNotifications([parsed]);
      expect(first.unreadNotificationCount, 1);
      first.markNotificationRead('n-1');
      expect(first.unreadNotificationCount, 0);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final restored = AppState();
      await restored.loadLocalState();
      restored.loadRemoteNotifications([parsed]);
      expect(restored.unreadNotificationCount, 0);
    });
  });

  group('Notifications and DM list widgets', () {
    testWidgets('the Notifications tab renders items and marks all read', (
      tester,
    ) async {
      final s = AppState();
      s.ingestRemoteNotification(
        AppNotification(
          id: 'n-ui-1',
          kind: NotificationKind.reaction,
          title: 'Priya Nair',
          body: 'Check this update',
          targetId: 'u-priya',
          actorHandle: '@priya_moves',
          createdAt: DateTime.now().toUtc(),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: Scaffold(body: NotificationsView(state: s)),
        ),
      );
      await tester.pump();

      expect(find.text('Priya Nair'), findsOneWidget);
      expect(find.text('Check this update'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);

      await tester.tap(find.text('Mark all read'));
      await tester.pump();
      expect(s.unreadNotificationCount, 0);
      expect(find.text('Mark all read'), findsNothing);
    });

    testWidgets(
      'DmListPage displays mute icon and unread badge for community user',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 2532);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final s = AppState();
        final priya = seedContacts.firstWhere((c) => c.id == 'u-priya');
        s.toggleMute(priya.id);
        s.ingestRemoteDm(
          seedDummyUsers.first.id,
          DmMessage(
            id: 'dm-ui-dummy',
            fromMe: false,
            text: 'Hello!',
            createdAt: DateTime.now().toUtc(),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: PulseTheme.data(),
            home: DmListPage(state: s),
          ),
        );
        await tester.pump();

        expect(find.byIcon(Icons.notifications_off_outlined), findsWidgets);
        expect(find.text('1'), findsWidgets);
      },
    );

    testWidgets('Chats counts both and has a tab for each', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final s = AppState();
      s.ingestRemoteDm(
        seedDummyUsers.first.id,
        DmMessage(
          id: 'dm-tabs',
          fromMe: false,
          text: 'Hello!',
          createdAt: DateTime.now().toUtc(),
        ),
      );
      s.ingestRemoteNotification(
        AppNotification(
          id: 'n-tabs',
          kind: NotificationKind.news,
          title: 'Big story',
          body: 'Read it now',
          createdAt: DateTime.now().toUtc(),
        ),
      );
      // The message also made an alert, but counts once.
      expect(s.chatsBadgeCount, 2);
      expect(s.activity.single.id, 'n-tabs');

      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: DmListPage(state: s),
        ),
      );
      await tester.pump();
      expect(find.text('Search name or @username'), findsOneWidget);
      expect(find.text('Big story'), findsNothing);
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Big story'), findsOneWidget);
      expect(find.text('Search name or @username'), findsNothing);
      await tester.tap(find.text('Mark all read'));
      await tester.pump();
      expect(s.chatsBadgeCount, 1);
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(find.text('Search name or @username'), findsOneWidget);
    });

    testWidgets('an alert never covers the message box', (tester) async {
      final s = AppState();
      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                page = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      ScaffoldMessenger.of(page).showSnackBar(
        SnackBar(
          content: const Text('Hello'),
          action: SnackBarAction(label: 'View', onPressed: () {}),
        ),
      );
      await tester.pumpAndSettle();
      Navigator.of(page).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatThreadPage(state: s, contact: seedContacts.first),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      await tester.enterText(find.byType(TextField), 'Reply');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      expect(s.threadFor(seedContacts.first.id).single.text, 'Reply');
    });

    testWidgets('the feed has no bell and fits 320x568', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const PulseSwipeApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.notifications_none_rounded), findsNothing);
      expect(find.byIcon(Icons.notifications_active_rounded), findsNothing);
    });
  });
}
