// App state for PulseSwipe (InstaNews).
//
// Holds the news cards, the user's interest profile (which the
// recommendation engine updates on every like/save/share/comment/dislike),
// comments, and DM threads. User preferences, likes, saves, dislikes,
// follows, mutes, goal, and DM read times persist locally via
// SharedPreferences. When Supabase is configured, citizen posts, DMs,
// comments, and ranking interactions also sync to Postgres.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'avatars.dart';
import 'demo_data.dart';
import 'demo_data_generated.dart';
import 'language_fonts.dart';
import 'localization.dart';
import 'models.dart';
import 'places.dart';
import 'reader_prefs.dart';
import 'recommendation.dart';
import 'services/analytics_service.dart';
import 'services/news_repository.dart';
import 'services/profile_service.dart';
import 'services/supabase_client.dart';
import 'services/username_rules.dart';

class AppState extends ChangeNotifier {
  AppState({
    List<NewsCard>? initialCards,
    bool? isLiveMode,
    String? initialLanguage,
    String initialLocation = allIndia,
    Set<NewsCategory> initialTopics = const {},
  }) : _isLiveMode = isLiveMode ?? (initialCards != null) {
    _cards = initialCards != null
        ? [...initialCards]
        : [...seedCards, ...seedUploadCards];
    if (!this.isLiveMode) {
      // The number on a card equals the comments its sheet lists. Live
      // cards get the real count from the database.
      _cards = [
        for (final card in _cards)
          card.copyWith(commentCount: commentsFor(card).length),
      ];
    }
    if (initialLanguage != null) _language = initialLanguage;
    profile.location = initialLocation;
    profile.topics = initialTopics;
  }

  final bool _isLiveMode;
  bool get isLiveMode => _isLiveMode || PulseSupabase.client != null;

  static const String _readPrefsPrefix = 'pulseswipe_dm_read_';
  static const String _prefLikedIds = 'pulseswipe_liked_ids';
  static const String _prefSavedIds = 'pulseswipe_saved_ids';
  static const String _prefDislikedIds = 'pulseswipe_disliked_ids';
  static const String _prefCommentedIds = 'pulseswipe_commented_ids';
  static const String _prefReactedKeys = 'pulseswipe_reacted_keys';
  static const String _prefFollowedHandles = 'pulseswipe_followed_handles';
  static const String _prefMutedContacts = 'pulseswipe_muted_contact_ids';
  static const String _prefReadNotifIds = 'pulseswipe_read_notif_ids';
  static const String _prefGoalPrompt = 'pulseswipe_goal_prompt';
  static const String _prefDevice = 'pulseswipe_device';
  static const String _prefOwnComments = 'pulseswipe_own_comments';
  static const String _prefReported = 'pulseswipe_reported';
  static const String _prefGuestAvatar = 'pulseswipe_guest_avatar';

  late List<NewsCard> _cards;
  final Map<String, List<DmMessage>> _threads = {};
  final Map<String, List<CardComment>> _commentsByCard = {};
  final List<AppNotification> _notifications = [];
  final Set<String> _readNotificationIds = {};
  final Set<String> _reactedMessageKeys = {};

  /// The recommendation engine's memory of what this user cares about.
  final InterestProfile profile = InterestProfile();

  final Set<String> _likedIds = {};
  final Set<String> _savedIds = {};
  final Set<String> _dislikedIds = {};
  final Set<String> _commentedIds = {};
  final Set<String> _seenIds = {};
  final Map<String, DateTime> _lastReadAtByContact = {};
  final Set<String> _mutedContactIds = {};
  final Set<String> _followedHandles = {};
  final Map<String, int> _viewCounts = {};
  final List<String> _viewHistory = [];
  int _sharesSent = 0;
  int _newNewsCount = 0;

  // Foreground awareness so active chats/tabs don't emit stale badges/toasts.
  String? _activeContactId;
  bool _isFeedTabActive = false;
  AppNotification? _pendingAlert;

  // Pagination & remote sync status.
  bool _hasMoreRemote = false;
  int _nextRemoteOffset = 0;
  bool _isLoadingMore = false;
  String? _syncError;

  String? _goalPrompt;
  List<GoalInterest> _goalInterests = const [];

  // Signed-in Google identity: the real username lives in
  // public.profiles. Guests keep the legacy '@you' handle so every
  // demo flow (posts, follows, comments) works exactly as before.
  String _currentHandle = guestHandle;
  String _currentName = 'You';
  DateTime? _handleChangedAt;

  String get currentHandle => _currentHandle;
  String get currentName => _currentName;
  bool get hasRealHandle => _currentHandle != guestHandle;
  DateTime? get handleChangedAt => _handleChangedAt;
  bool get hasMoreRemote => _hasMoreRemote;
  int get nextRemoteOffset => _nextRemoteOffset;
  bool get isLoadingMore => _isLoadingMore;
  String? get syncError => _syncError;
  String? get activeContactId => _activeContactId;
  bool get isFeedTabActive => _isFeedTabActive;

  List<AppNotification> get notifications => List.unmodifiable(_notifications);

  int get unreadNotificationCount =>
      _notifications.where((n) => !n.isRead).length;

  /// The Notifications tab: direct messages are in the Messages tab beside
  /// it, so they are neither listed nor counted twice.
  List<AppNotification> get activity => [
    for (final n in _notifications)
      if (n.kind != NotificationKind.dm) n,
  ];

  int get unreadActivityCount => activity.where((n) => !n.isRead).length;

  /// Badge on the Chats button: unread messages and notifications.
  int get chatsBadgeCount => totalUnread + unreadActivityCount;

  /// One-shot live alert (e.g. incoming DM on another tab) for snackbar display.
  AppNotification? consumePendingAlert() {
    final alert = _pendingAlert;
    _pendingAlert = null;
    return alert;
  }

  void setActiveContact(String? contactId) {
    _activeContactId = contactId;
  }

  void setFeedTabActive(bool active) {
    _isFeedTabActive = active;
    if (active) clearNewNewsBadge();
  }

