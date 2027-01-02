// Data-source boundary for news cards, comments, DMs, and interactions.
//
// The UI only depends on this interface:
//   * DemoNewsRepository — built-in seed cards, always available.
//   * SupabaseNewsRepository — reads/writes Supabase tables (publishable
//     key client; see supabase_client.dart). The Gemini pipeline writes
//     finished cards into the same table with the secret key server-side.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../avatars.dart';
import '../demo_data.dart';
import '../localization.dart';
import '../models.dart';
import '../reader_prefs.dart';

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
    final lang = await _readerLanguage();
    // Fetch one extra row to determine whether another page exists.
    final rows = await _client
        .from('news_cards')
        .select(_withTranslation)
        .eq('card_translations.lang', lang)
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

  /// A story together with its stored translation (automation/translate.py),
  /// filtered to one language.
  static const String _withTranslation = '*,card_translations(lang,texts)';

  static Future<String> _readerLanguage() async =>
      languageCodeForDisplay((await ReaderPrefs.load()).language ?? 'English');

  /// Makes the stored translations of [cards] into [code] known to the app.
  Future<void> loadTranslations(List<NewsCard> cards, String code) async {
    final byId = {for (final card in cards) card.id: card};
    final ids = byId.keys.toList();
    for (var i = 0; i < ids.length; i += 100) {
      final end = i + 100 < ids.length ? i + 100 : ids.length;
      final rows = await _client
          .from('card_translations')
          .select('card_id,lang,texts')
          .eq('lang', code)
          .inFilter('card_id', ids.sublist(i, end));
      for (final row in rows) {
        _keepTranslation(byId['${row['card_id']}']!, row);
      }
    }
  }

  static void _keepTranslation(NewsCard card, Map<String, dynamic> row) {
    final texts = card.displayTexts;
    final translated = row['texts'] as List;
    if (texts.length != translated.length) return;
    for (var i = 0; i < texts.length; i++) {
      TranslationService.keep('${row['lang']}', texts[i], '${translated[i]}');
    }
  }

  /// Everything [handle] ever published, newest first, however old.
  Future<List<NewsCard>> fetchByAuthor(String handle) async {
    final lang = await _readerLanguage();
    final rows = await _client
        .from('news_cards')
        .select(_withTranslation)
        .eq('card_translations.lang', lang)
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
    final lang = await _readerLanguage();
    for (var i = 0; i < all.length; i += 100) {
      final end = i + 100 < all.length ? i + 100 : all.length;
      final rows = await _client
          .from('news_cards')
          .select(_withTranslation)
          .eq('card_translations.lang', lang)
          .inFilter('id', all.sublist(i, end));
      cards.addAll(rows.map(cardFromRow));
    }
    return cards;
  }

  /// Sends a reader's post to the admin, who publishes or discards it.
  Future<void> submitPost({
    required NewsCard card,
    required String? state,
  }) async {
    await _client.rpc(
      'submit_post',
      params: {
        'p_headline': card.headline,
        'p_summary': card.summary,
        'p_category': card.category.name,
        'p_location': card.location,
        'p_state': state,
        'p_image_url': card.imageUrl,
      },
    );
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

  /// Adds a comment. The server puts the account's name on it; [device] marks
  /// a guest's comment as theirs.
  Future<CardComment> addComment({
    required String cardId,
    required String text,
    required String device,
  }) async => commentFromRow(
    await _client.rpc(
      'add_comment',
      params: {'p_card_id': cardId, 'p_text': text, 'p_device': device},
    ),
  );

  Future<CardComment> editComment({
    required String id,
    required String text,
    required String device,
  }) async => commentFromRow(
    await _client.rpc(
      'edit_comment',
      params: {'p_id': id, 'p_text': text, 'p_device': device},
    ),
  );

  Future<void> deleteComment({
    required String id,
    required String device,
  }) async =>
      _client.rpc('delete_comment', params: {'p_id': id, 'p_device': device});

  /// Deletes the signed-in reader's own post, and its photo.
  Future<void> deleteMyPost(NewsCard card) async {
    await _client.rpc('delete_my_post', params: {'p_id': card.id});
    final file = (card.imageUrl ?? '').split('/public/news-media/').last;
    if (!file.startsWith('posts/')) return;
    try {
      await _client.storage.from('news-media').remove([file]);
    } catch (_) {
      // The post itself is gone; the file is no longer shown anywhere.
    }
  }

  Future<void> report({
    required String type,
    required String id,
    required String reason,
    required String details,
    required String device,
  }) async => _client.rpc(
    'report_content',
    params: {
      'p_type': type,
      'p_id': id,
      'p_reason': reason,
      'p_details': details,
      'p_device': device,
    },
  );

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

  /// The reader's latest messages by chat partner, oldest first. The database
  /// returns only messages they sent or received.
  Future<Map<String, List<DmMessage>>> fetchChats(String me) async {
    final rows = await _client
        .from('chat_messages')
        .select()
        .order('created_at', ascending: false)
        .limit(1000);
    final chats = <String, List<DmMessage>>{};
    for (final row in rows.reversed) {
      chats.putIfAbsent(partnerOf(row, me), () => []).add(dmFromRow(row, me));
    }
    return chats;
  }

  /// The other person in a chat message.
  static String partnerOf(Map<String, dynamic> row, String me) =>
      '${row['sender'] == me ? row['recipient'] : row['sender']}';

  Future<void> sendChatMessage(String to, DmMessage message) async {
    await _client.from('chat_messages').insert({
      'id': message.id,
      'recipient': to,
      'text': message.text,
      'news_id': message.newsId,
    });
  }

  Future<Map<String, int>> react(
    String messageId,
    String emoji, {
    required bool on,
  }) async => reactionCounts(
    await _client.rpc(
      'react_to_chat_message',
      params: {'p_message': messageId, 'p_emoji': emoji, 'p_on': on},
    ),
  );

  static DemoContact _personFromRow(Map<String, dynamic> row) {
    final handle = row['handle'] as String? ?? '';
    Avatars.instance.put(handle, row['avatar'] as String?);
    return DemoContact(
      id: row['auth_uid'] as String,
      name: row['name'] as String? ?? handle,
      handle: handle,
      colorSeed: handle.length,
    );
  }

  /// Signed-up readers with these account ids.
  Future<List<DemoContact>> fetchPeople(Iterable<String> ids) async {
    if (ids.isEmpty) return const [];
    final rows = await _client
        .from('profiles')
        .select('auth_uid,name,handle,avatar')
        .inFilter('auth_uid', ids.toList());
    return rows.map(_personFromRow).toList();
  }

  /// The latest readers to sign up.
  Future<List<DemoContact>> fetchNewestPeople() async {
    final rows = await _client
        .from('profiles')
        .select('auth_uid,name,handle,avatar')
        .not('auth_uid', 'is', null)
        .order('created_at', ascending: false)
        .limit(15);
    return rows.map(_personFromRow).toList();
  }

  /// Signed-up readers whose name or username contains [query].
  Future<List<DemoContact>> searchPeople(String query) async {
    // Only letters, digits and spaces reach the filter.
    final q = query
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} ]', unicode: true), ' ')
        .trim();
    if (q.length < 2) return const [];
    final rows = await _client
        .from('profiles')
        .select('auth_uid,name,handle,avatar')
        .not('auth_uid', 'is', null)
        .or('name.ilike.%$q%,handle.ilike.%$q%')
        .limit(20);
    return rows.map(_personFromRow).toList();
  }

  /// Atomically updates `news_cards` counters (`like`, `unlike`, `view`, `share`).
  Future<void> incrementCardMetric(String cardId, String metric) async {
    await _client.rpc(
      'increment_card_metric',
      params: {'p_card_id': cardId, 'p_metric': metric},
    );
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
      authorId: row['author_id'] as String?,
      editedAt: _parseDate(row['edited_at']),
    );
  }

  /// Emoji -> number of people, from the stored lists of people.
  static Map<String, int> reactionCounts(Object? stored) => {
    if (stored is Map)
      for (final entry in stored.entries)
        if (entry.value case final List<dynamic> people)
          '${entry.key}': people.length,
  };

  static DmMessage dmFromRow(Map<String, dynamic> row, String me) => DmMessage(
    id: row['id'] as String? ?? '',
    fromMe: row['sender'] == me,
    text: row['text'] as String?,
    newsId: row['news_id'] as String?,
    createdAt: _parseDate(row['created_at']),
    reactions: reactionCounts(row['reactions']),
  );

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
    if (row['source_tag'] == 'User Submitted') {
      TranslationService.markWrittenByReader([
        '${row['headline'] ?? ''}',
        '${row['summary'] ?? ''}',
      ]);
    }
    final card = NewsCard(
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
      authorId: row['author_id'] as String?,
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
    for (final stored in (row['card_translations'] as List?) ?? const []) {
      _keepTranslation(card, stored as Map<String, dynamic>);
    }
    return card;
  }
}
