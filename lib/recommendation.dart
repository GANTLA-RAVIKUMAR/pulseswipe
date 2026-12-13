// Weighted interest recommendation engine (PRD section D).
//
// Interaction weights:
//   Save/Bookmark  10/10  -> +1.0 to category + tags
//   In-App Share    9/10  -> +0.9
//   Like            8/10  -> +0.8
//   Comment         5/10  -> +0.5
//   Dislike         1/10  -> -0.9 to tags, category suppressed for 24 hours
//
// FeedScore(u, a) = (CategoryAffinity + TagMatch) scaled
//                 + 0.35 * Vscore(a)
//                 + SocialBoost(friends shared it)
//                 - SeenPenalty
// Plus a 15% discovery slot so the feed does not become an echo chamber.

import 'models.dart';

class FeedWeights {
  FeedWeights._();

  static const double save = 1.0;
  static const double share = 0.9;
  static const double like = 0.8;
  static const double comment = 0.5;

  /// Dislike applies this (negative) delta to the card's tags.
  static const double dislikeTagDelta = -0.9;
}

class InterestProfile {
  final Map<NewsCategory, double> categoryAffinity = {
    for (final c in realCategories) c: 0,
  };

  final Map<String, double> tagAffinity = {};

  /// Category -> moment until which it is suppressed (after a dislike).
  final Map<NewsCategory, DateTime> suppressedUntil = {};

  double categoryScore(NewsCategory category, {DateTime? now}) {
    final until = suppressedUntil[category];
    if (until != null && (now ?? DateTime.now()).isBefore(until)) {
      return -1.5; // Suppressed for 24h after a dislike in this category.
    }
    return categoryAffinity[category] ?? 0;
  }

  double tagScore(NewsCard card) {
    if (card.tags.isEmpty) return 0;
    var total = 0.0;
    for (final tag in card.tags) {
      total += tagAffinity[tag] ?? 0;
    }
    return total / card.tags.length;
  }

  /// Applies a positive or negative affinity update for [card].
  void apply(NewsCard card, double delta) {
    final current = categoryAffinity[card.category] ?? 0;
    categoryAffinity[card.category] = (current + delta).clamp(-2, 4).toDouble();
    for (final tag in card.tags) {
      final tagCurrent = tagAffinity[tag] ?? 0;
      tagAffinity[tag] = (tagCurrent + delta).clamp(-2, 4).toDouble();
    }
  }

  /// Dislike: penalize tags and suppress the category for 24 hours.
  void applyDislike(NewsCard card, {DateTime? now}) {
    apply(card, FeedWeights.dislikeTagDelta);
    suppressedUntil[card.category] = (now ?? DateTime.now()).add(
      const Duration(hours: 24),
    );
  }

  void clearSuppression(NewsCategory category) {
    suppressedUntil.remove(category);
  }
}

/// Scores one card for one user. Higher is shown earlier in the feed.
double feedScore(
  NewsCard card,
  InterestProfile profile, {
  required Set<String> seenIds,
  DateTime? now,
}) {
  final categoryPart = profile.categoryScore(card.category, now: now) * 10;
  final tagPart = profile.tagScore(card) * 10;
  final viralityPart = 0.35 * card.vScore;
  final socialBoost = card.sharedByHandle != null ? 5 : 0;
  final seenPenalty = seenIds.contains(card.id) ? 8 : 0;
  return categoryPart + tagPart + viralityPart + socialBoost - seenPenalty;
}

/// Ranked feed with a discovery slot: the best unseen trending card from
/// outside the top picks is moved to position 7 (0-indexed 6), so roughly
/// 15% of the feed stays outside the user's usual bubble.
List<NewsCard> rankFeed(
  List<NewsCard> cards,
  InterestProfile profile, {
  required Set<String> seenIds,
  DateTime? now,
}) {
  final ranked = [...cards]
    ..sort(
      (a, b) => feedScore(
        b,
        profile,
        seenIds: seenIds,
        now: now,
      ).compareTo(feedScore(a, profile, seenIds: seenIds, now: now)),
    );

  if (ranked.length > 7) {
    final topIds = ranked.take(5).map((c) => c.id).toSet();
    NewsCard? discovery;
    for (final candidate in ranked) {
      if (!topIds.contains(candidate.id) &&
          !seenIds.contains(candidate.id) &&
          (discovery == null || candidate.vScore > discovery.vScore)) {
        discovery = candidate;
      }
    }
    if (discovery != null) {
      ranked.remove(discovery);
      ranked.insert(6, discovery);
    }
  }
  return ranked;
}
