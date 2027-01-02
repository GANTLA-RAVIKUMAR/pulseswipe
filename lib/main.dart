// PulseSwipe (InstaNews) — social-first AI short news.
//
// Features:
//   * Vertical swipe news deck with categories, goal mode, and weighted ranking
//   * Instagram-style DM sharing with rich news cards & Supabase realtime
//   * Citizen Post News composer with local rule check + Supabase upload
//   * Local persistence (SharedPreferences) + Supabase fallback to demo data

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, PostgresChangeEvent, RealtimeChannel;

import 'avatar_picker.dart';
import 'app_state.dart';
import 'card_photo.dart';
import 'chat_pages.dart';
import 'feed_drawer.dart';
import 'feed_page.dart';
import 'language_fonts.dart';
import 'models.dart';
import 'moderation.dart';
import 'news_wall.dart';
import 'post_page.dart';
import 'places.dart';
import 'reader_prefs.dart';
import 'recommendation.dart';
import 'services/news_repository.dart';
import 'services/install_service.dart';
import 'services/supabase_client.dart';
import 'login_page.dart';
import 'services/auth_service.dart';
import 'services/profile_service.dart';
import 'services/push_service.dart';
import 'services/username_rules.dart';
import 'social.dart';
import 'localization.dart';
import 'theme.dart';
import 'user_profile_page.dart';
import 'welcome_page.dart';

void _installErrorBoundary() {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Unhandled Flutter error: ${details.exceptionAsString()}');
  };
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final bg = isDark ? PulseColors.backgroundDark : PulseColors.background;
    final fg = isDark ? PulseColors.foregroundDark : PulseColors.foreground;
    final muted = isDark
        ? PulseColors.mutedForegroundDark
        : PulseColors.mutedForeground;
    return Material(
      color: bg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: PulseColors.primary,
              ),
              const SizedBox(height: 12),
              Text(
                'Something went wrong',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Please switch tabs or refresh to continue reading.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorBoundary();
  InstallService.instance.init();
  await loadThemeMode();
  final readerReady = _prepareReader();

  // Connect APIs: Supabase first (publishable key via --dart-define),
  // demo seed data as fallback so the app always runs. Key values are
  // never printed. VAPI_API_KEY is validated separately by
  // tool/check_api_keys.ps1 — it is not used by the Flutter client.
  NewsPage? initialPage;
  try {
    final client = await PulseSupabase.init();
    if (client != null) {
      final page = await SupabaseNewsRepository(client)
          .fetchPage(limit: SupabaseNewsRepository.defaultPageSize, offset: 0);
      initialPage = page;
    }
  } catch (e) {
    debugPrint('Supabase cards fetch failed, using demo data: $e');
  }

  // The splash is still up: have the first story ready behind it.
  final reader = await readerReady;
  if (reader.welcomed) {
    await _warmOpening(initialPage?.items, reader);
  } else {
    // The start screen's photos, so it does not open half empty.
    await Future.wait([
      for (final card in wallStories(initialPage?.items ?? const []).take(6))
        warmCardPhoto(card.imageUrl!),
    ]).timeout(const Duration(seconds: 3), onTimeout: () => const []);
  }
  runApp(
    PulseSwipeApp(
      initialCards: initialPage?.items,
      reader: reader,
      initialHasMore: initialPage?.hasMore ?? false,
      initialNextOffset: initialPage?.nextOffset ?? 0,
    ),
  );
}

/// The reader's choices, with the fonts and saved translations of their
/// language ready.
Future<ReaderPrefs> _prepareReader() async {
  final reader = await ReaderPrefs.load();
  final code = languageCodeForDisplay(reader.language ?? 'English');
  if (code != 'en') {
    await Future.wait([loadLanguageFonts(code), TranslationService.restore()])
        .timeout(const Duration(seconds: 3), onTimeout: () => const []);
  }
  return reader;
}

/// Loads the photo and translation of the first story [reader] will see.
Future<void> _warmOpening(List<NewsCard>? cards, ReaderPrefs reader) async {
  final opening = rankFeed(
    (cards ?? const []).where(isFeedFresh).toList(),
    InterestProfile()
      ..location = reader.location
      ..topics = reader.topics,
    seenIds: const {},
  );
  if (opening.isEmpty) return;
  final first = opening.first;
  final photo = first.imageUrl ?? '';
  await Future.wait([
    if (photo.isNotEmpty) warmCardPhoto(photo),
    TranslationService.prepare(
      reader.language ?? 'English',
      first.displayTexts,
    ).timeout(const Duration(seconds: 2), onTimeout: () {}),
  ]);
}

// Theme mode (Day/Night only, no System) lives in theme.dart:
// themeModeNotifier + ThemeToggleIconButton (top-right sun/moon switch).

class PulseSwipeApp extends StatelessWidget {
  const PulseSwipeApp({
    super.key,
    this.initialCards,
    this.reader = const ReaderPrefs(welcomed: true),
    this.initialHasMore = false,
    this.initialNextOffset = 0,
  });

