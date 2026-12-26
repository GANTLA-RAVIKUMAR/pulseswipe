// App state for PulseSwipe (Instanews).
//
// Holds the news cards, the user's interest profile (which the
// recommendation engine updates on every like/save/share/comment/dislike),
// comments, and DM threads. User preferences, likes, saves, dislikes,
// follows, mutes, goal, and DM read times persist locally via
// SharedPreferences. When Supabase is configured, citizen posts, DMs,
// comments, and ranking interactions also sync to Postgres.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo_data.dart';
import 'demo_data_generated.dart';
import 'models.dart';
import 'recommendation.dart';
import 'services/news_repository.dart';
import 'services/profile_service.dart';
import 'services/supabase_client.dart';
import 'services/username_rules.dart';

class AppState extends ChangeNotifier {
  AppState({List<NewsCard>? initialCards}) {
    _cards = initialCards != null
        ? [...initialCards]
        : [...seedCards, ...seedUploadCards];
    _threads = seedDmThreads();
  }

  static const String _readPrefsPrefix = 'pulseswipe_dm_read_';
  static const String _prefLikedIds = 'pulseswipe_liked_ids';
  static const String _prefSavedIds = 'pulseswipe_saved_ids';
  static const String _prefDislikedIds = 'pulseswipe_disliked_ids';
  static const String _prefFollowedHandles = 'pulseswipe_followed_handles';
  static const String _prefMutedContacts = 'pulseswipe_muted_contact_ids';
  static const String _prefLanguage = 'pulseswipe_language';
  static const String _prefLocation = 'pulseswipe_location';
  static const String _prefGoalPrompt = 'pulseswipe_goal_prompt';

  late List<NewsCard> _cards;
  late Map<String, List<DmMessage>> _threads;
  final Map<String, List<CardComment>> _commentsByCard = {};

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

  /// Number of newly arrived stories (from Supabase realtime / refresh)
  /// since the user last viewed the News tab.
  int get newNewsCount => _newNewsCount;

  void noteNewNewsArrived(int count) {
    if (count <= 0) return;
    _newNewsCount += count;
    notifyListeners();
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
      final lang = prefs.getString(_prefLanguage);
      if (lang != null && lang.isNotEmpty) {
        _language = lang;
        changed = true;
      }
      final loc = prefs.getString(_prefLocation);
      if (loc != null && loc.isNotEmpty) {
        _location = loc;
        changed = true;
      }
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
  String _location = 'All India';

  String get language => _language;
  String get location => _location;

  void setLanguage(String value) {
    _language = value;
    unawaited(_persistString(_prefLanguage, value));
    notifyListeners();
  }

  void setLocation(String value) {
    _location = value;
    unawaited(_persistString(_prefLocation, value));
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

  DemoContact? contactById(String id) {
    for (final contact in seedContacts) {
      if (contact.id == id) return contact;
    }
    return null;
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

  // -- Feed actions (weights from recommendation.dart) ----------------------

  void toggleLike(NewsCard card) {
    if (_likedIds.contains(card.id)) {
      _likedIds.remove(card.id);
      profile.apply(card, -FeedWeights.like);
      _replaceCard(card.copyWith(likeCount: card.likeCount - 1));
    } else {
      _likedIds.add(card.id);
      profile.apply(card, FeedWeights.like);
      _replaceCard(card.copyWith(likeCount: card.likeCount + 1));
      _logInteraction(card.id, 'like', FeedWeights.like);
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
    _viewCounts[id] = (_viewCounts[id] ?? 0) + 1;
    _viewHistory.remove(id);
    _viewHistory.insert(0, id);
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
      final pool = categoryCommentPool[card.category] ?? const <CardComment>[];
      return [...pool];
    });
  }

  /// Merges comments fetched from Supabase `public.card_comments` (deduped).
  void mergeRemoteComments(String cardId, List<CardComment> remote) {
    if (remote.isEmpty) return;
    final card = cardById(cardId);
    final list = card != null
        ? commentsFor(card)
        : _commentsByCard.putIfAbsent(cardId, () => []);
    final existingIds = list.map((c) => c.id).toSet();
    var changed = false;
    for (final comment in remote) {
      if (existingIds.add(comment.id)) {
        list.add(comment);
        changed = true;
      }
    }
    if (changed) notifyListeners();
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
    }
    _logInteraction(card.id, 'comment', FeedWeights.comment);
    final client = PulseSupabase.client;
    if (client != null) {
      unawaited(
        SupabaseNewsRepository(client)
            .insertComment(
              cardId: card.id,
              authorHandle: _currentHandle,
              text: trimmed,
            )
            .then((saved) {
              final idx = list.indexWhere((c) => c.id == local.id);
              if (idx >= 0) {
                list[idx] = saved;
                notifyListeners();
              }
            })
            .catchError((Object e) {
              debugPrint('Comment sync failed: $e');
              setSyncError('Comment saved locally only (sync unavailable).');
            }),
      );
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
      id: 'dm-${now.microsecondsSinceEpoch}',
      fromMe: true,
      newsId: card.id,
      text: (note == null || note.trim().isEmpty) ? null : note.trim(),
      createdAt: now,
    );
    threadFor(contact.id).add(message);
    _logInteraction(card.id, 'share', FeedWeights.share);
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
      id: 'dm-${now.microsecondsSinceEpoch}',
      fromMe: true,
      text: trimmed.isEmpty ? null : trimmed,
      newsId: replyToNewsId,
      createdAt: now,
    );
    threadFor(contactId).add(message);
    _persistDmToRemote(contactId, message);
    notifyListeners();
  }

