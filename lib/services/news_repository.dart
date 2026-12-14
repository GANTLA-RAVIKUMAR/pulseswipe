// Data-source boundary for news cards.
//
// The UI only depends on this interface:
//   * DemoNewsRepository — built-in seed cards, always available.
//   * SupabaseNewsRepository — reads the `news_cards` table (publishable
//     key client; see supabase_client.dart). The Gemini pipeline writes
//     finished cards into the same table with the secret key server-side.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../demo_data.dart';
import '../models.dart';

abstract class NewsRepository {
  Future<List<NewsCard>> fetchCards();
}

/// Prototype repository: returns the built-in demo cards.
class DemoNewsRepository implements NewsRepository {
  const DemoNewsRepository();

  @override
  Future<List<NewsCard>> fetchCards() async => seedCards;
}

/// Reads published cards from Supabase (`public.news_cards`).
class SupabaseNewsRepository implements NewsRepository {
  SupabaseNewsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<NewsCard>> fetchCards() async {
    final rows = await _client
        .from('news_cards')
        .select()
        .order('v_score', ascending: false);
    return rows.map(_fromRow).toList();
  }

  static int _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  static NewsCard _fromRow(Map<String, dynamic> row) {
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
    );
  }
}
