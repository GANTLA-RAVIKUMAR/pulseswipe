// Citizen journalism studio (PRD section E).
//
// The user writes a headline + summary, picks a category/cover/location,
// and taps Publish. A local rule-based check (length rules, banned-word
// list, and duplicate-headline check) runs before the card joins the feed
// with a "User Submitted" badge. When Supabase is configured, the cover
// photo uploads to `news-media` and the card saves to `news_cards`.

import 'package:flutter/material.dart';

import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import 'app_state.dart';
import 'services/news_repository.dart';
import 'services/supabase_client.dart';
import 'services/username_rules.dart';
import 'feed_page.dart' show categoryColor, categoryIcon;
import 'localization.dart';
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
  final ImagePicker _picker = ImagePicker();
  Uint8List? _photoBytes;
  String _photoExt = 'jpg';
  String _photoMime = 'image/jpeg';

  NewsCategory _category = NewsCategory.local;
  int _coverIndex = 0;
  bool _submitting = false;
  String? _result;
  String? _headlineError;
  String? _summaryError;

  static const int _maxPhotoBytes = 5 * 1024 * 1024; // 5 MB (matches DB bucket)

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

  (String, String) _detectImageType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return ('png', 'image/png');
    if (lower.endsWith('.webp')) return ('webp', 'image/webp');
    if (lower.endsWith('.gif')) return ('gif', 'image/gif');
    return ('jpg', 'image/jpeg');
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1280,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Photo is too large (max 5 MB). Please choose a smaller image.',
              ),
            ),
          );
        }
        return;
      }
      final (ext, mime) = _detectImageType(picked.name);
      setState(() {
        _photoBytes = bytes;
        _photoExt = ext;
        _photoMime = mime;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the photo picker')),
        );
      }
    }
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
    if (_wordCount(headline) > 10) {
      setState(
        () => _headlineError = 'Keep the headline to 10 words or fewer.',
      );
      return;
    }
    if (summary.isEmpty || _wordCount(summary) < 20) {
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

    // Local rule check (length, banned phrases, vulgar words, duplicate headline).
    const bannedPhrases = ['spam', 'hate speech', 'click here to win'];
    final combined = '$headline $summary'.toLowerCase();
    final tokens = combined
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty)
        .toSet();
    final hasVulgar = vulgarUsernameWords.any(
      (w) => w.length >= 4 && tokens.contains(w),
    );
    final isDuplicate = widget.state.cards.any(
      (c) => c.headline.trim().toLowerCase() == headline.toLowerCase(),
    );

    String? rejection;
    if (bannedPhrases.any(combined.contains) || hasVulgar) {
      rejection =
          'Rule check: this looks like spam or abusive content. '
          'Please rewrite it neutrally.';
    } else if (isDuplicate) {
      rejection =
          'Rule check: a card with this exact headline is already in the feed.';
    }

    if (rejection != null) {
      setState(() {
        _submitting = false;
        _result = rejection;
      });
      return;
    }

    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toList();
    if (tags.isEmpty) tags.add(_category.name);

    // Upload the picked photo to Supabase Storage when connected.
    String? uploadedUrl;
    var photoUploadFailed = false;
    if (_photoBytes != null) {
      final client = PulseSupabase.client;
      if (client != null) {
        try {
          final path =
              'posts/${DateTime.now().millisecondsSinceEpoch}.$_photoExt';
          await client.storage
              .from('news-media')
              .uploadBinary(
                path,
                _photoBytes!,
                fileOptions: FileOptions(
                  contentType: _photoMime,
                  cacheControl: '31536000',
                ),
              );
          uploadedUrl = client.storage.from('news-media').getPublicUrl(path);
        } catch (e) {
          debugPrint('Cover photo upload failed: $e');
          uploadedUrl = null;
          photoUploadFailed = true;
        }
      }
    }

    final now = DateTime.now().toUtc();
    final draft = NewsCard(
      id: 'user-${now.microsecondsSinceEpoch}',
      category: _category,
      headline: headline,
      summary: summary,
      sourceTag: 'User Submitted',
      authorHandle: widget.state.currentHandle,
      authorName: widget.state.currentName,
      timeLabel: 'now',
      createdAt: now,
      vScore: 72,
      tags: tags,
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      coverIndex: _coverIndex,
      imageUrl: uploadedUrl,
      localImageBytes: _photoBytes,
    );

    var savedRemote = false;
    var card = draft;
    final client = PulseSupabase.client;
    if (client != null) {
      try {
        final persisted = await SupabaseNewsRepository(client)
            .insertCitizenCard(draft);
        card = persisted.copyWith(createdAt: persisted.createdAt ?? now);
        savedRemote = true;
      } catch (e) {
        debugPrint('Citizen post insert failed, keeping locally: $e');
      }
    }

    widget.state.addUserCard(card);
    _headlineController.clear();
    _summaryController.clear();
    _tagsController.clear();
    _photoBytes = null;
    if (!mounted) return;
    final message = savedRemote
        ? (photoUploadFailed
              ? 'Published live, but your cover photo could not be uploaded (using gradient fallback).'
              : 'Published live! Your card is saved to the feed with a “User Submitted” badge.')
        : 'Published locally (offline/demo mode) with a “User Submitted” badge.';
    setState(() {
      _submitting = false;
      _result = message;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    widget.onPublished();
  }

  @override
  Widget build(BuildContext context) {
    final summaryWords = _wordCount(_summaryController.text);
    final headlineWords = _wordCount(_headlineController.text);
    final theme = Theme.of(context);
    final sub = theme.textTheme.bodySmall?.color ?? PulseColors.mutedForeground;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings(widget.state.language).postNewsTitle),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Text(
                  'Citizen journalism: your post goes through a local rule check '
                  '(length, banned words, and duplicate headlines), then appears '
                  'in the feed as “User Submitted”.',
                  style: TextStyle(color: sub),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Cover image',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (_photoBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    _photoBytes!,
                    height: 160,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                )
              else
                Container(
                  height: 96,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: _covers[_coverIndex]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    categoryIcon(_category),
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_rounded),
                      label: const Text('Take photo'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('Choose photo'),
                    ),
                  ),
                  if (_photoBytes != null)
                    IconButton(
                      tooltip: 'Remove photo',
                      onPressed: () => setState(() => _photoBytes = null),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Or pick a gradient cover:',
                style: TextStyle(color: sub, fontSize: 12),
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
                          child: Icon(
                            categoryIcon(_category),
                            color: Colors.white,
                          ),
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
                        ? 'Perfect length for an Instanews card.'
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
                  // Jobs come only from the newsroom, which checks their links.
                  for (final category in realCategories.where(
                    (c) => c != NewsCategory.jobs,
                  ))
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
                label: Text(
                  _submitting
                      ? 'Checking & publishing…'
                      : AppStrings(widget.state.language).postNewsTitle,
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              if (_result != null) ...[
                const SizedBox(height: 16),
                Builder(
                  builder: (context) {
                    final ok = _result!.startsWith('Published');
                    final tint = ok ? Colors.green : PulseColors.primary;
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: tint.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        _result!,
                        style: TextStyle(
                          color: theme.textTheme.bodyLarge?.color,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