  /// Choices from an earlier visit; the welcome screen shows until made.
  final ReaderPrefs reader;

  /// Cards loaded from Supabase at startup; null = built-in demo cards.
  final List<NewsCard>? initialCards;
  final bool initialHasMore;
  final int initialNextOffset;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'InstaNews',
          debugShowCheckedModeBanner: false,
          theme: PulseTheme.data(),
          darkTheme: PulseTheme.data(brightness: Brightness.dark),
          themeMode: mode,
          color: mode == ThemeMode.dark
              ? PulseColors.surfaceDark
              : PulseColors.card,
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: PulseTheme.systemBars(Theme.of(context).brightness),
            child: _AppColumn(child: child!),
          ),
          home: _Home(
            initialCards: initialCards,
            reader: reader,
            initialHasMore: initialHasMore,
            initialNextOffset: initialNextOffset,
          ),
        );
      },
    );
  }
}

/// The welcome screen on a first visit, then the app. Someone arriving
/// through a shared link reads that story first.
class _Home extends StatefulWidget {
  const _Home({
    required this.initialCards,
    required this.reader,
    required this.initialHasMore,
    required this.initialNextOffset,
  });

  final List<NewsCard>? initialCards;
  final ReaderPrefs reader;
  final bool initialHasMore;
  final int initialNextOffset;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  late ReaderPrefs _reader = widget.reader;
  late final List<NewsCard> _stories = wallStories(
    widget.initialCards ?? const [],
  );
  late bool _sharedStory = storyIdFromLink(Uri.base) != null;

  Future<void> _welcomed(ReaderPrefs reader) async {
    await reader.save();
    await _warmOpening(
      widget.initialCards,
      reader,
    ).timeout(const Duration(seconds: 4), onTimeout: () {});
    if (mounted) setState(() => _reader = reader);
  }

  @override
  Widget build(BuildContext context) {
    if (!_reader.welcomed && !_sharedStory) {
      return WelcomePage(
        initial: _reader,
        onDone: _welcomed,
        stories: _stories,
      );
    }
    return _ShellPage(
      initialCards: widget.initialCards,
      reader: _reader,
      initialHasMore: widget.initialHasMore,
      initialNextOffset: widget.initialNextOffset,
      openSharedStory: _sharedStory,
      onSharedStoryClosed: () => setState(() => _sharedStory = false),
    );
  }
}

/// Keeps every page, sheet and drawer in one phone-width column on wide
/// screens, and reports that width through MediaQuery.
class _AppColumn extends StatelessWidget {
  const _AppColumn({required this.child});

