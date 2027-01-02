import 'dart:typed_data';

// Core data models for PulseSwipe (demo/MVP versions).
//
// Later, these same models can be filled from Firebase/Firestore or a
// Gemini-powered pipeline — see services/news_repository.dart.

const List<String> _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats a real timestamp into a concise live relative label
/// (e.g. "Just now", "5m ago", "3h ago", "2d ago", or "18 Dec").
String formatRelativeTime(DateTime timestamp, {DateTime? now}) {
  final reference = (now ?? DateTime.now()).toUtc();
  final target = timestamp.toUtc();
  final diff = reference.difference(target);
  if (diff.isNegative || diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  final local = target.toLocal();
  final month = _shortMonths[local.month - 1];
  return '${local.day} $month';
}

/// Link that opens one story. Its page (automation/story_pages.py) carries the
/// headline and photo that WhatsApp and others show under a shared link; until
/// that exists, web/404.html opens the story.
String storyLink(String cardId) =>
    Uri.https('instanews.live', '/news/$cardId').toString();

/// Story id in a link the app was opened with, or null. Also understands the
/// older `/?news=<id>` form.
String? storyIdFromLink(Uri uri) {
  final segments = uri.pathSegments;
  final id =
      uri.queryParameters['news'] ??
      (segments.length == 2 && segments.first == 'news' ? segments[1] : null);
  return id == null || id.isEmpty ? null : id;
}

/// The feed never shows a story older than this. Older ones stay in the
/// database, on their publisher's profile and in readers' saved lists.
const Duration feedMaxAge = Duration(days: 7);

/// Whether [card] still belongs in the feed (undated demo cards always do).
/// A job leaves it when applications close.
bool isFeedFresh(NewsCard card, {DateTime? now}) {
  final created = card.createdAt;
  if (created == null) return true;
  if (card.job?.isClosed(now: now) ?? false) return false;
  return (now ?? DateTime.now()).difference(created) <= feedMaxAge;
}

enum NewsCategory { all, local, stock, sports, movies, tech, jobs, following }

extension NewsCategoryLabel on NewsCategory {
  String get label => switch (this) {
    NewsCategory.all => 'All News',
    NewsCategory.local => 'Local News',
    NewsCategory.stock => 'Stock Market',
    NewsCategory.sports => 'Sports',
    NewsCategory.movies => 'Movies',
    NewsCategory.tech => 'Tech',
    NewsCategory.jobs => 'Jobs',
    NewsCategory.following => 'Following',
  };
}

/// Categories that real news cards belong to (excludes all/following filters).
const List<NewsCategory> realCategories = [
  NewsCategory.local,
  NewsCategory.stock,
  NewsCategory.sports,
  NewsCategory.movies,
  NewsCategory.tech,
  NewsCategory.jobs,
];

/// The facts of a job opening. Null means the source did not say.
class JobInfo {
  const JobInfo({
    required this.role,
    this.eligibility,
    required this.lastDate,
    required this.applyUrl,
    this.vacancies,
    this.startDate,
    this.fee,
    this.online = true,
  });

  final String role;
  final String? eligibility;
  final int? vacancies;
  final DateTime? startDate;

  /// Last day to apply.
  final DateTime lastDate;
  final String? fee;

  /// The employer's own application page or website.
  final String applyUrl;

  /// False when the form goes by post; [applyUrl] is then just the website.
  final bool online;

  bool isClosed({DateTime? now}) => !(now ?? DateTime.now()).isBefore(
    DateTime(lastDate.year, lastDate.month, lastDate.day + 1),
  );

  /// Null when [json] is not a complete opening with a web link.
  static JobInfo? fromJson(Object? json) {
    if (json is! Map) return null;
    final role = json['role'];
    final lastDate = DateTime.tryParse('${json['last_date']}');
    final applyUrl = json['apply_url'];
    if (role is! String || lastDate == null || applyUrl is! String) return null;
    if (!applyUrl.startsWith(RegExp('https?://'))) return null;
    String? text(String key) => switch (json[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    return JobInfo(
      role: role,
      eligibility: text('eligibility'),
      vacancies: (json['vacancies'] as num?)?.toInt(),
      startDate: DateTime.tryParse('${json['start_date']}'),
      lastDate: lastDate,
      fee: text('fee'),
      applyUrl: applyUrl,
      online: json['online'] != false,
    );
  }
}

class NewsCard {
  const NewsCard({
    required this.id,
    required this.category,
    required this.headline,
    required this.summary,
    required this.sourceTag,
    required this.authorHandle,
    required this.authorName,
    required this.timeLabel,
    required this.vScore,
    required this.tags,
    this.createdAt,
    this.authorId,
    this.location,
    this.sharedByHandle,
    this.likeCount = 0,
    this.viewCount = 0,
    this.commentCount = 0,
    this.shareCount = 0,
    this.coverIndex = 0,
    this.imageUrl,
    this.imageCredit,
    this.sourceUrl,
    this.localImageBytes,
    this.job,
  });

  /// Set on job openings only.
  final JobInfo? job;

  /// The texts a feed card shows, to translate ahead.
  List<String> get displayTexts => switch (job) {
    null => [headline, summary],
    final job => [headline, job.role, ?job.eligibility, ?job.fee],
  };

  final String id;
  final NewsCategory category;

  /// Max 10 words (enforced by tests for seed data).
  final String headline;

  /// 55–65 word summary (enforced by tests for seed data).
  final String summary;

  /// e.g. 'Trending on X', 'AI Digest', 'Verified Citizen', 'User Submitted'.
  final String sourceTag;

  final String authorHandle;
  final String authorName;
  final String timeLabel;

  /// Real publish timestamp from Supabase (`created_at`) or local post time.
  /// When set, [displayTime] formats it live relative to now.
  final DateTime? createdAt;

  /// Account of the reader who posted it; null for newsroom stories.
  final String? authorId;

  /// Live relative time when [createdAt] is known; falls back to [timeLabel]
  /// for offline seed/legacy cards.
  String get displayTime =>
      createdAt != null ? formatRelativeTime(createdAt!) : timeLabel;

  /// Virality score 1–100 (see PRD ranking formula).
  final double vScore;

  final List<String> tags;
  final String? location;

  /// If a friend already shared this card, the feed gives it a social boost.
  final String? sharedByHandle;

  final int likeCount;
  final int viewCount;
  final int commentCount;
  final int shareCount;

  /// Picks a gradient variant for the cover visual (0–3).
  final int coverIndex;

  /// Stock photo URL (Openverse/CC, automation-fetched) or null when
  /// the card uses the gradient cover fallback.
  final String? imageUrl;

  /// Attribution shown on the card when [imageUrl] is set.
  final String? imageCredit;

  /// Original article/post URL (automation cards); null for seed cards.
  final String? sourceUrl;

  /// Locally picked photo bytes (Post News composer, pre-upload preview).
  /// Not persisted to the DB — publishes as [imageUrl] instead.
  final Uint8List? localImageBytes;

  NewsCard copyWith({
    int? likeCount,
    int? viewCount,
    int? commentCount,
    int? shareCount,
    String? authorHandle,
    String? authorName,
    DateTime? createdAt,
  }) {
    return NewsCard(
      id: id,
      category: category,
      headline: headline,
      summary: summary,
      sourceTag: sourceTag,
      authorHandle: authorHandle ?? this.authorHandle,
      authorName: authorName ?? this.authorName,
      timeLabel: timeLabel,
      createdAt: createdAt ?? this.createdAt,
      authorId: authorId,
      vScore: vScore,
      tags: tags,
      location: location,
      sharedByHandle: sharedByHandle,
      likeCount: likeCount ?? this.likeCount,
      viewCount: viewCount ?? this.viewCount,
      commentCount: commentCount ?? this.commentCount,
      shareCount: shareCount ?? this.shareCount,
      coverIndex: coverIndex,
      imageUrl: imageUrl,
      imageCredit: imageCredit,
      sourceUrl: sourceUrl,
      localImageBytes: localImageBytes,
      job: job,
    );
  }
}

class CardComment {
  const CardComment({
    required this.id,
    required this.authorHandle,
    required this.text,
    required this.timeLabel,
    this.createdAt,
    this.authorId,
    this.editedAt,
  });

  final String id;
  final String authorHandle;
  final String text;
  final String timeLabel;
  final DateTime? createdAt;

  /// Account that wrote it; null for guests.
  final String? authorId;
  final DateTime? editedAt;

  String get displayTime =>
      createdAt != null ? formatRelativeTime(createdAt!) : timeLabel;
}

class DemoContact {
  const DemoContact({
    required this.id,
    required this.name,
    required this.handle,
    required this.colorSeed,
    this.unread = 0,
  });

  final String id;
  final String name;
  final String handle;
  final int colorSeed;
  final int unread;
}

/// A generated dummy user (100 in demo_data_generated.dart): an Indian
/// name/handle/city plus their favourite news categories. Their uploads
/// are cards in `seedUploadCards`, written into those categories.
class DummyUser {
  const DummyUser({
    required this.id,
    required this.name,
    required this.handle,
    required this.city,
    required this.favoriteCategories,
  });

  final String id;
  final String name;
  final String handle;
  final String city;
  final List<NewsCategory> favoriteCategories;

  String get favoriteLabels =>
      favoriteCategories.map((c) => c.label).join(', ');

  DemoContact toContact() => DemoContact(
    id: id,
    name: name,
    handle: handle,
    colorSeed: handle.length,
    unread: 0,
  );
}

class DmMessage {
  DmMessage({
    required this.id,
    required this.fromMe,
    this.text,
    this.newsId,
    this.createdAt,
    Map<String, int>? reactions,
  }) : reactions = reactions ?? {};

  final String id;
  final bool fromMe;
  final String? text;

  /// When set, this message is a shared news card (rich mini-card in chat).
  final String? newsId;

  /// Real timestamp (from Supabase `created_at` or local send time).
  final DateTime? createdAt;

  /// Emoji -> count, e.g. {'🔥': 3}.
  final Map<String, int> reactions;
}

enum NotificationKind { dm, comment, news, reaction }

/// One real-time notification item (persisted in `public.notifications`
/// when Supabase is connected and read-state mirrored locally).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.targetId,
    this.actorHandle,
    this.isRead = false,
  });

  final String id;
  final NotificationKind kind;
  final String title;
  final String body;

  /// Contact id (for `dm`/`reaction`) or card id (for `comment`/`news`).
  final String? targetId;
  final String? actorHandle;
  final DateTime createdAt;
  final bool isRead;

  String get displayTime => formatRelativeTime(createdAt);

  AppNotification copyWith({bool? isRead, String? id}) => AppNotification(
    id: id ?? this.id,
    kind: kind,
    title: title,
    body: body,
    targetId: targetId,
    actorHandle: actorHandle,
    createdAt: createdAt,
    isRead: isRead ?? this.isRead,
  );
}
