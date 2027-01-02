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
//                 - AgePenalty(12 per day, so today's stories lead)
//                 + Topic(24 = two days, for categories chosen by the reader)
//                 + Home(26 own city, 20 own state, -8 other states' local news)
// Plus a 15% discovery slot so the feed does not become an echo chamber.
//
// The score orders undated (demo) cards. Real stories follow the clock: see
// [rankFeed].

import 'models.dart';
import 'places.dart';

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

  /// Chosen by the reader (welcome screen, Profile), not learned.
  Set<NewsCategory> topics = const {};
  String location = allIndia;

  double topicScore(NewsCard card) => topics.contains(card.category) ? 24 : 0;

  /// About the reader's own place, or one of the chosen topics. Local news of
  /// other states is not, even when Local is chosen.
  bool isOwn(NewsCard card) => switch (matchHome(card, location)) {
    HomeMatch.city || HomeMatch.state => true,
    HomeMatch.elsewhere => false,
    HomeMatch.none => topics.contains(card.category),
  };

  double homeScore(NewsCard card) => switch (matchHome(card, location)) {
    HomeMatch.city => 26,
    HomeMatch.state => 20,
    HomeMatch.elsewhere => -8,
    HomeMatch.none => 0,
  };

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
  final created = card.createdAt;
  final ageDays = created == null
      ? 0.0
      : (now ?? DateTime.now()).difference(created).inMinutes / (24 * 60);
  final agePenalty = 12 * ageDays.clamp(0.0, 7.0);
  return profile.topicScore(card) +
      profile.homeScore(card) +
      categoryPart +
      tagPart +
      viralityPart +
      socialBoost -
      seenPenalty -
      agePenalty;
}

/// How many of the reader's own stories open the feed, and how old they may be.
const int ownStoriesFirst = 5;
const Duration ownStoryAge = Duration(hours: 24);

