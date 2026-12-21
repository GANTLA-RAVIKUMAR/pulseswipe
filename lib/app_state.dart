// In-memory app state for the PulseSwipe prototype.
//
// Holds the news cards, the user's interest profile (which the
// recommendation engine updates on every like/save/share/comment/dislike),
// comments, and DM threads. Everything lives in memory for now; the
// repository layer (services/news_repository.dart) is where Firebase /
// Gemini data will plug in later without changing the UI.

import 'package:flutter/foundation.dart';

import 'demo_data.dart';
import 'demo_data_generated.dart';
import 'models.dart';
import 'recommendation.dart';
import 'services/profile_service.dart';
import 'services/username_rules.dart';

class AppState extends ChangeNotifier {
  AppState({List<NewsCard>? initialCards}) {
    _cards = initialCards != null
        ? [...initialCards]
        : [...seedCards, ...seedUploadCards];
    _threads = seedDmThreads();
  }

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
  final Set<String> _readContactIds = {};
  final Set<String> _mutedContactIds = {};
  final Set<String> _followedHandles = {};
  final Map<String, int> _viewCounts = {};
  final List<String> _viewHistory = [];
  int _sharesSent = 0;

  String? _goalPrompt;
  List<GoalInterest> _goalInterests = const [];

  // Signed-in Google identity: the real username lives in
  // public.profiles. Guests keep the legacy '@you' handle so every
  // demo flow (posts, follows, comments) works exactly as before.
  String _currentHandle = guestHandle;
  String _currentName = 'You';
  DateTime? _handleChangedAt;

  // ...

  // (fields above)

  String get currentHandle => _currentHandle;
  String get currentName => _currentName;
  bool get hasRealHandle => _currentHandle != guestHandle;
  DateTime? get handleChangedAt => _handleChangedAt;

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
    notifyListeners();
  }

  // Profile preferences shown beside the user's name (session state).
  String _language = 'English';
  String _location = 'All India';

  String get language => _language;
  String get location => _location;

  void setLanguage(String value) {
    _language = value;
    notifyListeners();
  }

  void setLocation(String value) {
    _location = value;
    notifyListeners();
  }

  /// Clears only the goal (learned profile/likes/saves are kept) — the
  /// escape hatch from an empty goal-filtered feed.
  void clearGoal() {
    _goalPrompt = null;
    _goalInterests = const [];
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
    }
    notifyListeners();
  }

  void toggleSave(NewsCard card) {
    if (_savedIds.contains(card.id)) {
      _savedIds.remove(card.id);
      profile.apply(card, -FeedWeights.save);
    } else {
      _savedIds.add(card.id);
      profile.apply(card, FeedWeights.save);
    }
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
    }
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

  void addComment(NewsCard card, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    commentsFor(card).add(
      CardComment(
        id: 'user-comment-${DateTime.now().microsecondsSinceEpoch}',
        authorHandle: _currentHandle,
        text: trimmed,
        timeLabel: 'now',
      ),
    );
    _replaceCard(card.copyWith(commentCount: card.commentCount + 1));
    // Commenting is a moderate positive signal (+0.5), once per card.
    if (_commentedIds.add(card.id)) {
      profile.apply(card, FeedWeights.comment);
    }
    notifyListeners();
  }

  // -- Sharing + DMs -----------------------------------------------------------

  /// Sends [card] as a rich news card into the DM thread with [contact].
  void shareCardTo(NewsCard card, DemoContact contact, String? note) {
    profile.apply(card, FeedWeights.share);
    _sharesSent++;
    _replaceCard(card.copyWith(shareCount: card.shareCount + 1));
    threadFor(contact.id).add(
      DmMessage(
        id: 'dm-${DateTime.now().microsecondsSinceEpoch}',
        fromMe: true,
        newsId: card.id,
        text: (note == null || note.trim().isEmpty) ? null : note.trim(),
      ),
    );
    notifyListeners();
  }

  List<DmMessage> threadFor(String contactId) {
    return _threads.putIfAbsent(contactId, () => []);
  }

  void sendDmText(String contactId, String text, {String? replyToNewsId}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty && replyToNewsId == null) return;
    threadFor(contactId).add(
      DmMessage(
        id: 'dm-${DateTime.now().microsecondsSinceEpoch}',
        fromMe: true,
        text: trimmed.isEmpty ? null : trimmed,
        newsId: replyToNewsId,
      ),
    );
    notifyListeners();
  }

  void markContactRead(String contactId) {
    if (_readContactIds.add(contactId)) notifyListeners();
  }

  // -- Chat notifications + following ----------------------------------------

  bool isMuted(String contactId) => _mutedContactIds.contains(contactId);

  void toggleMute(String contactId) {
    if (!_mutedContactIds.add(contactId)) {
      _mutedContactIds.remove(contactId);
    }
    notifyListeners();
  }

  Set<String> get followedHandles => Set.unmodifiable(_followedHandles);

  bool isFollowingHandle(String handle) => _followedHandles.contains(handle);

  void toggleFollowHandle(String handle) {
    if (!_followedHandles.add(handle)) {
      _followedHandles.remove(handle);
    }
    notifyListeners();
  }

  int unreadFor(DemoContact contact) =>
      _readContactIds.contains(contact.id) ? 0 : contact.unread;

  int get totalUnread => seedContacts.fold(0, (sum, c) => sum + unreadFor(c));

  String lastPreviewFor(DemoContact contact) {
    final thread = _threads[contact.id];
    if (thread == null || thread.isEmpty) return contact.lastPreview;
    final last = thread.last;
    if (last.text != null && last.text!.isNotEmpty) return last.text!;
    if (last.newsId != null) return 'Shared a news card';
    return contact.lastPreview;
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
