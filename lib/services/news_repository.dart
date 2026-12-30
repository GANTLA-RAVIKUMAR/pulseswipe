// Data-source boundary for news cards, comments, DMs, and interactions.
//
// The UI only depends on this interface:
//   * DemoNewsRepository — built-in seed cards, always available.
//   * SupabaseNewsRepository — reads/writes Supabase tables (publishable
//     key client; see supabase_client.dart). The Gemini pipeline writes
//     finished cards into the same table with the secret key server-side.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../demo_data.dart';
import '../models.dart';

/// One paginated slice of news cards with cursor metadata.
class NewsPage {
  const NewsPage({
    required this.items,
    required this.hasMore,
    required this.nextOffset,
  });

  final List<NewsCard> items;
  final bool hasMore;
  final int nextOffset;
}

abstract class NewsRepository {
  Future<List<NewsCard>> fetchCards();

  Future<NewsPage> fetchPage({int limit = 30, int offset = 0});
}

/// Prototype repository: returns the built-in demo cards.
class DemoNewsRepository implements NewsRepository {
  const DemoNewsRepository({this.cards});

  final List<NewsCard>? cards;

  List<NewsCard> get _source => cards ?? seedCards;

  @override
  Future<List<NewsCard>> fetchCards() async => _source;

  @override
  Future<NewsPage> fetchPage({int limit = 30, int offset = 0}) async {
    final source = _source;
    if (offset >= source.length || limit <= 0) {
      return NewsPage(
        items: const [],
        hasMore: false,
        nextOffset: source.length,
      );
    }
    final end = (offset + limit).clamp(0, source.length);
    return NewsPage(
      items: source.sublist(offset, end),
      hasMore: end < source.length,
      nextOffset: end,
    );
  }
}

/// Reads and writes PulseSwipe data through Supabase (`public.*` tables).
class SupabaseNewsRepository implements NewsRepository {
  SupabaseNewsRepository(this._client);

  /// More than a day of stories in every category; older ones of the week
  /// load as the reader gets near the end.
  static const int defaultPageSize = 200;

  final SupabaseClient _client;

  @override
  Future<List<NewsCard>> fetchCards() async {
    final page = await fetchPage(limit: 100, offset: 0);
    return page.items;
  }

  @override
  Future<NewsPage> fetchPage({
    int limit = defaultPageSize,
    int offset = 0,
  }) async {
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;
    // Fetch one extra row to determine whether another page exists.
    final rows = await _client
        .from('news_cards')
        .select()
        .isFilter('archived_at', null)
        .gte(
          'created_at',
          DateTime.now().toUtc().subtract(feedMaxAge).toIso8601String(),
        )
        .order('created_at', ascending: false)
        .order('v_score', ascending: false)
        .range(safeOffset, safeOffset + safeLimit);
    final hasMore = rows.length > safeLimit;
    final slice = hasMore ? rows.sublist(0, safeLimit) : rows;
    final items = slice.map(cardFromRow).toList();
    return NewsPage(
      items: items,
      hasMore: hasMore,
      nextOffset: safeOffset + items.length,
    );
  }

  /// Everything [handle] ever published, newest first, however old.
  Future<List<NewsCard>> fetchByAuthor(String handle) async {
    final rows = await _client
        .from('news_cards')
        .select()
        .eq('author_handle', handle)
        .isFilter('archived_at', null)
        .order('created_at', ascending: false)
        .limit(300);
    return rows.map(cardFromRow).toList();
  }

  /// Specific cards by id, however old (saved, liked, shared in chats).
  Future<List<NewsCard>> fetchByIds(Iterable<String> ids) async {
    final all = ids.toList();
    final cards = <NewsCard>[];
    for (var i = 0; i < all.length; i += 100) {
      final end = i + 100 < all.length ? i + 100 : all.length;
      final rows = await _client
          .from('news_cards')
          .select()
          .inFilter('id', all.sublist(i, end));
      cards.addAll(rows.map(cardFromRow));
    }
    return cards;
  }