  bool hasReacted(String messageId, String emoji) =>
      _reactedMessageKeys.contains('$messageId|$emoji');

  void setSyncError(String? message) {
    if (_syncError == message) return;
    _syncError = message;
    notifyListeners();
  }

  void configurePagination({required bool hasMore, required int nextOffset}) {
    _hasMoreRemote = hasMore;
    _nextRemoteOffset = nextOffset;
  }

  void setLoadingMore(bool loading) {
    if (_isLoadingMore == loading) return;
    _isLoadingMore = loading;
    notifyListeners();
  }

  /// Appends a newly fetched page of cards (deduped by id).
  void appendCards(
    List<NewsCard> more, {
    required bool hasMore,
    required int nextOffset,
  }) {
    final existingIds = _cards.map((c) => c.id).toSet();
    var added = 0;
    for (final card in more) {
      if (existingIds.add(card.id)) {
        _cards.add(card);
        added++;
      }
    }
    _hasMoreRemote = hasMore;
    _nextRemoteOffset = nextOffset;
    if (added > 0) notifyListeners();
  }

  /// Adds older cards needed outside the feed (profiles, saved, chats)
  /// without touching the feed's pagination.
  void addCards(List<NewsCard> older) {
    final existingIds = _cards.map((c) => c.id).toSet();
    final added = older.where((c) => existingIds.add(c.id)).toList();
    if (added.isEmpty) return;
    _cards.addAll(added);
    notifyListeners();
  }

  /// Cards the reader still refers to that are not loaded yet.
  Set<String> get missingCardIds => {
    ..._likedIds,
    ..._savedIds,
    ..._commentedIds,
    for (final thread in _threads.values)
      for (final message in thread) ?message.newsId,
  }.difference(_cards.map((c) => c.id).toSet());

  /// Number of newly arrived stories (from Supabase realtime / refresh)
  /// since the user last viewed the News tab.
  int get newNewsCount => _newNewsCount;