  static const double maxWidth = 520;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= maxWidth) return child;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: MediaQuery(
            data: media.copyWith(size: Size(maxWidth, media.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}

class _ShellPage extends StatefulWidget {
  const _ShellPage({
    required this.initialCards,
    required this.reader,
    required this.initialHasMore,
    required this.initialNextOffset,
    required this.openSharedStory,
    required this.onSharedStoryClosed,
  });

  final List<NewsCard>? initialCards;
  final ReaderPrefs reader;
  final bool openSharedStory;
  final VoidCallback onSharedStoryClosed;
  final bool initialHasMore;
  final int initialNextOffset;

  @override
  State<_ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<_ShellPage> {
  late final AppState _state =
      AppState(
        initialCards: widget.initialCards,
        initialLanguage: widget.reader.language,
        initialLocation: widget.reader.location,
        initialTopics: widget.reader.topics,
      )..configurePagination(
        hasMore: widget.initialHasMore,
        nextOffset: widget.initialNextOffset,
      );
  final GlobalKey<ScaffoldState> _rootScaffoldKey = GlobalKey<ScaffoldState>();
  NewsCategory _feedFilter = NewsCategory.all;
  int _index = 0;
  final PageController _pages = PageController();

  /// How far the finger has pulled past the first page.
  double _pulledPastStart = 0;

  /// Bumped on every drawer choice so the feed re-filters even when the
  /// category itself did not change (goal set, algorithm reset).
  int _filterRequest = 0;
  Timer? _clockTimer;
  RealtimeChannel? _dmChannel;

  /// Account whose chats are loaded.
  String? _chatsOf;

  /// Read marks and saved lists; chats load after them.
  late final Future<void> _localState = _state.loadLocalState();
  RealtimeChannel? _commentsChannel;
  RealtimeChannel? _notificationsChannel;
  StreamSubscription<dynamic>? _authSub;
  String? _lastShownSyncError;

  @override
  void initState() {
    super.initState();
    _state.setFeedTabActive(_index == 0);
    _state.addListener(_onStateChanged);
    _clockTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _state.tickClock(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_openSharedStory());
      unawaited(_bootstrapAsync());
    });
    _authSub = PulseAuth.authStateChanges.listen((event) {
      if (event.event == AuthChangeEvent.signedIn ||
          event.event == AuthChangeEvent.initialSession) {
        unawaited(_loadOwnProfile());
        unawaited(_startChats());
      } else if (event.event == AuthChangeEvent.signedOut) {
        ProfileService.forget();
        _state.clearOwnProfile();
        _stopChats();
      }
    });
  }

  /// Loads persisted read timestamps/prefs BEFORE fetching remote DMs &
  /// notifications so old messages never flash falsely unread.
  Future<void> _bootstrapAsync() async {
    _state.loadMissingTranslations();
    await _loadOwnProfile();
    await _localState;
    await Future.wait([
      _startChats(),
      _loadAndSubscribeComments(),
      _loadAndSubscribeNotifications(),
    ]);
    await _loadKeptCards();
  }

  void _onFilterChanged(NewsCategory category) =>
      setState(() => _feedFilter = category);

  void _requestFilter(NewsCategory category) => setState(() {
    _feedFilter = category;
    _filterRequest++;
  });

  void _showFeed() => _pages.jumpToPage(0);

  /// The page changed, by a sideways swipe or from the bottom bar.
  void _onPageChanged(int index) {
    // Leaving a form or search closes its keyboard.
    if (index != 0) FocusManager.instance.primaryFocus?.unfocus();
    _state.setFeedTabActive(index == 0);
    HapticFeedback.mediumImpact();
    setState(() => _index = index);
  }

  /// News is the first page, so swiping right there opens the menu instead.
  bool _onPageScroll(ScrollNotification notice) {
    if (notice.depth != 0 || notice.metrics.axis != Axis.horizontal) {
      return false;
    }
    if (notice is ScrollStartNotification) {
      _pulledPastStart = 0;
    } else if (notice is OverscrollNotification && notice.overscroll < 0) {
      final before = _pulledPastStart;
      _pulledPastStart -= notice.overscroll;
      if (before < 48 && _pulledPastStart >= 48) {
        _rootScaffoldKey.currentState?.openDrawer();
      }
    }
    return false;
  }

  void _onStateChanged() {
    if (!mounted) return;
    unawaited(_offerNewsAlerts());
    final err = _state.syncError;
    if (err != null && err != _lastShownSyncError) {
      _lastShownSyncError = err;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      _state.setSyncError(null);
      _lastShownSyncError = null;
    }

    final alert = _state.consumePendingAlert();
    if (alert != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            persist: false,
            content: Text(
              alert.body.isEmpty
                  ? alert.title
                  : '${alert.title}: ${alert.body}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            action: alert.targetId == null
                ? null
                : SnackBarAction(
                    label: 'View',
                    onPressed: () => _openAlert(alert),
                  ),
          ),
        );
    }
  }

  void _openAlert(AppNotification alert) {
    _state.markNotificationRead(alert.id);
    final targetId = alert.targetId;
    if (targetId == null || targetId.isEmpty) return;
    if (alert.kind == NotificationKind.dm ||
        alert.kind == NotificationKind.reaction) {
      final contact = _state.contactById(targetId);
      if (contact != null) {
        _state.markContactRead(contact.id);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatThreadPage(state: _state, contact: contact),
          ),
        );
      } else {
        _pages.jumpToPage(1);
      }
      return;
    }
    unawaited(_openStory(targetId));
  }

  @override
  void dispose() {
    _state.removeListener(_onStateChanged);
    _clockTimer?.cancel();
    _pages.dispose();
    unawaited(_authSub?.cancel());
    final client = PulseSupabase.client;
    if (client != null) {
      for (final channel in [
        _dmChannel,
        _commentsChannel,
        _notificationsChannel,
      ]) {
        if (channel != null) unawaited(client.removeChannel(channel));
      }
    }
    super.dispose();
  }

  static const String _prefAlertsOffered = 'pulseswipe_alerts_offered';
  bool _alertsOffered = false;

  /// After a few stories, offers phone notifications once, ever.
  Future<void> _offerNewsAlerts() async {
    if (_alertsOffered || _state.seenCount < 5) return;
    _alertsOffered = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefAlertsOffered) ?? false) return;
      if (await PushService.status() != PushStatus.off || !mounted) return;
      await prefs.setBool(_prefAlertsOffered, true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: const Text('Get big stories even when the app is closed?'),
          action: SnackBarAction(
            label: 'Turn on',
            onPressed: () => unawaited(
              PushService.enable().then<void>(
                (_) {},
                onError: (Object e) {
                  debugPrint('News alerts: $e');
                },
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      debugPrint('News alerts offer skipped: $e');
    }
  }

  /// Opens the story from a shared link on top of the feed, however old.
  Future<void> _openSharedStory() async {
    final id = storyIdFromLink(Uri.base);
    if (id == null || !widget.openSharedStory) return;
    await _openStory(id);
    if (mounted) widget.onSharedStoryClosed();
  }

  Future<void> _openStory(String id) async {
    var card = _state.cardById(id);
    final client = PulseSupabase.client;
    if (card == null && client != null) {
      try {
        final found = await SupabaseNewsRepository(client).fetchByIds([id]);
        _state.addCards(found);
        card = found.isEmpty ? null : found.first;
      } catch (e) {
        debugPrint('Shared story fetch failed: $e');
      }
    }
    if (!mounted) return;
    if (card == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This story is no longer available')),
      );
      return;
    }
    final story = card;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NewsDetailPage(state: _state, card: story),
      ),
    );
  }

  /// Saved, liked, commented and chat-shared stories stay reachable after
  /// they leave the one-week feed.
  Future<void> _loadKeptCards() async {
    final client = PulseSupabase.client;
    final ids = _state.missingCardIds;
    if (client == null || ids.isEmpty) return;
    try {
      _state.addCards(await SupabaseNewsRepository(client).fetchByIds(ids));
    } catch (e) {
      debugPrint('Saved stories fetch failed: $e');
    }
  }

  Future<void> _loadOwnProfile() async {
    final profile = await ProfileService.ensureProfile();
    if (profile == null) return;
    _state.applyOwnProfile(profile);
    final client = PulseSupabase.client;
    if (client == null) return;
    try {
      _state.addCards(
        await SupabaseNewsRepository(client).fetchByAuthor(profile.handle),
      );
    } catch (e) {
      debugPrint('Own posts fetch failed: $e');
    }
  }

  void _stopChats() {
    _chatsOf = null;
    final channel = _dmChannel;
    _dmChannel = null;
    final client = PulseSupabase.client;
    if (channel != null && client != null) {
      unawaited(client.removeChannel(channel));
    }
    _state.clearChats();
  }

  /// Loads the signed-in reader's chats and follows new messages.
  Future<void> _startChats() async {
    final client = PulseSupabase.client;
    final me = client?.auth.currentUser?.id;
    if (client == null || me == null || _chatsOf == me) return;
    if (_chatsOf != null) _stopChats();
    _chatsOf = me;
    await _localState;
    final repository = SupabaseNewsRepository(client);

    Future<void> loadDetails() async {
      try {
        _state.addPeople(await repository.fetchPeople(_state.unknownPartners));
      } catch (e) {
        debugPrint('Chat partners fetch failed: $e');
      }
      await _loadKeptCards();
      try {
        final newest = await repository.fetchNewestPeople();
        _state.setNewestPeople([
          for (final person in newest)
            if (person.id != me) person,
        ]);
      } catch (e) {
        debugPrint('Suggested people fetch failed: $e');
      }
    }

    try {
      _state.loadRemoteDms(await repository.fetchChats(me));
      await loadDetails();
    } catch (e) {
      debugPrint('Chats fetch failed: $e');
    }
    if (!mounted || _chatsOf != me) return;
    try {
      _dmChannel = client
          .channel('chats_$me')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) async {
              final row = payload.newRecord;
              final partner = SupabaseNewsRepository.partnerOf(row, me);
              // The name first, so the alert can show it.
              if (_state.contactById(partner) == null) {
                try {
                  _state.addPeople(await repository.fetchPeople([partner]));
                } catch (e) {
                  debugPrint('Chat partner fetch failed: $e');
                }
              }
              _state.ingestRemoteDm(
                partner,
                SupabaseNewsRepository.dmFromRow(row, me),
              );
              if (row['news_id'] != null) await _loadKeptCards();
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              final row = payload.newRecord;
              final message = SupabaseNewsRepository.dmFromRow(row, me);
              _state.updateRemoteDmReactions(
                SupabaseNewsRepository.partnerOf(row, me),
                message.id,
                message.reactions,
              );
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Chats realtime subscription failed: $e');
      _dmChannel = null;
    }
  }

  Future<void> _loadAndSubscribeComments() async {
    final client = PulseSupabase.client;
    if (client == null) return;
    try {
      _commentsChannel = client
          .channel('card_comments_live')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'card_comments',
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                _state.removeComment('${payload.oldRecord['id']}');
                return;
              }
              final row = payload.newRecord;
              final cardId = row['card_id'] as String?;
              if (cardId == null || cardId.isEmpty) return;
              final comment = SupabaseNewsRepository.commentFromRow(row);
              if (payload.eventType == PostgresChangeEvent.update) {
                _state.applyChangedComment(cardId, comment);
              } else {
                _state.ingestRemoteComment(cardId, comment);
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Comments realtime subscription failed: $e');
      _commentsChannel = null;
    }
  }

  Future<void> _loadAndSubscribeNotifications() async {
    final client = PulseSupabase.client;
    if (client == null) return;
    try {
      final remote = await SupabaseNewsRepository(client).fetchNotifications();
      _state.loadRemoteNotifications(remote);
    } catch (e) {
      debugPrint('Notifications fetch failed: $e');
    }
    try {
      _notificationsChannel = client
          .channel('notifications_live')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            callback: (payload) {
              _state.ingestRemoteNotification(
                SupabaseNewsRepository.notificationFromRow(payload.newRecord),
              );
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Notifications realtime subscription failed: $e');
      _notificationsChannel = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _state,
      builder: (context, _) {
        final unread = _state.chatsBadgeCount;
        final newNews = _state.newNewsCount;
        final strings = AppStrings(_state.language);
        return Scaffold(
          // The drawer lives on the root scaffold so its scrim also dims
          // the bottom navigation bar.
          key: _rootScaffoldKey,
          drawerEnableOpenDragGesture: _index == 0,
          drawer: Drawer(
            backgroundColor: Theme.of(context).colorScheme.surface,
            child: FeedDrawer(
              state: _state,
              currentFilter: _feedFilter,
              onSelectCategory: _requestFilter,
              onResetAlgorithm: () => _requestFilter(NewsCategory.all),
            ),
          ),
          body: NotificationListener<ScrollNotification>(
            onNotification: _onPageScroll,
            child: PageView(
              controller: _pages,
              onPageChanged: _onPageChanged,
              physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
              children: [
                _KeptPage(
                  child: FeedPage(
                    state: _state,
                    drawerScaffoldKey: _rootScaffoldKey,
                    filter: _feedFilter,
                    filterRequest: _filterRequest,
                    onFilterChanged: _onFilterChanged,
                  ),
                ),
                _KeptPage(child: DmListPage(state: _state)),
                _KeptPage(
                  child: PostNewsPage(state: _state, onPublished: _showFeed),
                ),
                _KeptPage(
                  child: SavedPage(state: _state, onBrowseNews: _showFeed),
                ),
                _KeptPage(
                  child: ProfilePage(
                    state: _state,
                    onPostTap: () => _pages.jumpToPage(2),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _pages.jumpToPage,
            destinations: [
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: newNews > 0 && _index != 0,
                  label: Text('$newNews'),
                  child: const Icon(Icons.newspaper_outlined),
                ),
                selectedIcon: const Icon(Icons.newspaper_rounded),
                label: strings.navNews,
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: const Icon(Icons.chat_bubble_outline_rounded),
                ),
                selectedIcon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: const Icon(Icons.chat_bubble_rounded),
                ),
                label: strings.navChats,
              ),
              NavigationDestination(
                icon: const Icon(Icons.add_circle_outline_rounded),
                selectedIcon: const Icon(Icons.add_circle_rounded),
                label: strings.navPost,
              ),
              NavigationDestination(
                icon: const Icon(Icons.bookmark_border_rounded),
                selectedIcon: const Icon(Icons.bookmark_rounded),
                label: strings.navSaved,
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline_rounded),
                selectedIcon: const Icon(Icons.person_rounded),
                label: strings.navMe,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Keeps a main page as the reader left it while another one is shown.
class _KeptPage extends StatefulWidget {
  const _KeptPage({required this.child});

  final Widget child;

  @override
  State<_KeptPage> createState() => _KeptPageState();
}

class _KeptPageState extends State<_KeptPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

// ---------------------------------------------------------------------------
// Saved cards
// ---------------------------------------------------------------------------

class SavedPage extends StatelessWidget {
  const SavedPage({super.key, required this.state, this.onBrowseNews});

  final AppState state;

  /// Returns to the News tab (shell callback). When null, the CTA is
  /// hidden (standalone usage / tests).
  final VoidCallback? onBrowseNews;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final saved = state.savedCards;
        return Scaffold(
          appBar: AppBar(title: Text(AppStrings(state.language).navSaved)),
          body: saved.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bookmark_border_rounded,
                          size: 56,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No saved cards yet.\nTap the bookmark button on any news card and it will live here.',
                          textAlign: TextAlign.center,
                        ),
                        if (onBrowseNews != null) ...[
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: onBrowseNews,
                            icon: const Icon(Icons.newspaper_rounded),
                            label: const Text('Browse News'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: saved.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final card = saved[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: categoryColor(card.category),
                        child: Icon(
                          categoryIcon(card.category),
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      title: TranslatedText(
                        card.headline,
                        language: state.language,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${AppStrings(state.language).categoryLabel(card.category)} • ${card.sourceTag} • ${card.displayTime}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              NewsDetailPage(state: state, card: card),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Profile + interest-vector visualization
// ---------------------------------------------------------------------------

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.state, this.onPostTap});

  final AppState state;
  final VoidCallback? onPostTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final theme = Theme.of(context);
        final ink = theme.textTheme.bodyLarge!.color!;
        final sub = theme.textTheme.bodySmall!.color!;
        final border = theme.dividerColor;
        final surface = theme.colorScheme.surface;
        final myPosts = publishedBy(state.currentHandle, state.cards);
        final myViews = myPosts.fold<int>(
          0,
          (sum, c) => sum + state.viewsFor(c),
        );
        final myLikes = myPosts.fold<int>(0, (sum, c) => sum + c.likeCount);
        final myComments = myPosts.fold<int>(
          0,
          (sum, c) => sum + c.commentCount,
        );
        final myShares = myPosts.fold<int>(0, (sum, c) => sum + c.shareCount);
        // A real account starts with no followers; none are invented.
        const followers = <UserProfileData>[];
        final following = followingOf(state.currentHandle, state, state.cards);
        final strings = AppStrings(state.language);

        return Scaffold(
          appBar: AppBar(
            title: Text(strings.profileTitle),
            actions: const [ThemeToggleIconButton()],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  // Identity card: avatar, name, handle, prefs, and social counts.
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Semantics(
                              button: true,
                              label: strings.t('profile_picture'),
                              child: InkWell(
                                key: const ValueKey('own-picture'),
                                customBorder: const CircleBorder(),
                                onTap: () => showAvatarPicker(context, state),
                                child: Stack(
                                  children: [
                                    ContactAvatar(
                                      name: state.currentName,
                                      handle: state.currentHandle,
                                      colorSeed: state.currentHandle.length,
                                      radius: 32,
                                    ),
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: ink,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: surface,
                                            width: 2,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.photo_camera_rounded,
                                          size: 11,
                                          color: surface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    state.currentName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontSize: 21,
                                      color: ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          state.currentHandle,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            color: sub,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (PulseAuth.isSignedIn &&
                                          state.hasRealHandle) ...[
                                        const SizedBox(width: 4),
                                        Tooltip(
                                          message: strings.editUsername,
                                          child: InkWell(
                                            onTap: () =>
                                                _showEditUsernameDialog(
                                                  context,
                                                  strings,
                                                ),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Icon(
                                                Icons.edit_rounded,
                                                size: 14,
                                                color: sub,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _prefChip(
                              context,
                              Icons.language_rounded,
                              state.language,
                              'Language',
                              () => _pickOne(
                                context,
                                title: 'Language',
                                icon: Icons.language_rounded,
                                options: appLanguages,
                                current: state.language,
                                onSelected: state.switchLanguage,
                              ),
                            ),
                            _prefChip(
                              context,
                              Icons.location_on_rounded,
                              state.location == allIndia
                                  ? strings.t('all_india')
                                  : state.location,
                              'Location',
                              () async {
                                final place = await showPlacePicker(
                                  context,
                                  strings: strings,
                                  current: state.location,
                                );
                                if (place != null) state.setLocation(place);
                              },
                            ),
                            _prefChip(
                              context,
                              Icons.tune_rounded,
                              state.topics.isEmpty
                                  ? strings.t('topics')
                                  : '${strings.t('topics')}: ${state.topics.length}',
                              'Topics',
                              () async {
                                final topics = await showTopicPicker(
                                  context,
                                  strings: strings,
                                  current: state.topics,
                                );
                                if (topics != null) state.setTopics(topics);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Divider(height: 1, color: border),
                        const SizedBox(height: 12),
                        IntrinsicHeight(
                          child: Row(
                            children: [
                              Expanded(
                                child: _stat(
                                  context,
                                  strings.posts,
                                  myPosts.length,
                                ),
                              ),
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                indent: 4,
                                endIndent: 4,
                                color: border,
                              ),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => _openSocial(
                                    context,
                                    'Followers',
                                    followers,
                                    'No followers found',
                                  ),
                                  child: _stat(
                                    context,
                                    strings.followers,
                                    followers.length,
                                  ),
                                ),
                              ),
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                indent: 4,
                                endIndent: 4,
                                color: border,
                              ),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => _openSocial(
                                    context,
                                    'Following',
                                    following,
                                    'No one is following',
                                  ),
                                  child: _stat(
                                    context,
                                    strings.categoryLabel(
                                      NewsCategory.following,
                                    ),
                                    following.length,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ProfileQuickActions(language: state.language),

                  // Unified activity & reading card (replaces separate rows).
                  const SizedBox(height: 24),
                  Text(
                    strings.yourActivity,
                    style: theme.textTheme.titleMedium?.copyWith(color: ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    strings.activitySub,
                    style: TextStyle(fontSize: 12.5, color: sub),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 8,
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _openCards(
                                      context,
                                      strings.liked,
                                      state.cards
                                          .where((c) => state.isLiked(c.id))
                                          .toList(),
                                      'Nothing liked yet',
                                    ),
                                    child: _iconStat(
                                      context,
                                      Icons.favorite_border_rounded,
                                      strings.liked,
                                      state.likedCount,
                                    ),
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  indent: 6,
                                  endIndent: 6,
                                  color: border,
                                ),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _openCards(
                                      context,
                                      strings.saved,
                                      state.savedCards,
                                      'Nothing saved yet',
                                    ),
                                    child: _iconStat(
                                      context,
                                      Icons.bookmark_border_rounded,
                                      strings.saved,
                                      state.savedCount,
                                    ),
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  indent: 6,
                                  endIndent: 6,
                                  color: border,
                                ),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _openCards(
                                      context,
                                      strings.commented,
                                      state.commentedCards,
                                      'Not commented yet',
                                    ),
                                    child: _iconStat(
                                      context,
                                      Icons.chat_bubble_outline_rounded,
                                      strings.commented,
                                      state.commentedCount,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Divider(height: 1, color: border),
                        IntrinsicHeight(
                          child: Row(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.visibility_outlined,
                                        size: 16,
                                        color: sub,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        strings.viewed,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: sub,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        formatCount(state.viewedCount),
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                indent: 8,
                                endIndent: 8,
                                color: border,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.send_outlined,
                                        size: 15,
                                        color: sub,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        strings.shared,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: sub,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        formatCount(state.sharesSent),
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // My posts grid
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Text(
                        strings.myPosts,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: ink,
                        ),
                      ),
                      if (myPosts.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: border.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${myPosts.length}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: sub,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (myPosts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.article_outlined, size: 28, color: sub),
                          const SizedBox(height: 8),
                          Text(
                            strings.noPostsYet,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: sub, fontSize: 13.5),
                          ),
                          if (onPostTap != null) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: onPostTap,
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                size: 18,
                              ),
                              label: Text(strings.navPost),
                            ),
                          ],
                        ],
                      ),
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 8,
                      ),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Expanded(
                              child: _stat(context, strings.views, myViews),
                            ),
                            VerticalDivider(
                              width: 1,
                              thickness: 1,
                              indent: 4,
                              endIndent: 4,
                              color: border,
                            ),
                            Expanded(
                              child: _stat(context, strings.likes, myLikes),
                            ),
                            VerticalDivider(
                              width: 1,
                              thickness: 1,
                              indent: 4,
                              endIndent: 4,
                              color: border,
                            ),
                            Expanded(
                              child: _stat(
                                context,
                                strings.comments,
                                myComments,
                              ),
                            ),
                            VerticalDivider(
                              width: 1,
                              thickness: 1,
                              indent: 4,
                              endIndent: 4,
                              color: border,
                            ),
                            Expanded(
                              child: _stat(context, strings.shares, myShares),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                            childAspectRatio: 0.85,
                          ),
                      itemCount: myPosts.length,
                      itemBuilder: (context, index) =>
                          _postGridCell(context, state, myPosts[index]),
                    ),
                  ],
                  const SizedBox(height: 16),
                  PrivacyLink(language: state.language),

                  // Recently viewed
                  const SizedBox(height: 24),
                  Text(
                    strings.recentlyViewed,
                    style: theme.textTheme.titleMedium?.copyWith(color: ink),
                  ),
                  const SizedBox(height: 8),
                  if (state.viewedCards.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.history_rounded, size: 22, color: sub),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              strings.nothingViewed,
                              style: TextStyle(color: sub, fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          children: [
                            for (final entry
                                in state.viewedCards
                                    .take(5)
                                    .toList()
                                    .asMap()
                                    .entries) ...[
                              if (entry.key > 0)
                                Divider(
                                  height: 1,
                                  indent: 14,
                                  endIndent: 14,
                                  color: border,
                                ),
                              ListTile(
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: categoryColor(
                                    entry.value.category,
                                  ),
                                  child: Icon(
                                    categoryIcon(entry.value.category),
                                    color: Colors.white,
                                    size: 17,
                                  ),
                                ),
                                title: TranslatedText(
                                  entry.value.headline,
                                  language: state.language,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Text(
                                  '${strings.views} ${formatCount(state.viewsFor(entry.value))} • '
                                  '${strings.likes} ${formatCount(entry.value.likeCount)} • '
                                  '${entry.value.displayTime}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: sub, fontSize: 12),
                                ),
                                trailing: Icon(
                                  Icons.chevron_right_rounded,
                                  color: sub,
                                ),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => NewsDetailPage(
                                      state: state,
                                      card: entry.value,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Username editor (signed-in users only). Client rules give instant
  /// feedback; ProfileService re-checks and the DB trigger is final.
  /// Rule failures keep the dialog open with the reason inline.
  Future<void> _showEditUsernameDialog(
    BuildContext context,
    AppStrings strings,
  ) async {
    final remaining = state.handleCooldownRemaining;
    if (remaining != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.usernameCooldown(remaining))),
      );
      return;
    }

    final controller = TextEditingController(
      text: state.currentHandle.replaceFirst('@', ''),
    );
    String? errorText;
    var checking = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final raw = controller.text;
            final normalized = normalizeHandle(raw);
            final cooldown = state.handleCooldownRemaining;

            Future<void> save() async {
              if (checking) return;
              final current = normalizeHandle(
                state.currentHandle.replaceFirst('@', ''),
              );
              if (normalized == current) {
                Navigator.of(dialogContext).pop();
                return;
              }
              if (cooldown != null) {
                setDialogState(
                  () => errorText = strings.usernameCooldown(cooldown),
                );
                return;
              }
              final taken = await ProfileService.isHandleTaken(normalized);
              final problem = validateUsername(raw, isTaken: (_) => taken);
              if (!dialogContext.mounted) return;
              if (problem != null) {
                setDialogState(() => errorText = problem);
                return;
              }
              setDialogState(() {
                checking = true;
                errorText = null;
              });
              final result = await ProfileService.changeUsername(raw);
              if (!dialogContext.mounted) return;
              setDialogState(() => checking = false);
              if (!result.ok) {
                setDialogState(() => errorText = result.error);
                return;
              }
              final profile = result.profile!;
              state.applyOwnProfile(profile);
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(strings.usernameUpdated(profile.handle)),
                ),
              );
            }

            return AlertDialog(
              title: Text(strings.editUsername),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    maxLength: 20,
                    decoration: InputDecoration(
                      labelText: strings.usernameLabel,
                      prefixText: '@',
                      hintText: strings.usernameRulesHint,
                      errorText: errorText,
                      helperText: strings.usernameRulesHint,
                      counterText: '',
                    ),
                    onChanged: (_) => setDialogState(() => errorText = null),
                  ),
                  if (cooldown != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      strings.usernameCooldown(cooldown),
                      style: TextStyle(
                        color: Theme.of(context).textTheme.bodySmall!.color,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: checking
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: Text(strings.usernameCancel),
                ),
                FilledButton(
                  onPressed: checking ? null : save,
                  child: checking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(strings.usernameSave),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  /// Compact pill selector inside the profile card.
  /// Tap opens the picker bottom sheet.
  Widget _prefChip(
    BuildContext context,
    IconData icon,
    String value,
    String tooltip,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: theme.scaffoldBackgroundColor,
        shape: StadiumBorder(side: BorderSide(color: theme.dividerColor)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: sub),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: sub),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Bottom-sheet picker for one profile preference (Language).
  Future<void> _pickOne(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> options,
    required String current,
    required FutureOr<void> Function(String) onSelected,
  }) async {
    String? busy;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          final theme = Theme.of(sheetContext);
          final ink = theme.textTheme.bodyLarge!.color!;
          final sub = theme.textTheme.bodySmall!.color!;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Row(
                      children: [
                        Icon(icon, size: 20, color: sub),
                        const SizedBox(width: 10),
                        Text(title, style: theme.textTheme.titleMedium),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final option in options)
                          ListTile(
                            title: Text(
                              option,
                              style: languageNameStyle.copyWith(color: ink),
                            ),
                            trailing: option == busy
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : option == current
                                ? Icon(Icons.check_rounded, color: ink)
                                : null,
                            enabled: busy == null,
                            onTap: () async {
                              final change = onSelected(option);
                              if (change is Future) {
                                setSheet(() => busy = option);
                                await change;
                              }
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Reels-style profile grid cell: cover art with the headline and
  /// view count overlaid. Likes/comments live inside the detail page.
  Widget _postGridCell(BuildContext context, AppState state, NewsCard post) {
    final cover = (post.imageUrl ?? '').isNotEmpty
        ? CardPhoto(url: post.imageUrl!, fallback: _coverFallback(post))
        : _coverFallback(post);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NewsDetailPage(state: state, card: post),
          ),
        ),
        onLongPress: () => showPostMenu(context, state, post),
        child: Stack(
          fit: StackFit.expand,
          children: [
            cover,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x99000000)],
                  stops: [0.55, 1],
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TranslatedText(
                    post.headline,
                    language: state.language,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      shadows: [
                        Shadow(color: Color(0x80000000), blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.visibility_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        formatCount(state.viewsFor(post)),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(color: Color(0x80000000), blurRadius: 4),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverFallback(NewsCard post) {
    return Container(
      color: categoryColor(post.category),
      child: Center(
        child: Icon(
          categoryIcon(post.category),
          color: Colors.white.withValues(alpha: 0.85),
          size: 34,
        ),
      ),
    );
  }

  /// Opens a card list, or shows [emptyToast] when there is nothing yet.
  void _openCards(
    BuildContext context,
    String title,
    List<NewsCard> cards,
    String emptyToast,
  ) {
    if (cards.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(emptyToast)));
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            NewsCardListPage(title: title, cards: cards, state: state),
      ),
    );
  }

  /// Opens a followers/following list, or shows [emptyToast] when empty.
  void _openSocial(
    BuildContext context,
    String title,
    List<UserProfileData> profiles,
    String emptyToast,
  ) {
    if (profiles.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(emptyToast)));
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SocialListPage(title: title, profiles: profiles, state: state),
      ),
    );
  }

  Widget _stat(BuildContext context, String label, int value) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatCount(value),
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: sub),
          ),
        ],
      ),
    );
  }

  Widget _iconStat(
    BuildContext context,
    IconData icon,
    String label,
    int value,
  ) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: sub),
          const SizedBox(height: 4),
          Text(
            formatCount(value),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: sub),
          ),
        ],
      ),
    );
  }
}
