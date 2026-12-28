// Social graph helpers for PulseSwipe profiles.
//
// Profiles come from three sources, in priority order: the 100 dummy
// users, the 8 frequent DM contacts, then any card author handle seen
// in the feed. Follower/following lists for dummy users are derived
// deterministically (stable hash of handles), so counts and lists
// always agree with each other. Your own Following list is the set of
// handles you tapped Follow on (AppState.followedHandles).

import 'app_state.dart';
import 'demo_data.dart';
import 'demo_data_generated.dart';
import 'models.dart';

class UserProfileData {
  const UserProfileData({
    required this.id,
    required this.name,
    required this.handle,
    this.city,
    this.favoriteCategories = const [],
  });

  final String id;
  final String name;
  final String handle;
  final String? city;
  final List<NewsCategory> favoriteCategories;

  String get favoriteLabels =>
      favoriteCategories.map((c) => c.label).join(', ');
}

/// Stable djb2 hash (String.hashCode is not guaranteed stable).
int _stableHash(String input) {
  var hash = 5381;
  for (final unit in input.codeUnits) {
    hash = ((hash << 5) + hash + unit) & 0x7fffffff;
  }
  return hash;
}

UserProfileData profileForHandle(String handle, List<NewsCard> cards) {
  for (final user in seedDummyUsers) {
    if (user.handle == handle) {
      return UserProfileData(
        id: user.id,
        name: user.name,
        handle: user.handle,
        city: user.city,
        favoriteCategories: user.favoriteCategories,
      );
    }
  }
  for (final contact in seedContacts) {
    if (contact.handle == handle) {
      return UserProfileData(
        id: contact.id,
        name: contact.name,
        handle: contact.handle,
      );
    }
  }
  for (final card in cards) {
    if (card.authorHandle == handle) {
      return UserProfileData(
        id: 'author-$handle',
        name: card.authorName,
        handle: handle,
        city: card.location,
      );
    }
  }
  return UserProfileData(
    id: 'unknown-$handle',
    name: handle.startsWith('@') ? handle.substring(1) : handle,
    handle: handle,
  );
}

/// People who follow [handle] (deterministic dummy subset, capped).
List<UserProfileData> followersOf(String handle, List<NewsCard> cards) {
  return [
    for (final user in seedDummyUsers)
      if (user.handle != handle &&
          _stableHash('${user.handle}->follow->$handle') % 3 == 0)
        profileForHandle(user.handle, cards),
  ].take(24).toList();
}

/// People [handle] follows: for the signed-in user's own handle this
/// is the real Follow taps; for dummy users, a deterministic subset.
List<UserProfileData> followingOf(
  String handle,
  AppState state,
  List<NewsCard> cards,
) {
  if (handle == state.currentHandle) {
    return [
      for (final followed in state.followedHandles)
        profileForHandle(followed, cards),
    ];
  }
  return [
    for (final user in seedDummyUsers)
      if (user.handle != handle &&
          _stableHash('$handle->follow->${user.handle}') % 4 == 0)
        profileForHandle(user.handle, cards),
  ].take(12).toList();
}

/// Cards published by [handle], newest first.
List<NewsCard> publishedBy(String handle, List<NewsCard> cards) {
  final posts = cards.where((c) => c.authorHandle == handle).toList();
  final undated = DateTime.fromMillisecondsSinceEpoch(0);
  return posts..sort(
    (a, b) => (b.createdAt ?? undated).compareTo(a.createdAt ?? undated),
  );
}
