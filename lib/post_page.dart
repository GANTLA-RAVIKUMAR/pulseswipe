// Citizen journalism studio (PRD section E).
//
// One quiet page: headline, story, photo, category and place, then Post.
// A local rule-based check (length rules, banned-word
// list, and duplicate-headline check) runs first; then the post waits on the
// admin site and joins the feed, marked "User Submitted", once published. When Supabase is configured, the cover
// photo uploads to `news-media` and the card saves to `news_cards`.

import 'package:flutter/material.dart';

import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import 'app_state.dart';
import 'login_page.dart';
import 'services/auth_service.dart';
import 'services/news_repository.dart';
import 'services/supabase_client.dart';
import 'services/username_rules.dart';
import 'feed_page.dart' show ContactAvatar, categoryIcon;
import 'localization.dart';
import 'models.dart';
import 'places.dart';
import 'theme.dart';
import 'welcome_page.dart' show placeLabel, showPlacePicker;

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
  final ImagePicker _picker = ImagePicker();
  Uint8List? _photoBytes;
  String _photoExt = 'jpg';
  String _photoMime = 'image/jpeg';

  NewsCategory _category = NewsCategory.local;
  String? _location;
  bool _submitting = false;
  String? _problem;
  String? _headlineError;
  String? _summaryError;

  static const int _maxPhotoBytes = 5 * 1024 * 1024; // 5 MB (matches DB bucket)

  AppStrings get _strings => AppStrings(widget.state.language);

  @override
  void dispose() {
    _headlineController.dispose();
    _summaryController.dispose();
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
      setState(() => _headlineError = _strings.t('headline_empty'));
      return;
    }
    if (_wordCount(headline) > 10) {
      setState(() => _headlineError = _strings.t('headline_long'));
      return;
    }
    if (summary.isEmpty || _wordCount(summary) < 20) {
      setState(() => _summaryError = _strings.t('story_short'));
      return;
    }

    setState(() {
      _submitting = true;
      _problem = null;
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
        _problem = rejection;
      });
      return;
    }

    final place = _location;
    final state = place == null ? null : stateOf(place);
    final tags = [_category.name, ?state?.toLowerCase()];

    void keepDraft(String problem) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _problem = problem;
      });
    }

    // Upload the picked photo to Supabase Storage when connected.
    String? uploadedUrl;
    if (_photoBytes != null) {
      final client = PulseSupabase.client;
      if (client != null) {
        try {
          final path =
              'posts/${PulseAuth.userId}/${DateTime.now().millisecondsSinceEpoch}.$_photoExt';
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
          keepDraft(_strings.t('photo_failed'));
          return;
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
      location: place,
      // Background for a post without a photo.
      coverIndex: headline.length % 4,
      imageUrl: uploadedUrl,
      localImageBytes: _photoBytes,
    );

    final client = PulseSupabase.client;
    if (client == null) {
      widget.state.addUserCard(draft);
    } else {
      try {
        await SupabaseNewsRepository(client)
            .submitPost(card: draft, state: state);
      } catch (e) {
        debugPrint('Post failed: $e');
        keepDraft(
          _strings.t(
            '$e'.contains('daily limit') ? 'post_limit' : 'post_failed',
          ),
        );
        return;
      }
    }
    _headlineController.clear();
    _summaryController.clear();
    _photoBytes = null;
    _location = null;
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(_strings.t('post_done'))));
    widget.onPublished();
  }

  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (final (source, icon, key) in const [
              (ImageSource.camera, Icons.photo_camera_outlined, 'take_photo'),
              (
                ImageSource.gallery,
                Icons.photo_library_outlined,
                'choose_photo',
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(
                  _strings.t(key),
                  style: Theme.of(sheetContext).textTheme.bodyLarge,
                ),
                onTap: () => Navigator.of(sheetContext).pop(source),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source != null && mounted) await _pickPhoto(source);
  }

  Future<void> _pickLocation() async {
    final place = await showPlacePicker(
      context,
      strings: _strings,
      current: _location,
      // News also comes from villages that are not in the list.
      allowOther: true,
    );
    if (place == null || !mounted) return;
    setState(() => _location = place == allIndia ? null : place);
  }

  /// Text straight on the page, without a box around it.
  InputDecoration _plain(String hint, TextStyle style, String? error) =>
      InputDecoration(
        hintText: hint,
        hintStyle: style.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        errorText: error,
        errorMaxLines: 3,
        filled: false,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => PulseAuth.isAvailable && !PulseAuth.isSignedIn
        ? Scaffold(
            appBar: AppBar(title: Text(_strings.postNewsTitle)),
            body: SignInPrompt(
              icon: Icons.edit_note_rounded,
              title: _strings.t('signin_post'),
              text: _strings.t('post_note'),
              language: widget.state.language,
            ),
          )
        : _composer(context),
  );

  Widget _composer(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sub = scheme.onSurfaceVariant;
    final strings = _strings;
    final latin = strings.code == 'en';
    final headlineStyle = theme.textTheme.headlineMedium!.copyWith(
      fontSize: 24,
      height: latin ? 1.25 : 1.45,
      letterSpacing: latin ? null : 0,
    );
    final storyStyle = theme.textTheme.bodyLarge!.copyWith(
      fontSize: 16,
      height: 1.5,
    );
    final words = _wordCount(_summaryController.text);
    final place = _location;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.postNewsTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size(72, 36),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: const StadiumBorder(),
              ),
              child: _submitting
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(strings.navPost),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              if (_problem != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PulseColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_problem!, style: theme.textTheme.bodyMedium),
                ),
              Row(
                children: [
                  ContactAvatar(
                    name: widget.state.currentName,
                    handle: widget.state.currentHandle,
                    colorSeed: widget.state.currentHandle.length,
                    radius: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.state.currentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _headlineController,
                style: headlineStyle,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.sentences,
                decoration: _plain(
                  strings.t('headline_hint'),
                  headlineStyle,
                  _headlineError,
                ),
                onChanged: (_) => setState(() => _headlineError = null),
              ),
              TextField(
                controller: _summaryController,
                style: storyStyle,
                minLines: 5,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: _plain(
                  strings.t('story_hint'),
                  storyStyle,
                  _summaryError,
                ),
                onChanged: (_) => setState(() => _summaryError = null),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: (words / 60).clamp(0.0, 1.0),
                        minHeight: 3,
                        color: words > 65
                            ? PulseColors.primary
                            : scheme.onSurface,
                        backgroundColor: scheme.outline,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('$words / 60', style: theme.textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 20),
              if (_photoBytes == null)
                Material(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _addPhoto,
                    child: SizedBox(
                      height: 112,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 26,
                            color: scheme.onSurface,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            strings.t('add_photo'),
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GestureDetector(
                          onTap: _addPhoto,
                          child: Image.memory(_photoBytes!, fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: IconButton(
                            tooltip: 'Remove photo',
                            onPressed: () => setState(() => _photoBytes = null),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0x99000000),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // Jobs come only from the newsroom, which checks their links.
                  for (final category in realCategories.where(
                    (c) => c != NewsCategory.jobs,
                  ))
                    ChoiceChip(
                      avatar: Icon(
                        categoryIcon(category),
                        size: 16,
                        color: category == _category
                            ? scheme.surface
                            : scheme.onSurface,
                      ),
                      label: Text(strings.categoryLabel(category)),
                      labelStyle: theme.textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w500,
                        color: category == _category
                            ? scheme.surface
                            : scheme.onSurface,
                      ),
                      showCheckmark: false,
                      selectedColor: scheme.onSurface,
                      selected: category == _category,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: theme.dividerColor),
              ListTile(
                contentPadding: EdgeInsets.zero,
                horizontalTitleGap: 10,
                leading: Icon(
                  Icons.location_on_outlined,
                  color: scheme.onSurface,
                ),
                title: Text(
                  place == null
                      ? strings.t('add_location')
                      : placeLabel(place, strings),
                  style: theme.textTheme.bodyLarge,
                ),
                trailing: place == null
                    ? Icon(Icons.chevron_right_rounded, color: sub)
                    : IconButton(
                        tooltip: 'Remove location',
                        onPressed: () => setState(() => _location = null),
                        icon: Icon(Icons.close_rounded, size: 20, color: sub),
                      ),
                onTap: _pickLocation,
              ),
              Divider(height: 1, color: theme.dividerColor),
              const SizedBox(height: 14),
              Text(strings.t('post_note'), style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