  /// Inserts a citizen-submitted card into `public.news_cards`
  /// (allowed for anon/authenticated when `source_tag = 'User Submitted'`).
  Future<NewsCard> insertCitizenCard(NewsCard card) async {
    final payload = {
      'id': card.id,
      'category': card.category.name,
      'headline': card.headline,
      'summary': card.summary,
      'source_tag': 'User Submitted',
      'author_handle': card.authorHandle,
      'author_name': card.authorName,
      'time_label': 'now',
      'v_score': card.vScore,
      'tags': card.tags,
      'location': card.location,
      'cover_index': card.coverIndex,
      'image_url': card.imageUrl,
      'image_credit': card.imageCredit,
      'source_url': card.sourceUrl,
    };
    final row = await _client
        .from('news_cards')
        .insert(payload)
        .select()
        .single();
    return cardFromRow(row);
  }

  /// Loads comments attached to [cardId], oldest -> newest.
  Future<List<CardComment>> fetchComments(String cardId) async {
    final rows = await _client
        .from('card_comments')
        .select()
        .eq('card_id', cardId)
        .order('created_at', ascending: true);
    return rows.map(commentFromRow).toList();
  }

  /// Inserts a comment into `public.card_comments` (Postgres generates UUID id).
  Future<CardComment> insertComment({
    required String cardId,
    required String authorHandle,
    required String text,
  }) async {
    final trimmed = text.trim();
    final safeText = trimmed.length > 500 ? trimmed.substring(0, 500) : trimmed;
    final row = await _client
        .from('card_comments')
        .insert({
          'card_id': cardId,
          'author_handle': authorHandle,
          'text': safeText,
          'time_label': 'now',
        })
        .select()
        .single();
    return commentFromRow(row);
  }

  /// Logs a ranking interaction in `public.user_interactions`.
  Future<void> recordInteraction({
    required String cardId,
    required String action,
    required double weight,
  }) async {
    await _client.from('user_interactions').insert({
      'card_id': cardId,
      'action': action,
      'weight': weight,
    });
  }

  /// Loads the latest [limit] DM messages grouped by `contact_id` (oldest → newest).
  Future<Map<String, List<DmMessage>>> fetchDmMessages({
    int limit = 300,
  }) async {
    final rows = await _client
        .from('dm_messages')
        .select()
        .order('created_at', ascending: false)
        .limit(limit.clamp(1, 1000));
    final grouped = <String, List<DmMessage>>{};
    for (final row in rows.reversed) {
      final contactId = row['contact_id'] as String?;
      if (contactId == null || contactId.isEmpty) continue;
      grouped.putIfAbsent(contactId, () => []).add(dmFromRow(row));
    }
    return grouped;
  }

  /// Inserts a DM message (or shared news card) into `public.dm_messages`.
  Future<void> insertDmMessage(String contactId, DmMessage message) async {
    await _client.from('dm_messages').insert({
      'id': message.id,
      'contact_id': contactId,
      'from_me': message.fromMe,
      'text': message.text,
      'news_id': message.newsId,
      'reactions': message.reactions,
    });
  }

  /// Atomically increments/decrements a DM reaction via Postgres RPC.
  /// Falls back to direct `reactions` column update if RPC is not deployed yet.
  Future<Map<String, int>?> toggleDmReactionRpc(
    String messageId,
    String emoji,
    int delta,
    Map<String, int> fallbackReactions,
  ) async {
    try {
      final res = await _client.rpc(
        'toggle_dm_reaction',
        params: {'p_message_id': messageId, 'p_emoji': emoji, 'p_delta': delta},
      );
      if (res is Map) {
        return {
          for (final entry in res.entries)
            entry.key.toString(): _int(entry.value),
        };
      }
      return null;
    } catch (_) {
      await updateDmReactions(messageId, fallbackReactions);
      return null;
    }
  }

