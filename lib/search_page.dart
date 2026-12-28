// Search news by keyword, topic tag, or @handle.

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'chat_pages.dart' show NewsDetailPage;
import 'feed_page.dart';
import 'localization.dart';
import 'models.dart';

/// Cards whose headline/summary/tags/author match [query]
/// (case-insensitive substring, or exact tag match).
List<NewsCard> searchCards(List<NewsCard> cards, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return cards.where((card) {
    if (card.tags.any((tag) => tag.toLowerCase() == q)) return true;
    final haystack =
        '${card.headline} ${card.summary} ${card.tags.join(' ')} '
                '${card.authorHandle} ${card.authorName} ${card.category.label}'
            .toLowerCase();
    return haystack.contains(q);
  }).toList();
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.state});

  final AppState state;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  AppState get state => widget.state;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<String> _popularTags() {
    final counts = <String, int>{};
    for (final card in state.cards.where(isFeedFresh)) {
      for (final tag in card.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(8).map((e) => e.key).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = searchCards(
      state.cards.where(isFeedFresh).toList(),
      _query,
    );
    final strings = AppStrings(state.language);
    return Scaffold(
      appBar: AppBar(title: Text(strings.searchNews)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: strings.searchLabel,
                hintText: strings.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          if (_query.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in _popularTags())
                      ActionChip(
                        label: Text('#$tag'),
                        onPressed: () {
                          _controller.text = tag;
                          setState(() => _query = tag);
                        },
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _query.trim().isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        strings.searchEmptyHint,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ),
                  )
                : results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        strings.nothingFoundFor(_query.trim()),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: results.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final card = results[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: categoryColor(card.category),
                          child: Icon(
                            categoryIcon(card.category),
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        title: TranslatedText(
                          card.headline,
                          language: state.language,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${card.authorHandle} • ${strings.categoryLabel(card.category)} • '
                          '${card.displayTime} • ${state.viewsFor(card)} ${strings.views}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                NewsDetailPage(state: state, card: card),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
