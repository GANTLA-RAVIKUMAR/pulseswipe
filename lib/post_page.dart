// Citizen journalism studio (PRD section E) — prototype version.
//
// The user writes a headline + summary, picks a category/cover/location,
// and taps Publish. A simulated "AI pre-check" (length rules, banned-word
// and duplicate-headline checks) runs before the card joins the feed with
// a "User Submitted" badge. Real image upload + ML moderation plug in later.

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'feed_page.dart' show categoryColor, categoryIcon;
import 'models.dart';
import 'theme.dart';

class PostNewsPage extends StatefulWidget {
  const PostNewsPage({
    super.key,
    required this.state,
    required this.onPublished,
  });

  final AppState state;

  /// Switches the shell to the Feed tab after a successful publish.
  final VoidCallback onPublished;

  @override
  State<PostNewsPage> createState() => _PostNewsPageState();
}

class _PostNewsPageState extends State<PostNewsPage> {
  final _headlineController = TextEditingController();
  final _summaryController = TextEditingController();
  final _locationController = TextEditingController();
  final _tagsController = TextEditingController();

  NewsCategory _category = NewsCategory.local;
  int _coverIndex = 0;
  bool _submitting = false;
  String? _result;
  String? _headlineError;
  String? _summaryError;

  static const List<List<Color>> _covers = [
    [Color(0xFF3949AB), Color(0xFF7E57C2)],
    [Color(0xFF00897B), Color(0xFF43A047)],
    [Color(0xFFEF6C00), Color(0xFFD81B60)],
    [Color(0xFF1565C0), Color(0xFF00ACC1)],
  ];

  @override
  void dispose() {
    _headlineController.dispose();
    _summaryController.dispose();
    _locationController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  int _wordCount(String text) {
    return text
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .length;
  }

  Future<void> _submit() async {
    final headline = _headlineController.text.trim();
    final summary = _summaryController.text.trim();

    if (headline.isEmpty) {
      setState(
        () => _headlineError = 'Please write a headline (max 10 words).',
      );
      return;
    }
    if (_summaryController.text.trim().isEmpty || _wordCount(summary) < 20) {
      setState(
        () => _summaryError = 'Please write at least 20 words (aim 55–65).',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _result = null;
      _headlineError = null;
      _summaryError = null;
    });

    // Simulated AI pre-check (real ML moderation plugs in here later).
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;

    const bannedWords = ['spam', 'hate speech', 'click here to win'];
    final combined = '$headline $summary'.toLowerCase();
    final isDuplicate = widget.state.cards.any(
      (c) => c.headline.trim().toLowerCase() == headline.toLowerCase(),
    );

    String? rejection;
    if (bannedWords.any(combined.contains)) {
      rejection =
          'AI pre-check: this looks like spam/harmful content. '
          'Please rewrite it neutrally.';
    } else if (isDuplicate) {
      rejection = 'AI pre-check: a card with this exact headline is already in the feed.';
    }

    setState(() => _submitting = false);

    if (rejection != null) {
      setState(() => _result = rejection);
      return;
    }

    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toList();
    if (tags.isEmpty) tags.add(_category.name);

    final card = NewsCard(
      id: 'user-${DateTime.now().microsecondsSinceEpoch}',
      category: _category,
      headline: headline,
      summary: summary,
      sourceTag: 'User Submitted',
      authorHandle: '@you',
      authorName: 'You',
      timeLabel: 'now',
      vScore: 72,
      tags: tags,
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      coverIndex: _coverIndex,
    );

    widget.state.addUserCard(card);
    _headlineController.clear();
    _summaryController.clear();
    _tagsController.clear();
    setState(
      () => _result = 'Published! Your card is in the feed with a “User Submitted” badge (demo AI check passed).',
    );
    widget.onPublished();
  }

  @override
  Widget build(BuildContext context) {
    final summaryWords = _wordCount(_summaryController.text);
    final headlineWords = _wordCount(_headlineController.text);

    return Scaffold(
      appBar: AppBar(title: const Text('Post News')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            color: PulseColors.background,
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Citizen journalism: your post goes through an AI pre-check, '
                'then appears in the feed as “User Submitted”. High-quality '
                'posts earn the Verified Citizen badge over time.',
                style: TextStyle(color: PulseColors.mutedForeground),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Cover image',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Demo covers (photo upload plugs in later):',
            style: TextStyle(color: PulseColors.mutedForeground, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < _covers.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _coverIndex = i),
                    child: Container(
                      height: 64,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: _covers[i],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _coverIndex == i
                              ? PulseColors.accent
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: Icon(categoryIcon(_category), color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _headlineController,
            decoration: InputDecoration(
              labelText: 'Headline (max 10 words)',
              suffixText: '$headlineWords/10',
              errorText: _headlineError,
            ),
            onChanged: (_) => setState(() => _headlineError = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _summaryController,
            minLines: 5,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: 'Summary (aim 55–65 words)',
              alignLabelWithHint: true,
              suffixText: '$summaryWords words',
              errorText: _summaryError,
            ),
            onChanged: (_) => setState(() => _summaryError = null),
          ),
          if (summaryWords > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                summaryWords >= 55 && summaryWords <= 65
                    ? 'Perfect length for a PulseSwipe card.'
                    : 'Cards read best at 55–65 words (you have $summaryWords).',
                style: TextStyle(
                  color: summaryWords >= 55 && summaryWords <= 65
                      ? Colors.green
                      : Colors.deepOrange,
                  fontSize: 12,
                ),
              ),
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<NewsCategory>(
            initialValue: _category,
            decoration: const InputDecoration(
              labelText: 'Category',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final category in realCategories)
                DropdownMenuItem(
                  value: category,
                  child: Row(
                    children: [
                      Icon(
                        categoryIcon(category),
                        color: categoryColor(category),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(category.label),
                    ],
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _category = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _locationController,
            decoration: const InputDecoration(
              labelText: 'Location (important for Local News)',
              hintText: 'e.g. Pune',
              prefixIcon: Icon(Icons.location_on_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tagsController,
            decoration: const InputDecoration(
              labelText: 'Tags (comma separated)',
              hintText: 'pune, traffic, alert',
              prefixIcon: Icon(Icons.tag_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.publish_rounded),
            label: Text(_submitting ? 'AI pre-check running…' : 'Publish news'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          if (_result != null) ...[
            const SizedBox(height: 16),
            Card(
              color: _result!.startsWith('Published')
                  ? const Color(0xFFE8F5E9)
                  : const Color(0xFFFFEBEE),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_result!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