/// The feed: first the newest unread stories of the reader's own topics and
/// place, then everything else by time, newest first. Stories already read
/// follow after the unread ones, disliked categories come last.
List<NewsCard> rankFeed(
  List<NewsCard> cards,
  InterestProfile profile, {
  required Set<String> seenIds,
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  final dated = cards.where((card) => card.createdAt != null).toList()
    ..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
  final own = <NewsCard>[];
  final unread = <NewsCard>[];
  final read = <NewsCard>[];
  final disliked = <NewsCard>[];
  for (final card in dated) {
    if (profile.categoryScore(card.category, now: now) <= -1.5) {
      disliked.add(card);
    } else if (seenIds.contains(card.id)) {
      read.add(card);
    } else if (own.length < ownStoriesFirst &&
        clock.difference(card.createdAt!) < ownStoryAge &&
        profile.isOwn(card)) {
      own.add(card);
    } else {
      unread.add(card);
    }
  }
  final undated = cards.where((card) => card.createdAt == null).toList();
  return [
    ...own,
    ...unread,
    ...read,
    ...disliked,
    ..._rankByScore(undated, profile, seenIds: seenIds, now: now),
  ];
}

/// Ranked feed with a discovery slot: the best unseen trending card from
/// outside the top picks is moved to position 7 (0-indexed 6), so roughly
/// 15% of the feed stays outside the user's usual bubble.
List<NewsCard> _rankByScore(
  List<NewsCard> cards,
  InterestProfile profile, {
  required Set<String> seenIds,
  DateTime? now,
}) {
  final scores = {
    for (final card in cards)
      card.id: feedScore(card, profile, seenIds: seenIds, now: now),
  };
  final ranked = [...cards]
    ..sort((a, b) => scores[b.id]!.compareTo(scores[a.id]!));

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

// ---------------------------------------------------------------------------
// Goal mode ("What do you want to become?")
// ---------------------------------------------------------------------------

/// One derived interest from a user's goal prompt, e.g. for
/// "I want to become a Cricketer": Sports (x3), Motivation (x2),
/// Cricketer's life (x2), Funny memes (x1.5).
class GoalInterest {
  const GoalInterest({
    required this.label,
    this.category,
    this.keywords = const [],
    required this.weight,
  });

  final String label;
  final NewsCategory? category;
  final List<String> keywords;
  final double weight;

  /// Display form for the interest list, e.g. `Sports ×3`.
  String get displayLabel {
    final w = weight == weight.roundToDouble()
        ? weight.toInt().toString()
        : weight.toString();
    return '$label ×$w';
  }
}

const _motivationKeywords = [
  'motivat',
  'inspir',
  'success',
  'dream',
  'hard work',
  'never give up',
  'journey',
  'achieve',
];

/// Parses a free-text goal prompt into the interest list that drives
/// goal-mode feed filtering. Rule-based (works offline, deterministic).
List<GoalInterest> parseGoalInterests(String prompt) {
  final p = prompt.toLowerCase();
  final interests = <GoalInterest>[];

  void add(GoalInterest interest) {
    if (!interests.any((i) => i.label == interest.label)) {
      interests.add(interest);
    }
  }

  void addMotivation(double weight) => add(
    GoalInterest(
      label: 'Motivation',
      keywords: _motivationKeywords,
      weight: weight,
    ),
  );

  void addMemes(double weight) => add(
    GoalInterest(
      label: 'Funny memes',
      keywords: const ['funny', 'meme', 'comedy', 'hilarious', 'laugh'],
      weight: weight,
    ),
  );

  if (p.contains('cricket') || p.contains('batsman') || p.contains('bowler')) {
    add(
      const GoalInterest(
        label: 'Cricket',
        category: NewsCategory.sports,
        weight: 3,
        keywords: [
          'cricket',
          'batsman',
          'bowler',
          'wicket',
          'innings',
          'stadium',
          'runs',
          'ipl',
          'captain',
          'debut',
        ],
      ),
    );
    add(
      const GoalInterest(
        label: "Cricketer's life",
        weight: 2,
        keywords: [
          'training',
          'practice',
          'coach',
          'struggle',
          'early life',
          'biography',
          'net practice',
        ],
      ),
    );
    addMotivation(2);
    addMemes(1.5);
  }
  if (p.contains('football') || p.contains('soccer') || p.contains('striker')) {
    add(
      const GoalInterest(
        label: 'Football',
        category: NewsCategory.sports,
        weight: 3,
        keywords: ['football', 'striker', 'league', 'goal', 'club', 'match'],
      ),
    );
    addMotivation(2);
    addMemes(1.5);
  }
  if (p.contains('stock') ||
      p.contains('trader') ||
      p.contains('trading') ||
      p.contains('investor') ||
      p.contains('sensex') ||
      p.contains('share market')) {
    add(
      const GoalInterest(
        label: 'Stock Market',
        category: NewsCategory.stock,
        weight: 3,
        keywords: [
          'stocks',
          'shares',
          'sensex',
          'nifty',
          'investors',
          'profit',
          'market',
          'banking',
        ],
      ),
    );
    add(
      const GoalInterest(
        label: 'Market memes',
        weight: 1,
        keywords: ['funny', 'meme', 'comedy'],
      ),
    );
    addMotivation(1.5);
  }
  if (p.contains('actor') ||
      p.contains('actress') ||
      p.contains('director') ||
      p.contains('bollywood') ||
      p.contains('movie') ||
      p.contains('film') ||
      p.contains('cinema')) {
    add(
      const GoalInterest(
        label: 'Movies',
        category: NewsCategory.movies,
        weight: 3,
        keywords: [
          'film',
          'movie',
          'actor',
          'actress',
          'director',
          'cinema',
          'trailer',
          'premiere',
        ],
      ),
    );
    add(
      const GoalInterest(
        label: 'Cinema life',
        weight: 2,
        keywords: [
          'shooting',
          'audition',
          'debut',
          'behind the scenes',
          'festival',
        ],
      ),
    );
    addMotivation(1.5);
    addMemes(1.5);
  }
  if (p.contains('engineer') ||
      p.contains('developer') ||
      p.contains('coder') ||
      p.contains('programmer') ||
      p.contains('software') ||
      p.contains('tech') ||
      p.contains('founder') ||
      p.contains('startup')) {
    add(
      const GoalInterest(
        label: 'Technology',
        category: NewsCategory.tech,
        weight: 3,
        keywords: [
          'technology',
          'gadgets',
          'startup',
          'developers',
          'software',
          'ai',
          'upi',
        ],
      ),
    );
    add(
      const GoalInterest(
        label: 'Tech life',
        weight: 2,
        keywords: [
          'coding',
          'founder',
          'company',
          'launches',
          'funds',
          'builds',
        ],
      ),
    );
    addMotivation(1.5);
  }
  if (p.contains('athelete') ||
      p.contains('athlete') ||
      p.contains('runner') ||
      p.contains('marathon') ||
      p.contains('sprinter')) {
    add(
      const GoalInterest(
        label: 'Athletics',
        category: NewsCategory.sports,
        weight: 3,
        keywords: [
          'athlete',
          'sprinter',
          'marathon',
          'running',
          'record',
          'race',
        ],
      ),
    );
    addMotivation(2);
  }
  if (p.contains('meme') || p.contains('funny') || p.contains('comedy')) {
    addMemes(2);
  }

  if (interests.isEmpty) {
    // Generic fallback: the meaningful words of the prompt become the
    // interest (e.g. "I want to become a Chef" -> Chef x2.5).
    const stopwords = {
      'i',
      'want',
      'to',
      'become',
      'be',
      'a',
      'an',
      'the',
      'my',
      'goal',
      'is',
      'and',
      'or',
      'in',
      'life',
    };
    final words = p
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.isNotEmpty && !stopwords.contains(w))
        .toList();
    if (words.isNotEmpty) {
      final phrase = words.take(4).join(' ');
      final label = phrase
          .split(' ')
          .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
          .join(' ');
      add(GoalInterest(label: label, keywords: words, weight: 2.5));
    }
  }
  return interests;
}

/// How strongly [card] matches the goal interests (0 = no match).
double goalMatchScore(NewsCard card, List<GoalInterest> interests) {
  if (interests.isEmpty) return 0;
  final text =
      '${card.headline} ${card.summary} ${card.tags.join(' ')} ${card.authorHandle}'
          .toLowerCase();
  var score = 0.0;
  for (final interest in interests) {
    if (interest.category != null && card.category == interest.category) {
      score += interest.weight * 2;
    }
    var hits = 0;
    for (final keyword in interest.keywords) {
      if (text.contains(keyword)) hits++;
    }
    // Distinct keyword hits add up, capped per interest.
    score += interest.weight * (hits > 3 ? 3 : hits);
  }
  return score;
}

bool matchesGoal(NewsCard card, List<GoalInterest> interests) =>
    interests.isEmpty || goalMatchScore(card, interests) > 0;