  /// Records newly arrived stories. When the News tab is already visible,
  /// skips bumping the bottom-nav badge so it never gets stuck stale.
  void noteNewNewsArrived(int count, {NewsCard? latestCard}) {
    if (count <= 0) return;
    var changed = false;
    if (!_isFeedTabActive) {
      _newNewsCount += count;
      changed = true;
    }
    if (latestCard != null) {
      final now = DateTime.now().toUtc();
      final notif = AppNotification(
        id: 'news-${latestCard.id}',
        kind: NotificationKind.news,
        title: count == 1 ? 'New story arrived' : '$count new stories arrived',
        body: latestCard.headline,
        targetId: latestCard.id,
        actorHandle: latestCard.authorHandle,
        createdAt: latestCard.createdAt ?? now,
        isRead: _isFeedTabActive,
      );
      _upsertLocalNotification(notif, emitToast: false);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void clearNewNewsBadge() {
    if (_newNewsCount == 0) return;
    _newNewsCount = 0;
    notifyListeners();
  }

  /// Triggers a rebuild so live relative timestamps ("5m ago") advance
  /// without requiring a manual page reload.
  void tickClock() => notifyListeners();

  /// Loads per-contact last-read timestamps and local user preferences
  /// from device storage so state survives app restarts.
  Future<void> loadLocalState() async {
    await loadReadState();
    try {
      final prefs = await SharedPreferences.getInstance();
      var changed = false;

      final liked = prefs.getStringList(_prefLikedIds);
      if (liked != null) {
        _likedIds.addAll(liked);
        changed = true;
      }
      final saved = prefs.getStringList(_prefSavedIds);
      if (saved != null) {
        _savedIds.addAll(saved);
        changed = true;
      }
      final disliked = prefs.getStringList(_prefDislikedIds);
      if (disliked != null) {
        _dislikedIds.addAll(disliked);
        changed = true;
      }
      final commented = prefs.getStringList(_prefCommentedIds);
      if (commented != null) {
        _commentedIds.addAll(commented);
        changed = true;
      }
      final reacted = prefs.getStringList(_prefReactedKeys);
      if (reacted != null) {
        _reactedMessageKeys.addAll(reacted);
        changed = true;
      }
      final followed = prefs.getStringList(_prefFollowedHandles);
      if (followed != null) {
        _followedHandles.addAll(followed);
        changed = true;
      }
      final muted = prefs.getStringList(_prefMutedContacts);
      if (muted != null) {
        _mutedContactIds.addAll(muted);
        changed = true;
      }
      final readNotifs = prefs.getStringList(_prefReadNotifIds);
      if (readNotifs != null) {
        _readNotificationIds.addAll(readNotifs);
        for (var i = 0; i < _notifications.length; i++) {
          if (_readNotificationIds.contains(_notifications[i].id) &&
              !_notifications[i].isRead) {
            _notifications[i] = _notifications[i].copyWith(isRead: true);
          }
        }
        changed = true;
      }
      final lang = prefs.getString(ReaderPrefs.languageKey);
      if (lang != null && lang.isNotEmpty) {
        _language = lang;
        changed = true;
      }
      final loc = prefs.getString(ReaderPrefs.locationKey);
      if (loc != null && loc.isNotEmpty) {
        profile.location = loc;
        changed = true;
      }
      final topics = prefs.getStringList(ReaderPrefs.topicsKey);
      if (topics != null) {
        profile.topics = ReaderPrefs.parseTopics(topics);
        changed = true;
      }
      Avatars.instance.put(guestHandle, prefs.getString(_prefGuestAvatar));
      _device = prefs.getString(_prefDevice);
      _ownCommentIds.addAll(prefs.getStringList(_prefOwnComments) ?? const []);
      _reportedIds.addAll(prefs.getStringList(_prefReported) ?? const []);
      final goal = prefs.getString(_prefGoalPrompt);
      if (goal != null && goal.trim().isNotEmpty) {
        _goalPrompt = goal.trim();
        _goalInterests = parseGoalInterests(_goalPrompt!);
        changed = true;
      }

      if (changed) notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistSet(String key, Set<String> values) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, values.toList());
    } catch (_) {}
  }

  Future<void> _persistString(String key, String? value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value == null || value.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, value);
      }
    } catch (_) {}
  }

  /// Loads per-contact last-read timestamps from device storage so read
  /// status survives app restarts. Safe no-op when storage is unavailable.
  Future<void> loadReadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var changed = false;
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(_readPrefsPrefix)) continue;
        final contactId = key.substring(_readPrefsPrefix.length);
        final raw = prefs.getString(key);
        final parsed = raw != null ? DateTime.tryParse(raw)?.toUtc() : null;
        if (parsed != null) {
          _lastReadAtByContact[contactId] = parsed;
          changed = true;
        }
      }
      if (changed) notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistReadTime(String contactId, DateTime readAt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_readPrefsPrefix$contactId',
        readAt.toUtc().toIso8601String(),
      );
    } catch (_) {}
  }

  /// 24h cooldown remaining after the last username change.
  Duration? get handleCooldownRemaining {
    final changed = _handleChangedAt;
    if (changed == null) return null;
    final remaining = changed
        .add(const Duration(hours: 24))
        .difference(DateTime.now().toUtc());
    return remaining.isNegative ? null : remaining;
  }

  bool get canChangeUsername => handleCooldownRemaining == null;

  /// Debug/test hook: simulate a loaded profile without Supabase.
  void setCurrentProfileForTest({
    required String handle,
    String name = 'You',
    DateTime? changedAt,
  }) {
    _currentHandle = handle;
    _currentName = name;
    _handleChangedAt = changedAt;
    notifyListeners();
  }

  /// Applies a loaded/created own-profile (from ProfileService).
  /// Also retags already-loaded own cards to the real handle.
  void applyOwnProfile(OwnProfile profile) {
    final previous = _currentHandle;
    Avatars.instance.put(profile.handle, profile.avatar);
    _currentHandle = profile.handle;
    _currentName = profile.name;
    _handleChangedAt = profile.handleChangedAt;
    if (previous != profile.handle) {
      _cards = [
        for (final card in _cards)
          if (card.authorHandle == previous)
            card.copyWith(
              authorHandle: profile.handle,
              authorName: profile.name,
            )
          else
            card,
      ];
    }
    notifyListeners();
  }

  /// Changes the reader's own picture; a guest's stays on this device.
  Future<void> setAvatar(String avatar) async {
    if (ProfileService.current != null) {
      await ProfileService.saveAvatar(avatar);
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefGuestAvatar, avatar);
    }
    Avatars.instance.put(_currentHandle, avatar);
    notifyListeners();
  }

  /// Clears the signed-in identity back to the guest handle.
  void clearOwnProfile() {
    _currentHandle = guestHandle;
    _currentName = 'You';
    _handleChangedAt = null;
    notifyListeners();
  }

  /// Retags every own card/comment with a new username (after a
  /// successful server-side change) so the whole app stays consistent.
  void retagOwnCards(String newHandle, String name) {
    final previous = _currentHandle;
    _cards = [
      for (final card in _cards)
        if (card.authorHandle == previous)
          card.copyWith(authorHandle: newHandle, authorName: name)
        else
          card,
    ];
    _currentHandle = newHandle;
    _currentName = name;
    notifyListeners();
  }

  String? get goalPrompt => _goalPrompt;
  List<GoalInterest> get goalInterests => List.unmodifiable(_goalInterests);
  bool get hasGoal => _goalInterests.isNotEmpty;

  /// Sets the goal from a free-text prompt ("I want to become a
  /// Cricketer") and derives the interest list that filters the feed.
  void setGoal(String prompt) {
    _goalPrompt = prompt.trim();
    _goalInterests = parseGoalInterests(prompt);
    unawaited(_persistString(_prefGoalPrompt, _goalPrompt));
    notifyListeners();
  }

  // Profile preferences shown on the profile header (persisted locally).
  String _language = 'English';

  String get language => _language;
  String get location => profile.location;
  Set<NewsCategory> get topics => profile.topics;

  /// Changes when the reader's place or topics do: the feed ranks anew.
  int get rankingVersion => _rankingVersion;
  int _rankingVersion = 0;

  /// The stories on screen now and next, set by the feed.
  Iterable<NewsCard> Function()? upcomingCards;

  /// Loads the fonts and the translations about to be seen, then switches,
  /// so the whole screen changes at once. A slow network cannot hold it up
  /// for more than a few seconds.
  Future<void> switchLanguage(String value) async {
    if (value == _language) return;
    _loadTranslations(value);
    await Future.wait([
      loadLanguageFonts(languageCodeForDisplay(value)),
      TranslationService.prepare(value, [
        for (final card in (upcomingCards?.call() ?? const <NewsCard>[]).take(
          2,
        ))
          ...card.displayTexts,
      ]),
    ]).timeout(const Duration(seconds: 4), onTimeout: () => const []);
    setLanguage(value);
  }

  /// Gets the server's translations of the newest stories that are not known
  /// yet, before anything is asked of the free services.
  void _loadTranslations(String language) {
    final client = PulseSupabase.client;
    if (client == null) return;
    final code = languageCodeForDisplay(language);
    final missing = [
      for (final card in _cards)
        if (card.displayTexts.any(
          (text) =>
              TranslationService.needed(code, text) &&
              TranslationService.cached(code, text) == null,
        ))
          card,
    ].take(300).toList();
    if (missing.isEmpty) return;
    final loading = SupabaseNewsRepository(client)
        .loadTranslations(missing, code);
    TranslationService.waitFor(loading);
    unawaited(
      loading
          .then((_) => notifyListeners())
          .catchError((Object e) => debugPrint('Translations: $e')),
    );
  }

  /// For a reader who chose the language after the stories had loaded.
  void loadMissingTranslations() => _loadTranslations(_language);

  void setLanguage(String value) {
    _language = value;
    unawaited(_persistString(ReaderPrefs.languageKey, value));
    notifyListeners();
  }

  void setLocation(String value) {
    if (value == profile.location) return;
    profile.location = value;
    _rankingVersion++;
    unawaited(_persistString(ReaderPrefs.locationKey, value));
    notifyListeners();
  }

  void setTopics(Set<NewsCategory> value) {
    if (setEquals(value, profile.topics)) return;
    profile.topics = value;
    _rankingVersion++;
    unawaited(
      _persistSet(ReaderPrefs.topicsKey, {for (final t in value) t.name}),
    );
    notifyListeners();
  }

  /// Clears only the goal (learned profile/likes/saves are kept) — the
  /// escape hatch from an empty goal-filtered feed.
  void clearGoal() {
    _goalPrompt = null;
    _goalInterests = const [];
    unawaited(_persistString(_prefGoalPrompt, null));
    notifyListeners();
  }

  /// Clears the goal AND the learned interest profile (full algorithm
  /// reset). Likes/saves/bookmarks themselves are kept.
  void resetAlgorithm() {
    _goalPrompt = null;
    _goalInterests = const [];
    profile.categoryAffinity.updateAll((_, _) => 0);
    profile.tagAffinity.clear();
    profile.suppressedUntil.clear();
    unawaited(_persistString(_prefGoalPrompt, null));
    notifyListeners();
  }

  List<NewsCard> get cards => List.unmodifiable(_cards);

  Set<String> get seenIds => Set.unmodifiable(_seenIds);

  bool isLiked(String id) => _likedIds.contains(id);
  bool isSaved(String id) => _savedIds.contains(id);
  bool isDisliked(String id) => _dislikedIds.contains(id);
  bool hasSeen(String id) => _seenIds.contains(id);

  int get likedCount => _likedIds.length;
  int get savedCount => _savedIds.length;
  int get commentedCount => _commentedIds.length;
  int get seenCount => _seenIds.length;
  int get viewedCount => _viewCounts.values.fold(0, (sum, v) => sum + v);
  int get sharesSent => _sharesSent;

  NewsCard? cardById(String id) {
    for (final card in _cards) {
      if (card.id == id) return card;
    }
    return null;
  }

  /// Real readers known to this device: chat partners and search results.
  final Map<String, DemoContact> _people = {};
  Timer? _peopleSearch;

  /// Without a database there are only the sample people.
  static final List<DemoContact> _samplePeople = [
    ...seedContacts,
    for (final user in seedDummyUsers) user.toContact(),
  ];

  DemoContact? contactById(String id) {
    if (PulseSupabase.client != null) return _people[id];
    for (final person in _samplePeople) {
      if (person.id == id) return person;
    }
    return null;
  }

  void addPeople(Iterable<DemoContact> people) {
    for (final person in people) {
      _people[person.id] = person;
    }
    notifyListeners();
  }

  /// Chat partners missing from [contactById].
  Set<String> get unknownPartners =>
      _threads.keys.where((id) => contactById(id) == null).toSet();

  /// People for a list or the share sheet: chat partners, latest first; with
  /// a [query] everyone known who matches it (see [searchPeople]).
  List<DemoContact> peopleFor(String query) {
    final q = query.trim().toLowerCase().replaceFirst('@', '');
    final live = PulseSupabase.client != null;
    final all = live ? _people.values : _samplePeople;
    if (q.isNotEmpty) {
      return [
        for (final person in all)
          if (person.name.toLowerCase().contains(q) ||
              person.handle.toLowerCase().contains(q))
            person,
      ];
    }
    if (!live) return all.toList();
    DateTime latest(DemoContact person) =>
        _threads[person.id]!.last.createdAt ?? DateTime(0);
    return all.where((p) => _threads[p.id]?.isNotEmpty ?? false).toList()
      ..sort((a, b) => latest(b).compareTo(latest(a)));
  }

  List<DemoContact> _newest = const [];

  void setNewestPeople(List<DemoContact> people) {
    _newest = people;
    addPeople(people);
  }

  /// New readers to start a chat with; nobody already in the chat list.
  List<DemoContact> get suggestedPeople => [
    for (final person in _newest)
      if (_threads[person.id]?.isEmpty ?? true) person,
  ];

  /// Newsroom reporters to follow, other ones every day. They publish news
  /// but nobody would answer a message, so they are not offered for chats.
  List<DummyUser> get suggestedReporters {
    final day = DateTime.now().difference(DateTime(2026)).inDays;
    return [
      for (var i = 0; i < 8; i++)
        seedDummyUsers[(day * 8 + i) % seedDummyUsers.length],
    ];
  }

  /// Looks [query] up among all signed-up readers once typing pauses.
  void searchPeople(String query) {
    _peopleSearch?.cancel();
    final client = PulseSupabase.client;
    if (client == null) return;
    _peopleSearch = Timer(const Duration(milliseconds: 350), () async {
      try {
        final found = await SupabaseNewsRepository(client).searchPeople(query);
        final me = client.auth.currentUser?.id;
        addPeople(found.where((p) => p.id != me));
      } catch (e) {
        debugPrint('People search failed: $e');
      }
    });
  }

  /// Forgets everything private when the reader signs out.
  void clearChats() {
    _threads.clear();
    _people.clear();
    _newest = const [];
    _notifications.removeWhere((n) => n.kind == NotificationKind.dm);
    notifyListeners();
  }

  static final math.Random _random = math.Random.secure();

  /// A random (version 4) UUID.
  static String _newMessageId() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = bytes[6] & 0x0f | 0x40;
    bytes[8] = bytes[8] & 0x3f | 0x80;
    final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
    return [
      for (final (from, to) in const [
        (0, 4),
        (4, 6),
        (6, 8),
        (8, 10),
        (10, 16),
      ])
        hex.sublist(from, to).join(),
    ].join('-');
  }

  void _replaceCard(NewsCard updated) {
    final index = _cards.indexWhere((c) => c.id == updated.id);
    if (index >= 0) _cards[index] = updated;
  }

  void _logInteraction(String cardId, String action, double weight) {
    final client = PulseSupabase.client;
    if (client == null) return;
    unawaited(
      SupabaseNewsRepository(client)
          .recordInteraction(cardId: cardId, action: action, weight: weight)
          .catchError((Object e) {
            debugPrint('Interaction sync failed ($action): $e');
          }),
    );
  }

  void _syncMetric(String cardId, String metric) {
    final client = PulseSupabase.client;
    if (client == null) return;
    unawaited(
      SupabaseNewsRepository(client)
          .incrementCardMetric(cardId, metric)
          .catchError((Object e) {
            debugPrint('Metric sync skipped ($metric): $e');
          }),
    );
  }

  // -- Feed actions (weights from recommendation.dart) ----------------------

  void toggleLike(NewsCard card) {
    if (_likedIds.contains(card.id)) {
      _likedIds.remove(card.id);
      profile.apply(card, -FeedWeights.like);
      _replaceCard(
        card.copyWith(likeCount: (card.likeCount - 1).clamp(0, 1 << 30)),
      );
      _syncMetric(card.id, 'unlike');
    } else {
      _likedIds.add(card.id);
      profile.apply(card, FeedWeights.like);
      _replaceCard(card.copyWith(likeCount: card.likeCount + 1));
      _logInteraction(card.id, 'like', FeedWeights.like);
      _syncMetric(card.id, 'like');
    }
    unawaited(_persistSet(_prefLikedIds, _likedIds));
    notifyListeners();
  }

  void toggleSave(NewsCard card) {
    if (_savedIds.contains(card.id)) {
      _savedIds.remove(card.id);
      profile.apply(card, -FeedWeights.save);
    } else {
      _savedIds.add(card.id);
      profile.apply(card, FeedWeights.save);
      _logInteraction(card.id, 'save', FeedWeights.save);
    }
    unawaited(_persistSet(_prefSavedIds, _savedIds));
    notifyListeners();
  }

  void toggleDislike(NewsCard card) {
    if (_dislikedIds.contains(card.id)) {
      _dislikedIds.remove(card.id);
      // Undo the tag penalty and lift the 24h category suppression.
      profile.apply(card, -FeedWeights.dislikeTagDelta);
      profile.clearSuppression(card.category);
    } else {
      _dislikedIds.add(card.id);
      profile.applyDislike(card);
      _logInteraction(card.id, 'dislike', FeedWeights.dislikeTagDelta);
    }
    unawaited(_persistSet(_prefDislikedIds, _dislikedIds));
    notifyListeners();
  }

  void markSeen(String id) {
    if (_seenIds.add(id)) notifyListeners();
  }

  /// Counts one feed view of [id] in this session (Me page stats).
  void recordView(String id) {
    final isFirstThisSession = !_viewCounts.containsKey(id);
    _viewCounts[id] = (_viewCounts[id] ?? 0) + 1;
    _viewHistory.remove(id);
    _viewHistory.insert(0, id);
    if (isFirstThisSession) {
      _syncMetric(id, 'view');
      if (cardById(id) case final card?) Analytics.story(card);
    }
    notifyListeners();
  }

  /// Cards in most-recently-viewed order (Me page history).
  List<NewsCard> get viewedCards => [
    for (final id in _viewHistory)
      if (cardById(id) != null) cardById(id)!,
  ];

  /// Base views (seed/DB) + this session's views.
  int viewsFor(NewsCard card) => card.viewCount + (_viewCounts[card.id] ?? 0);

  // -- Comments --------------------------------------------------------------

  List<CardComment> commentsFor(NewsCard card) {
    return _commentsByCard.putIfAbsent(card.id, () {
      // Never inject fake seed comments onto real live Supabase cards.
      if (isLiveMode) return <CardComment>[];
      final pool = categoryCommentPool[card.category] ?? const <CardComment>[];
      return [...pool];
    });
  }

  /// The comments of a story as the server has them now. Own ones that are
  /// still being sent stay at the end.
  void mergeRemoteComments(String cardId, List<CardComment> remote) {
    final card = cardById(cardId);
    final list = card != null
        ? commentsFor(card)
        : _commentsByCard.putIfAbsent(cardId, () => []);
    final sending = list.where(_isSending).toList();
    list
      ..clear()
      ..addAll(remote)
      ..addAll(sending);
    if (card != null && card.commentCount != list.length) {
      _replaceCard(card.copyWith(commentCount: list.length));
    }
    notifyListeners();
  }

  static bool _isSending(CardComment comment) =>
      comment.id.startsWith('user-comment-');

  // -- Own content and reports -------------------------------------------------

  /// Random key that proves a guest's comments are theirs.
  String? _device;
  final Set<String> _ownCommentIds = {};
  final Set<String> _reportedIds = {};

  Future<String> _deviceKey() async {
    final known = _device;
    if (known != null) return known;
    final random = math.Random.secure();
    final hex = [
      for (var i = 0; i < 16; i++)
        switch (i) {
          6 => 0x40 | random.nextInt(16),
          8 => 0x80 | random.nextInt(64),
          _ => random.nextInt(256),
        }.toRadixString(16).padLeft(2, '0'),
    ].join();
    final key =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
    _device = key;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefDevice, key);
    return key;
  }

  static String? get _userId => PulseSupabase.client?.auth.currentUser?.id;

  bool isOwnComment(CardComment comment) => comment.authorId != null
      ? comment.authorId == _userId
      : _ownCommentIds.contains(comment.id) || _isSending(comment);

  bool isOwnPost(NewsCard card) =>
      card.sourceTag == 'User Submitted' &&
      (PulseSupabase.client == null
          ? card.authorHandle == _currentHandle
          : card.authorId != null && card.authorId == _userId);

  /// Things this reader reported are not shown to them again.
  bool isReported(String id) => _reportedIds.contains(id);

  Future<void> report({
    required String type,
    required String id,
    required String reason,
    required String details,
  }) async {
    final client = PulseSupabase.client;
    if (client != null) {
      await SupabaseNewsRepository(client).report(
        type: type,
        id: id,
        reason: reason,
        details: details,
        device: await _deviceKey(),
      );
    }
    _reportedIds.add(id);
    unawaited(_persistSet(_prefReported, _reportedIds));
    notifyListeners();
  }

  Future<void> editComment(
    NewsCard card,
    CardComment comment,
    String text,
  ) async {
    final client = PulseSupabase.client;
    final changed = client == null
        ? CardComment(
            id: comment.id,
            authorHandle: comment.authorHandle,
            text: text,
            timeLabel: comment.timeLabel,
            createdAt: comment.createdAt,
            editedAt: DateTime.now().toUtc(),
          )
        : await SupabaseNewsRepository(
            client,
          ).editComment(id: comment.id, text: text, device: await _deviceKey());
    applyChangedComment(card.id, changed);
  }

  Future<void> deleteComment(NewsCard card, CardComment comment) async {
    final client = PulseSupabase.client;
    if (client != null) {
      await SupabaseNewsRepository(client)
          .deleteComment(id: comment.id, device: await _deviceKey());
    }
    removeComment(comment.id);
  }

  /// A comment changed, here or by its writer elsewhere.
  void applyChangedComment(String cardId, CardComment changed) {
    final list = _commentsByCard[cardId];
    final index = list?.indexWhere((c) => c.id == changed.id) ?? -1;
    if (index < 0) return;
    list![index] = changed;
    notifyListeners();
  }

  /// A comment is gone, deleted here or elsewhere.
  void removeComment(String id) {
    for (final MapEntry(key: cardId, value: list) in _commentsByCard.entries) {
      final index = list.indexWhere((c) => c.id == id);
      if (index < 0) continue;
      list.removeAt(index);
      final card = cardById(cardId);
      if (card != null) {
        _replaceCard(
          card.copyWith(commentCount: math.max(0, card.commentCount - 1)),
        );
      }
      notifyListeners();
      return;
    }
  }

  Future<void> deletePost(NewsCard card) async {
    final client = PulseSupabase.client;
    if (client != null) {
      await SupabaseNewsRepository(client).deleteMyPost(card);
    }
    removeCardById(card.id);
  }

  /// Handles a live realtime `card_comments` INSERT from Supabase.
  void ingestRemoteComment(String cardId, CardComment comment) {
    final card = cardById(cardId);
    final list = card != null
        ? commentsFor(card)
        : _commentsByCard.putIfAbsent(cardId, () => []);
    if (list.any((c) => c.id == comment.id)) return;
    list.add(comment);
    if (card != null) {
      _replaceCard(card.copyWith(commentCount: card.commentCount + 1));
    }
    // Notify the user when someone else comments on their post or a watched card.
    final isMine = isOwnComment(comment);
    final isRelevant =
        card != null &&
        (card.authorHandle == _currentHandle || _commentedIds.contains(cardId));
    if (!isMine && isRelevant) {
      final notif = AppNotification(
        id: 'comment-${comment.id}',
        kind: NotificationKind.comment,
        title: 'New comment on your story',
        body: '${comment.authorHandle}: ${comment.text}',
        targetId: cardId,
        actorHandle: comment.authorHandle,
        createdAt: comment.createdAt ?? DateTime.now().toUtc(),
      );
      _upsertLocalNotification(notif, emitToast: true);
    }
    notifyListeners();
  }

  void addComment(NewsCard card, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final now = DateTime.now().toUtc();
    final local = CardComment(
      id: 'user-comment-${now.microsecondsSinceEpoch}',
      authorHandle: _currentHandle,
      text: trimmed,
      timeLabel: 'now',
      createdAt: now,
    );
    final list = commentsFor(card)..add(local);
    _replaceCard(card.copyWith(commentCount: card.commentCount + 1));
    // Commenting is a moderate positive signal (+0.5), once per card.
    if (_commentedIds.add(card.id)) {
      profile.apply(card, FeedWeights.comment);
      unawaited(_persistSet(_prefCommentedIds, _commentedIds));
    }
    _logInteraction(card.id, 'comment', FeedWeights.comment);
    final client = PulseSupabase.client;
    if (client != null) {
      unawaited(_sendComment(client, card, list, local));
    }
    notifyListeners();
  }

  Future<void> _sendComment(
    SupabaseClient client,
    NewsCard card,
    List<CardComment> list,
    CardComment local,
  ) async {
    try {
      final saved = await SupabaseNewsRepository(client).addComment(
        cardId: card.id,
        text: local.text,
        device: await _deviceKey(),
      );
      if (saved.authorId == null) {
        _ownCommentIds.add(saved.id);
        unawaited(_persistSet(_prefOwnComments, _ownCommentIds));
      }
      final at = list.indexWhere((c) => c.id == local.id);
      // The live channel may have brought it already.
      final twin = list.indexWhere((c) => c.id == saved.id);
      if (twin >= 0) {
        if (at >= 0) {
          list.removeAt(at);
          final now = cardById(card.id);
          if (now != null) {
            _replaceCard(now.copyWith(commentCount: now.commentCount - 1));
          }
        }
      } else if (at >= 0) {
        list[at] = saved;
      }
    } catch (e) {
      debugPrint('Comment sync failed: $e');
      removeComment(local.id);
      setSyncError('Your comment could not be sent. Please try again.');
    }
    notifyListeners();
  }

  // -- Sharing + DMs -----------------------------------------------------------

  /// Sends [card] as a rich news card into the DM thread with [contact].
  void shareCardTo(NewsCard card, DemoContact contact, String? note) {
    profile.apply(card, FeedWeights.share);
    _sharesSent++;
    _replaceCard(card.copyWith(shareCount: card.shareCount + 1));
    final now = DateTime.now().toUtc();
    final message = DmMessage(
      id: _newMessageId(),
      fromMe: true,
      newsId: card.id,
      text: (note == null || note.trim().isEmpty) ? null : note.trim(),
      createdAt: now,
    );
    threadFor(contact.id).add(message);
    _logInteraction(card.id, 'share', FeedWeights.share);
    _syncMetric(card.id, 'share');
    Analytics.share(card, 'chat');
    _persistDmToRemote(contact.id, message);
    notifyListeners();
  }

  List<DmMessage> threadFor(String contactId) {
    return _threads.putIfAbsent(contactId, () => []);
  }

  void sendDmText(String contactId, String text, {String? replyToNewsId}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty && replyToNewsId == null) return;
    final now = DateTime.now().toUtc();
    final message = DmMessage(
      id: _newMessageId(),
      fromMe: true,
      text: trimmed.isEmpty ? null : trimmed,
      newsId: replyToNewsId,
      createdAt: now,
    );
    threadFor(contactId).add(message);
    _persistDmToRemote(contactId, message);
    notifyListeners();
  }

  /// Toggles an emoji reaction on a DM message and syncs atomically to Supabase.
  void toggleDmReaction(String contactId, DmMessage message, String emoji) {
    final key = '${message.id}|$emoji';
    final on = !_reactedMessageKeys.contains(key);
    if (on) {
      _reactedMessageKeys.add(key);
      message.reactions[emoji] = (message.reactions[emoji] ?? 0) + 1;
    } else {
      _reactedMessageKeys.remove(key);
      final count = (message.reactions[emoji] ?? 1) - 1;
      if (count <= 0) {
        message.reactions.remove(emoji);
      } else {
        message.reactions[emoji] = count;
      }
    }
    unawaited(_persistSet(_prefReactedKeys, _reactedMessageKeys));
    final client = PulseSupabase.client;
    if (client != null) {
      unawaited(
        SupabaseNewsRepository(client)
            .react(message.id, emoji, on: on)
            .then((counts) {
              message.reactions
                ..clear()
                ..addAll(counts);
              notifyListeners();
            })
            .catchError((Object e) {
              debugPrint('DM reaction sync failed: $e');
            }),
      );
    }
    notifyListeners();
  }

  /// Applies a remote realtime reaction UPDATE from `public.chat_messages`.
  void updateRemoteDmReactions(
    String contactId,
    String messageId,
    Map<String, int> reactions,
  ) {
    final list = _threads[contactId];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    list[idx].reactions
      ..clear()
      ..addAll(reactions);
    notifyListeners();
  }

  void _persistDmToRemote(String contactId, DmMessage message) {
    final client = PulseSupabase.client;
    if (client == null) return;
    unawaited(
      SupabaseNewsRepository(client)
          .sendChatMessage(contactId, message)
          .catchError((Object e) {
            debugPrint('DM sync failed: $e');
            _threads[contactId]?.removeWhere((m) => m.id == message.id);
            setSyncError('Message not sent. Please try again.');
            notifyListeners();
          }),
    );
  }

  void _sortThread(List<DmMessage> list) {
    list.sort((a, b) {
      final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
      final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
      return at.compareTo(bt);
    });
  }

  /// Replaces/merges DM history loaded from Supabase (`public.chat_messages`).
  /// Messages are deduped by [DmMessage.id].
  void loadRemoteDms(Map<String, List<DmMessage>> remote) {
    var changed = false;
    for (final entry in remote.entries) {
      final list = threadFor(entry.key);
      final existingIds = list.map((m) => m.id).toSet();
      for (final msg in entry.value) {
        if (existingIds.add(msg.id)) {
          list.add(msg);
          changed = true;
        }
      }
      _sortThread(list);
    }
    if (changed) notifyListeners();
  }

  /// Appends a single realtime DM message arriving from Supabase.
  /// Auto-marks read if the user is currently viewing that thread; otherwise
  /// records a live notification and emits an in-app toast when unmuted.
  void ingestRemoteDm(String contactId, DmMessage message) {
    final list = threadFor(contactId);
    if (list.any((m) => m.id == message.id)) return;
    list.add(message);
    _sortThread(list);

    if (!message.fromMe) {
      if (_activeContactId == contactId) {
        final readAt = (message.createdAt ?? DateTime.now()).toUtc();
        _lastReadAtByContact[contactId] = readAt;
        unawaited(_persistReadTime(contactId, readAt));
      } else if (!isMuted(contactId)) {
        final contact = contactById(contactId);
        final sender = contact?.name ?? contactId;
        final preview = (message.text != null && message.text!.isNotEmpty)
            ? message.text!
            : (message.newsId != null ? 'Shared a news card' : 'New message');
        _upsertLocalNotification(
          AppNotification(
            id: 'dm-${message.id}',
            kind: NotificationKind.dm,
            title: sender,
            body: preview,
            targetId: contactId,
            actorHandle: contact?.handle,
            createdAt: message.createdAt ?? DateTime.now().toUtc(),
          ),
          emitToast: true,
        );
      }
    }
    notifyListeners();
  }

  void markContactRead(String contactId) {
    final now = DateTime.now().toUtc();
    _lastReadAtByContact[contactId] = now;
    unawaited(_persistReadTime(contactId, now));
    // Also mark any DM notifications for this contact as read.
    var notifChanged = false;
    for (var i = 0; i < _notifications.length; i++) {
      final n = _notifications[i];
      if (!n.isRead &&
          n.kind == NotificationKind.dm &&
          n.targetId == contactId) {
        _notifications[i] = n.copyWith(isRead: true);
        _readNotificationIds.add(n.id);
        notifChanged = true;
      }
    }
    if (notifChanged) {
      unawaited(_persistSet(_prefReadNotifIds, _readNotificationIds));
    }
    notifyListeners();
  }

  // -- Notification center -----------------------------------------------------

  void _sortNotifications() {
    _notifications.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (_notifications.length > 100) {
      _notifications.removeRange(100, _notifications.length);
    }
  }

  void _upsertLocalNotification(
    AppNotification notif, {
    required bool emitToast,
  }) {
    if (_notifications.any((n) => n.id == notif.id)) return;
    final resolved = _readNotificationIds.contains(notif.id)
        ? notif.copyWith(isRead: true)
        : notif;
    _notifications.insert(0, resolved);
    _sortNotifications();
    if (emitToast && !resolved.isRead) {
      _pendingAlert = resolved;
    }
  }

  /// Merges notification history fetched from Supabase `public.notifications`.
  void loadRemoteNotifications(List<AppNotification> remote) {
    var changed = false;
    final existingIds = _notifications.map((n) => n.id).toSet();
    for (final item in remote) {
      if (existingIds.add(item.id)) {
        final mergedRead =
            item.isRead || _readNotificationIds.contains(item.id);
        _notifications.add(item.copyWith(isRead: mergedRead));
        changed = true;
      }
    }
    if (changed) {
      _sortNotifications();
      notifyListeners();
    }
  }

  /// Handles a live realtime notification INSERT from Supabase.
  void ingestRemoteNotification(AppNotification item) {
    final before = _notifications.length;
    _upsertLocalNotification(item, emitToast: true);
    if (_notifications.length != before) notifyListeners();
  }

  void markNotificationRead(String id) {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx < 0 || _notifications[idx].isRead) return;
    _notifications[idx] = _notifications[idx].copyWith(isRead: true);
    _readNotificationIds.add(id);
    unawaited(_persistSet(_prefReadNotifIds, _readNotificationIds));
    notifyListeners();
  }

  void markAllNotificationsRead() {
    var changed = false;
    for (var i = 0; i < _notifications.length; i++) {
      final item = _notifications[i];
      if (!item.isRead) {
        _notifications[i] = item.copyWith(isRead: true);
        _readNotificationIds.add(item.id);
        changed = true;
      }
    }
    if (!changed) return;
    unawaited(_persistSet(_prefReadNotifIds, _readNotificationIds));
    notifyListeners();
  }

  // -- Chat notifications + following ----------------------------------------

  bool isMuted(String contactId) => _mutedContactIds.contains(contactId);

  void toggleMute(String contactId) {
    if (!_mutedContactIds.add(contactId)) {
      _mutedContactIds.remove(contactId);
    }
    unawaited(_persistSet(_prefMutedContacts, _mutedContactIds));
    notifyListeners();
  }

  Set<String> get followedHandles => Set.unmodifiable(_followedHandles);

  bool isFollowingHandle(String handle) => _followedHandles.contains(handle);

  void toggleFollowHandle(String handle) {
    if (!_followedHandles.add(handle)) {
      _followedHandles.remove(handle);
    }
    unawaited(_persistSet(_prefFollowedHandles, _followedHandles));
    notifyListeners();
  }

  /// Real unread count for [contact]: counts incoming messages
  /// (`fromMe == false`) with a real timestamp newer than the user's
  /// last-read time for that conversation.
  int unreadFor(DemoContact contact) {
    final thread = _threads[contact.id];
    final lastRead = _lastReadAtByContact[contact.id];
    if (thread == null || thread.isEmpty) return 0;
    var count = 0;
    for (final msg in thread) {
      if (msg.fromMe) continue;
      final created = msg.createdAt?.toUtc();
      if (created == null) continue;
      if (lastRead == null || created.isAfter(lastRead)) {
        count++;
      }
    }
    return count;
  }

  /// Total unread count across ALL threads (including the 100 user threads).
  /// Excludes muted conversations so muting genuinely silences notifications.
  int get totalUnread {
    var total = 0;
    for (final entry in _threads.entries) {
      if (isMuted(entry.key)) continue;
      final lastRead = _lastReadAtByContact[entry.key];
      for (final msg in entry.value) {
        if (msg.fromMe) continue;
        final created = msg.createdAt?.toUtc();
        if (created == null) continue;
        if (lastRead == null || created.isAfter(lastRead)) {
          total++;
        }
      }
    }
    return total;
  }

  String lastPreviewFor(DemoContact contact) {
    final thread = _threads[contact.id];
    if (thread == null || thread.isEmpty) return '';
    final last = thread.last;
    if (last.text != null && last.text!.isNotEmpty) return last.text!;
    if (last.newsId != null) return 'Shared a news card';
    return '';
  }

  /// Live relative timestamp of the newest real message in [contact]'s thread.
  String? lastTimeFor(DemoContact contact) {
    final thread = _threads[contact.id];
    if (thread == null || thread.isEmpty) return null;
    final created = thread.last.createdAt;
    if (created == null) return null;
    return formatRelativeTime(created);
  }

  // -- User-generated news -----------------------------------------------------

  void addUserCard(NewsCard card) {
    _cards.insert(0, card);
    notifyListeners();
  }

  /// Applies one changed `news_cards` row without touching any other card.
  void applyRemoteCard(Map<String, dynamic> row) {
    final id = row['id'] as String?;
    if (id == null || cardById(id) == null) return;
    if (row['archived_at'] != null) {
      removeCardById(id);
      return;
    }
    _replaceCard(SupabaseNewsRepository.cardFromRow(row));
    notifyListeners();
  }

  void removeCardById(String id) {
    final before = _cards.length;
    _cards.removeWhere((c) => c.id == id);
    if (_cards.length != before) {
      if (_nextRemoteOffset > 0) _nextRemoteOffset--;
      notifyListeners();
    }
  }

  /// Merges the newest first page into [_cards] without discarding older
  /// already-paginated items or resetting pagination cursor past the loaded end.
  void mergeFreshPage(List<NewsCard> fresh) {
    final freshById = {for (final c in fresh) c.id: c};
    final updated = <NewsCard>[];
    final seen = <String>{};
    for (final card in fresh) {
      seen.add(card.id);
      updated.add(card);
    }
    for (final existing in _cards) {
      if (seen.add(existing.id)) {
        updated.add(freshById[existing.id] ?? existing);
      }
    }
    _cards = updated;
    if (_nextRemoteOffset < fresh.length) {
      _nextRemoteOffset = fresh.length;
    }
    notifyListeners();
  }

  /// Replaces cards with a fresh fetch (manual refresh / realtime),
  /// preserving local-only cards (e.g. just-posted, not yet in DB) at
  /// the end. Does NOT blindly re-add +1 for historical likes because
  /// server-side counters are now updated atomically via RPC.
  void setCards(List<NewsCard> fresh) {
    final freshIds = fresh.map((c) => c.id).toSet();
    _cards = [
      for (final card in fresh) card,
      for (final local in _cards)
        if (!freshIds.contains(local.id)) local,
    ];
    notifyListeners();
  }

  List<NewsCard> get savedCards =>
      _cards.where((c) => _savedIds.contains(c.id)).toList();

  List<NewsCard> get commentedCards =>
      _cards.where((c) => _commentedIds.contains(c.id)).toList();
}