  void _persistDmToRemote(String contactId, DmMessage message) {
    final client = PulseSupabase.client;
    if (client == null) return;
    unawaited(
      SupabaseNewsRepository(client)
          .insertDmMessage(contactId, message)
          .catchError((Object e) {
            debugPrint('DM sync failed: $e');
            setSyncError('Message kept on this device only (sync failed).');
          }),
    );
  }

  /// Replaces/merges DM history loaded from Supabase (`public.dm_messages`).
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
      list.sort((a, b) {
        final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
        final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
        return at.compareTo(bt);
      });
    }
    if (changed) notifyListeners();
  }

  /// Appends a single realtime DM message arriving from Supabase.
  void ingestRemoteDm(String contactId, DmMessage message) {
    final list = threadFor(contactId);
    if (list.any((m) => m.id == message.id)) return;
    list.add(message);
    notifyListeners();
  }

  void markContactRead(String contactId) {
    final now = DateTime.now().toUtc();
    _lastReadAtByContact[contactId] = now;
    unawaited(_persistReadTime(contactId, now));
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

  /// Total unread count shown on the Chats navigation badge.
  /// Excludes muted conversations so muting genuinely silences notifications.
  int get totalUnread => seedContacts.fold(
    0,
    (sum, c) => sum + (isMuted(c.id) ? 0 : unreadFor(c)),
  );

  String lastPreviewFor(DemoContact contact) {
    final thread = _threads[contact.id];
    if (thread == null || thread.isEmpty) return contact.lastPreview;
    final last = thread.last;
    if (last.text != null && last.text!.isNotEmpty) return last.text!;
    if (last.newsId != null) return 'Shared a news card';
    return contact.lastPreview;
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

  /// Replaces cards with a fresh fetch (manual refresh / realtime),
  /// preserving local-only cards (e.g. just-posted, not yet in DB) at
  /// the end and re-applying this session's like/comment count deltas.
  void setCards(List<NewsCard> fresh) {
    final freshIds = fresh.map((c) => c.id).toSet();
    _cards = [
      for (final card in fresh)
        card.copyWith(
          likeCount: card.likeCount + (_likedIds.contains(card.id) ? 1 : 0),
          commentCount:
              card.commentCount + (_commentedIds.contains(card.id) ? 1 : 0),
        ),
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