  /// Atomically updates `news_cards` counters (`like`, `unlike`, `view`, `share`).
  Future<void> incrementCardMetric(String cardId, String metric) async {
    await _client.rpc(
      'increment_card_metric',
      params: {'p_card_id': cardId, 'p_metric': metric},
    );
  }

  /// Persists updated emoji reaction counts for a DM message.
  Future<void> updateDmReactions(
    String messageId,
    Map<String, int> reactions,
  ) async {
    await _client
        .from('dm_messages')
        .update({'reactions': reactions})
        .eq('id', messageId);
  }

  /// Loads latest notifications newest -> oldest.
  Future<List<AppNotification>> fetchNotifications({int limit = 50}) async {
    final rows = await _client
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(limit.clamp(1, 100));
    return rows.map(notificationFromRow).toList();
  }

  static AppNotification notificationFromRow(Map<String, dynamic> row) {
    final kindName = row['kind'] as String? ?? 'news';
    final kind = NotificationKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => NotificationKind.news,
    );
    return AppNotification(
      id: row['id'] as String? ?? '',
      kind: kind,
      title: row['title'] as String? ?? 'Update',
      body: row['body'] as String? ?? '',
      targetId: row['target_id'] as String?,
      actorHandle: row['actor_handle'] as String?,
      isRead: row['is_read'] as bool? ?? false,
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
    );
  }

  static CardComment commentFromRow(Map<String, dynamic> row) {
    return CardComment(
      id: row['id'] as String? ?? '',
      authorHandle: row['author_handle'] as String? ?? '@unknown',
      text: row['text'] as String? ?? '',
      timeLabel: row['time_label'] as String? ?? 'now',
      createdAt: _parseDate(row['created_at']),
    );
  }

  static DmMessage dmFromRow(Map<String, dynamic> row) {
    final rawReactions = row['reactions'];
    final reactions = <String, int>{};
    if (rawReactions is Map) {
      for (final entry in rawReactions.entries) {
        reactions[entry.key.toString()] = _int(entry.value);
      }
    }
    return DmMessage(
      id: row['id'] as String? ?? '',
      fromMe: row['from_me'] as bool? ?? false,
      text: row['text'] as String?,
      newsId: row['news_id'] as String?,
      createdAt: _parseDate(row['created_at']),
      reactions: reactions,
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    return parsed?.toLocal();
  }

  static int _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  static NewsCard cardFromRow(Map<String, dynamic> row) {
    final categoryName = row['category'] as String? ?? 'local';
    final category = NewsCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => NewsCategory.local,
    );
    return NewsCard(
      id: row['id'] as String? ?? '',
      category:
          category == NewsCategory.all || category == NewsCategory.following
          ? NewsCategory.local
          : category,
      headline: row['headline'] as String? ?? '',
      summary: row['summary'] as String? ?? '',
      sourceTag: row['source_tag'] as String? ?? 'AI Digest',
      authorHandle: row['author_handle'] as String? ?? '@unknown',
      authorName: row['author_name'] as String? ?? 'Unknown',
      timeLabel: row['time_label'] as String? ?? 'now',
      createdAt: _parseDate(row['created_at']),
      vScore: (row['v_score'] as num? ?? 50).toDouble(),
      tags: ((row['tags'] as List?) ?? const [])
          .map((tag) => tag.toString())
          .toList(),
      location: row['location'] as String?,
      sharedByHandle: row['shared_by_handle'] as String?,
      likeCount: _int(row['like_count']),
      viewCount: _int(row['view_count']),
      commentCount: _int(row['comment_count']),
      shareCount: _int(row['share_count']),
      coverIndex: _int(row['cover_index']),
      imageUrl: row['image_url'] as String?,
      imageCredit: row['image_credit'] as String?,
      sourceUrl: row['source_url'] as String?,
      job: category == NewsCategory.jobs ? JobInfo.fromJson(row['job']) : null,
    );
  }
}
