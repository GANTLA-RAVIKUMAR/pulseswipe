// Feed: the vertical swipe deck (PRD section A) + weighted re-ranking.
//
// Gestures: swipe up/down = next/previous card (PageView),
// sideways = the other main pages (main.dart), Read source = source page.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'avatars.dart';
import 'app_state.dart';
import 'card_photo.dart';
import 'services/analytics_service.dart';
import 'services/auth_service.dart';
import 'services/news_repository.dart';
import 'services/supabase_client.dart';
import 'job_card.dart';
import 'localization.dart';
import 'models.dart';
import 'moderation.dart';
import 'recommendation.dart';
import 'story_flip.dart';
import 'theme.dart';
import 'user_profile_page.dart';

// ---------------------------------------------------------------------------
// Category visuals
// ---------------------------------------------------------------------------

Color categoryColor(NewsCategory category) => switch (category) {
  NewsCategory.local => Colors.deepOrange,
  NewsCategory.stock => Colors.green,
  NewsCategory.sports => Colors.blue,
  NewsCategory.movies => Colors.purple,
  NewsCategory.tech => PulseColors.accent,
  NewsCategory.jobs => Colors.teal,
  NewsCategory.following => Colors.pink,
  NewsCategory.all => Colors.grey,
};

IconData categoryIcon(NewsCategory category) => switch (category) {
  NewsCategory.local => Icons.location_on_rounded,
  NewsCategory.stock => Icons.show_chart_rounded,
  NewsCategory.sports => Icons.sports_cricket_rounded,
  NewsCategory.movies => Icons.movie_rounded,
  NewsCategory.tech => Icons.smartphone_rounded,
  NewsCategory.jobs => Icons.work_rounded,
  NewsCategory.following => Icons.people_rounded,
  NewsCategory.all => Icons.newspaper_rounded,
};

IconData sourceTagIcon(String sourceTag) {
  if (sourceTag.contains('X')) return Icons.bolt_rounded;
  if (sourceTag.contains('Instagram')) return Icons.photo_camera_rounded;
  if (sourceTag.contains('Verified')) return Icons.verified_rounded;
  if (sourceTag.contains('User')) return Icons.person_rounded;
  return Icons.auto_awesome_rounded; // AI Digest etc.
}

String formatCount(int value) {
  if (value >= 1000) {
    final k = value / 1000;
    return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
  }
  return '$value';
}

/// Round profile picture; initials for those who have none.
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.name,
    required this.handle,
    required this.colorSeed,
    this.radius = 22,
  });

  final String name;

  /// Whose picture to show, with the leading '@'.
  final String handle;
  final int colorSeed;
  final double radius;

  static const List<Color> palette = [
    PulseColors.accent,
    Colors.teal,
    Colors.deepOrange,
    Colors.pink,
    Colors.purple,
    Colors.blue,
    Colors.green,
    Colors.brown,
  ];

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final letters = CircleAvatar(
      radius: radius,
      backgroundColor: palette[colorSeed.abs() % palette.length],
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.8,
        ),
      ),
    );
    return ListenableBuilder(
      listenable: Avatars.instance,
      builder: (context, _) => AvatarPicture(
        avatar: Avatars.instance.of(handle),
        radius: radius,
        fallback: letters,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One news card (full-screen in feed, reused in chat detail view)
// ---------------------------------------------------------------------------

/// Follow / Following for a publisher; nothing on the reader's own stories.
class FollowButton extends StatelessWidget {
  const FollowButton({super.key, required this.state, required this.handle});

  final AppState state;
  final String handle;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        if (handle == state.currentHandle) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final following = state.isFollowingHandle(handle);
        final strings = AppStrings(state.language);
        return OutlinedButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            state.toggleFollowHandle(handle);
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: following
                ? scheme.onSurfaceVariant
                : scheme.surface,
            backgroundColor: following ? null : scheme.onSurface,
            side: BorderSide(
              color: following ? scheme.outline : scheme.onSurface,
            ),
            minimumSize: const Size(0, 30),
            maximumSize: const Size(110, 40),
            // The row is 40 high; the whole height takes the tap.
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: const VisualDensity(vertical: -2),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: const StadiumBorder(),
          ),
          child: Text(
            following
                ? strings.categoryLabel(NewsCategory.following)
                : strings.t('follow'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5),
          ),
        );
      },
    );
  }
}

/// Fades [child] away, and makes it untouchable, while only the photo shows.
class _HiddenForPhoto extends StatelessWidget {
  const _HiddenForPhoto({required this.photoOnly, required this.child});

  final ValueListenable<bool> photoOnly;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: photoOnly,
    child: child,
    builder: (context, hidden, child) => IgnorePointer(
      ignoring: hidden,
      child: AnimatedOpacity(
        opacity: hidden ? 0 : 1,
        duration: const Duration(milliseconds: 150),
        child: child,
      ),
    ),
  );
}

class NewsCardView extends StatelessWidget {
  const NewsCardView({
    super.key,
    required this.card,
    required this.state,
    required this.photoOnly,
    this.showActions = true,
  });

  final NewsCard card;
  final AppState state;
  final bool showActions;

  /// A tap on the photo switches this: everything on top of it hides, so the
  /// photo can be seen clearly, and the next tap brings it back.
  final ValueNotifier<bool> photoOnly;

  // Editorial duotone covers from the PulseSwipe palette
  // (breaking red / link blue / ink) — Swiss, minimal, geometric.
  static const List<List<Color>> _gradients = [
    [Color(0xFFDC2626), Color(0xFF450A0A)],
    [Color(0xFF1E40AF), Color(0xFF172554)],
    [Color(0xFF991B1B), Color(0xFF450A0A)],
    [Color(0xFF1E3A8A), Color(0xFF450A0A)],
  ];

  Widget _railAction(
    BuildContext context, {
    required IconData icon,
    required String semanticLabel,
    required Color iconColor,
    required VoidCallback onPressed,
    String? underLabel,
    Color labelColor = Colors.white,
    bool active = false,
    double size = 44,
  }) {
    final onArtwork = labelColor == Colors.white;
    final iconWidget = Icon(icon, size: size * 0.62, color: iconColor);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size + 16,
          height: size + 4 + (underLabel != null ? 20 : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey('$semanticLabel-$active-${icon.codePoint}'),
                tween: Tween(begin: active ? 0.55 : 1.0, end: 1.0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                // Bare icon (no circle) with a soft blurred shadow
                // copy for legibility over photos/gradients.
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (onArtwork)
                        Transform.translate(
                          offset: const Offset(0, 1.5),
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(
                              sigmaX: 3,
                              sigmaY: 3,
                            ),
                            child: Icon(
                              icon,
                              size: size * 0.52,
                              color: Colors.black.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                      ExcludeSemantics(child: iconWidget),
                    ],
                  ),
                ),
              ),
              if (underLabel != null) ...[
                const SizedBox(height: 2),
                Text(
                  underLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    shadows: onArtwork
                        ? [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 4,
                            ),
                          ]
                        : null,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Small label on the photo, readable on bright and dark pictures.
  Widget _photoNote(IconData icon, String text) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0x8C000000),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  /// Compact horizontal action bar for short screens, where the
  /// vertical rail cannot fit without overflowing (see widget tests
  /// at 320x568 and landscape).
  Widget _miniDock(BuildContext context, NewsCard current) {
    final scheme = Theme.of(context).colorScheme;
    final ink = scheme.onSurface;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _railAction(
              context,
              icon: state.isLiked(current.id)
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              semanticLabel: 'Like, ${formatCount(current.likeCount)} likes',
              underLabel: '${current.likeCount}',
              labelColor: ink,
              iconColor: state.isLiked(current.id) ? PulseColors.primary : ink,
              active: state.isLiked(current.id),
              size: 44,
              onPressed: () => state.toggleLike(current),
            ),
            _railAction(
              context,
              icon: Icons.mode_comment_outlined,
              semanticLabel:
                  'Comment, ${formatCount(current.commentCount)} comments',
              underLabel: '${current.commentCount}',
              labelColor: ink,
              iconColor: ink,
              size: 44,
              onPressed: () => showCommentsSheet(context, state, current),
            ),
            _railAction(
              context,
              icon: state.isSaved(current.id)
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              semanticLabel: 'Save',
              underLabel: AppStrings(state.language).saveAction,
              labelColor: ink,
              iconColor: ink,
              active: state.isSaved(current.id),
              size: 44,
              onPressed: () => state.toggleSave(current),
            ),
            _railAction(
              context,
              icon: Icons.send_rounded,
              semanticLabel: 'Share news card',
              underLabel: '${current.shareCount}',
              labelColor: ink,
              iconColor: ink,
              size: 48,
              onPressed: () => showShareSheet(context, state, current),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Always render the freshest copy of the card (counts change on tap).
    final current = state.cardById(card.id) ?? card;
    final gradient = _gradients[current.coverIndex.abs() % _gradients.length];
    // Cover for stories without a usable photo.
    final categoryCover = Center(
      child: Icon(
        categoryIcon(current.category),
        size: 72,
        color: Colors.white.withValues(alpha: 0.55),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 800.0;
        // Tall screens: vertical rail over the cover. Short screens:
        // compact horizontal dock (the rail would overflow there).
        final useRail = totalH >= 640;
        // The whole story fits without scrolling: the cover gives way down
        // to 320px (what the action rail needs), then the text shrinks.
        // Job facts matter more than the photo on short screens.
        final job = current.job;
        final maxTextHeight = useRail
            ? totalH - 320
            : totalH * (job == null ? 0.55 : 0.68);
        return GestureDetector(
          onLongPress: () => showPostMenu(context, state, current),
          child: Column(
            children: [
              // ---- Visual (smaller share: text gets more room) -------------
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: gradient,
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Stack(
                    children: [
                      if (current.localImageBytes != null)
                        Positioned.fill(
                          child: Image.memory(
                            current.localImageBytes!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const SizedBox.shrink(),
                          ),
                        )
                      else if ((current.imageUrl ?? '').isNotEmpty)
                        Positioned.fill(
                          child: CardPhoto(
                            url: current.imageUrl!,
                            fallback: categoryCover,
                          ),
                        )
                      else
                        Positioned.fill(child: categoryCover),
                      Positioned.fill(
                        child: GestureDetector(
                          key: const ValueKey('photo-tap'),
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: () => photoOnly.value = !photoOnly.value,
                        ),
                      ),
                      // Clean cover: no decorative circles.
                      // No category/source banners — only a minimal
                      // location label (see below), so photos stay clean.
                      // Notes on the photo's lower left, beside the rail.
                      Positioned(
                        left: 12,
                        right: showActions && useRail ? 84 : 12,
                        bottom: 12,
                        child: _HiddenForPhoto(
                          photoOnly: photoOnly,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              if (current.sharedByHandle != null)
                                _photoNote(
                                  Icons.person_add_rounded,
                                  'Shared by ${current.sharedByHandle}',
                                ),
                              if (current.location != null)
                                _photoNote(
                                  Icons.location_on_rounded,
                                  current.location!,
                                ),
                            ],
                          ),
                        ),
                      ),
                      // Shade behind the rail for bright photos.
                      if (showActions && useRail)
                        Positioned(
                          top: 0,
                          right: 0,
                          bottom: 0,
                          width: 110,
                          child: _HiddenForPhoto(
                            photoOnly: photoOnly,
                            child: const IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0x00000000),
                                      Color(0x73000000),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (showActions && useRail)
                        Positioned(
                          // Reserve the top-bar zone (menu/title/refresh) so
                          // the rail's top button never slides under it.
                          top: 60,
                          // Centred 36 from the edge, like the refresh button.
                          right: 2,
                          width: 68,
                          bottom: 12,
                          child: _HiddenForPhoto(
                            photoOnly: photoOnly,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final h = constraints.maxHeight.isFinite
                                    ? constraints.maxHeight
                                    : 400.0;
                                final (size, gap) = switch (h) {
                                  >= 324 => (48.0, 10.0),
                                  >= 308 => (44.0, 10.0),
                                  >= 278 => (40.0, 6.0),
                                  _ => (36.0, 1.0),
                                };
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    _railAction(
                                      context,
                                      icon: state.isLiked(current.id)
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      semanticLabel:
                                          'Like, ${formatCount(current.likeCount)} likes',
                                      underLabel: '${current.likeCount}',
                                      iconColor: state.isLiked(current.id)
                                          ? PulseColors.primary
                                          : Colors.white,
                                      active: state.isLiked(current.id),
                                      size: size,
                                      onPressed: () =>
                                          state.toggleLike(current),
                                    ),
                                    SizedBox(height: gap),
                                    _railAction(
                                      context,
                                      icon: Icons.mode_comment_outlined,
                                      semanticLabel:
                                          'Comment, ${formatCount(current.commentCount)} comments',
                                      underLabel: '${current.commentCount}',
                                      iconColor: Colors.white,
                                      size: size,
                                      onPressed: () => showCommentsSheet(
                                        context,
                                        state,
                                        current,
                                      ),
                                    ),
                                    SizedBox(height: gap),
                                    _railAction(
                                      context,
                                      icon: state.isSaved(current.id)
                                          ? Icons.bookmark_rounded
                                          : Icons.bookmark_border_rounded,
                                      semanticLabel: 'Save',
                                      underLabel: AppStrings(state.language)
                                          .saveAction,
                                      iconColor: Colors.white,
                                      active: state.isSaved(current.id),
                                      size: size,
                                      onPressed: () {
                                        final wasSaved = state.isSaved(
                                          current.id,
                                        );
                                        state.toggleSave(current);
                                        if (wasSaved) {
                                          ScaffoldMessenger.of(context)
                                            ..hideCurrentSnackBar()
                                            ..showSnackBar(
                                              SnackBar(
                                                persist: false,
                                                content: const Text(
                                                  'Removed from Saved',
                                                ),
                                                action: SnackBarAction(
                                                  label: 'Undo',
                                                  onPressed: () =>
                                                      state.toggleSave(current),
                                                ),
                                              ),
                                            );
                                        }
                                      },
                                    ),
                                    SizedBox(height: gap),
                                    _railAction(
                                      context,
                                      icon: Icons.send_rounded,
                                      semanticLabel: 'Share news card',
                                      underLabel: '${current.shareCount}',
                                      iconColor: Colors.white,
                                      size: size + 4,
                                      onPressed: () => showShareSheet(
                                        context,
                                        state,
                                        current,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // ---- Headline + summary ----------------------------------------
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.surface,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 40,
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: InkWell(
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => UserProfilePage(
                                          handle: current.authorHandle,
                                          state: state,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ContactAvatar(
                                          name: current.authorName,
                                          handle: current.authorHandle,
                                          colorSeed: current.coverIndex + 2,
                                          radius: 16,
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            current.authorName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 14,
                                              color: Theme.of(context)
                                                  .textTheme
                                                  .bodyLarge!
                                                  .color,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                FollowButton(
                                  state: state,
                                  handle: current.authorHandle,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            current.displayTime,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .color,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    // Heights: padding, author row, gaps and the button below.
                    if (job != null)
                      JobDetails(
                        card: current,
                        job: job,
                        language: state.language,
                        maxHeight: maxTextHeight - 20 - 40 - 4 - 10 - 48,
                      )
                    else
                      _StoryText(
                        card: current,
                        language: state.language,
                        maxHeight: maxTextHeight - 20 - 40 - 4 - 10 - 40,
                        comfortable: useRail
                            ? totalH - 352 - 20 - 40 - 4 - 10 - 40
                            : 0,
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (job != null) ...[
                          Flexible(
                            child: ApplyButton(
                              job: job,
                              language: state.language,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SourcePage(
                                card: current,
                                language: state.language,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: Text(AppStrings(state.language).readSource),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface,
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.outline,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!useRail && showActions) _miniDock(context, current),
            ],
          ),
        );
      },
    );
  }
}

/// Headline and summary, complete on one screen. Picks the largest text size
/// at which everything fits; only if even the smallest does not (rare), the
/// summary ends in an ellipsis and "Read source" shows the rest.
class _StoryText extends StatelessWidget {
  const _StoryText({
    required this.card,
    required this.language,
    required this.maxHeight,
    required this.comfortable,
  });

  final NewsCard card;
  final String language;

  /// Most room the text may take, with the cover at its smallest.
  final double maxHeight;

  /// Room that leaves the cover its normal size; larger text sizes must fit
  /// in this before the cover gives way.
  final double comfortable;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final latin = languageCodeForDisplay(language) == 'en';
    // Marks above and below Indian letters need taller lines.
    final headlineBase = theme.headlineMedium!.copyWith(
      height: latin ? 1.25 : 1.4,
      letterSpacing: latin ? null : 0,
    );
    final summaryBase = theme.bodyLarge!.copyWith(height: latin ? 1.45 : 1.5);

    return TranslatedBuilder(
      texts: [card.headline, card.summary],
      language: language,
      builder: (context, texts) => LayoutBuilder(
        builder: (context, constraints) {
          TextPainter measure(String text, TextStyle style, {int? maxLines}) =>
              TextPainter(
                text: TextSpan(text: text, style: style),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: maxLines,
                ellipsis: maxLines == null ? null : '\u2026',
              )..layout(maxWidth: constraints.maxWidth);

          late TextStyle headline;
          late TextStyle summary;
          var summaryRoom = maxHeight;
          var fits = false;
          for (final (headlineSize, summarySize, room) in [
            (22.0, 15.5, comfortable),
            (21.0, 15.0, comfortable),
            (20.0, 14.5, comfortable),
            (20.0, 14.5, maxHeight),
            (19.0, 14.0, maxHeight),
            (18.0, 13.5, maxHeight),
            (17.0, 13.0, maxHeight),
          ]) {
            headline = headlineBase.copyWith(fontSize: headlineSize);
            summary = summaryBase.copyWith(fontSize: summarySize);
            final head = measure(texts[0], headline, maxLines: 3);
            final body = measure(texts[1], summary);
            summaryRoom = maxHeight - head.height - _gap;
            fits = head.height + _gap + body.height <= room;
            head.dispose();
            body.dispose();
            if (fits) break;
          }
          final line = scaler.scale(summary.fontSize!) * summary.height!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                texts[0],
                style: headline,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: _gap),
              Text(
                texts[1],
                style: summary,
                maxLines: fits ? null : math.max(1, summaryRoom ~/ line),
                overflow: fits ? null : TextOverflow.ellipsis,
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Feed page
// ---------------------------------------------------------------------------

class FeedPage extends StatefulWidget {
  const FeedPage({
    super.key,
    required this.state,
    this.drawerScaffoldKey,
    this.filter = NewsCategory.all,
    this.filterRequest = 0,
    this.onFilterChanged,
  });

  final AppState state;

  /// Root scaffold key (drawer lives there so the scrim also dims the
  /// bottom navigation bar). Falls back to the feed's own scaffold.
  final GlobalKey<ScaffoldState>? drawerScaffoldKey;

  /// Category chosen in the drawer; applied when [filterRequest] changes.
  final NewsCategory filter;
  final int filterRequest;

  /// Notified whenever the feed filter changes (drawer highlight sync).
  final ValueChanged<NewsCategory>? onFilterChanged;

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final StoryFlipController _deck = StoryFlipController();
  final FocusNode _feedFocusNode = FocusNode(debugLabel: 'feed-deck');

  NewsCategory _filter = NewsCategory.all;
  List<NewsCard> _display = [];
  int _knownCardCount = -1;
  late int _knownRanking = state.rankingVersion;
  int _currentPage = 0;

  /// Stays as the reader left it from story to story.
  final ValueNotifier<bool> _photoOnly = ValueNotifier(false);
  int _furthestPage = 0;
  int _heartBurstKey = 0;
  int _heartBurstIndex = -1;
  bool _isRefreshing = false;
  String? _fetchError;
  RealtimeChannel? _realtimeChannel;
  Timer? _pollTimer;
  Timer? _insertDebounce;

  GlobalKey<ScaffoldState> get _drawerKey =>
      widget.drawerScaffoldKey ?? _scaffoldKey;

  AppState get state => widget.state;

  @override
  void didUpdateWidget(FeedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filterRequest == widget.filterRequest) return;
    _filter = widget.filter;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh(jumpToFirst: true);
    });
  }

  double _wheelAccum = 0;
  DateTime _wheelLastEvent = DateTime(0);
  DateTime _wheelLastTurn = DateTime(0);

  /// One wheel notch turns one page.
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (event) => _handleWheel((event as PointerScrollEvent).scrollDelta.dy),
    );
  }

  void _handleWheel(double delta) {
    final now = DateTime.now();
    final paused =
        now.difference(_wheelLastEvent) > const Duration(milliseconds: 150);
    _wheelLastEvent = now;
    if (paused) {
      _wheelAccum = 0;
    } else if (now.difference(_wheelLastTurn) <
        const Duration(milliseconds: 700)) {
      return; // Trackpad inertia from the previous turn.
    }
    _wheelAccum += delta;
    if (_wheelAccum.abs() < 40) return;
    _stepPage(_wheelAccum > 0 ? 1 : -1);
    _wheelAccum = 0;
    _wheelLastTurn = now;
  }

  @override
  void dispose() {
    _photoOnly.dispose();
    _pollTimer?.cancel();
    state.upcomingCards = null;
    _insertDebounce?.cancel();
    final client = PulseSupabase.client;
    final channel = _realtimeChannel;
    if (client != null && channel != null) {
      unawaited(client.removeChannel(channel));
    }
    _feedFocusNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    state.upcomingCards = () => _display.skip(_currentPage);
    _refresh();
    _subscribeRealtime();
    if (PulseSupabase.client != null) {
      _pollTimer = Timer.periodic(
        const Duration(minutes: 5),
        (_) => unawaited(_onRemoteChange(silent: true)),
      );
    }
  }

  /// Refresh tap: fetch real new cards and live counts from Supabase.
  /// If nothing new arrived, still re-rank in place with honest feedback.
  Future<void> _attemptRefresh() async {
    if (_isRefreshing) return;
    final messenger = ScaffoldMessenger.of(context);
    var hasFresh = false;
    var failed = false;
    final client = PulseSupabase.client;
    setState(() {
      _isRefreshing = true;
      _fetchError = null;
    });
    if (client != null) {
      try {
        final page = await SupabaseNewsRepository(
          client,
        ).fetchPage(limit: SupabaseNewsRepository.defaultPageSize, offset: 0);
        final existingIds = state.cards.map((c) => c.id).toSet();
        hasFresh = page.items.any((c) => !existingIds.contains(c.id));
        if (page.items.isNotEmpty) {
          state.setCards(page.items);
          state.configurePagination(
            hasMore: page.hasMore,
            nextOffset: page.nextOffset,
          );
        }
      } catch (e) {
        debugPrint('Feed refresh failed: $e');
        failed = true;
        hasFresh = false;
      }
    }
    _refresh(jumpToFirst: true);
    if (!mounted) return;
    setState(() {
      _isRefreshing = false;
      _fetchError = failed
          ? 'Could not refresh feed. Showing cached stories.'
          : null;
    });
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        content: Text(
          failed
              ? 'Refresh failed — showing cached stories'
              : (hasFresh ? 'Latest news updated' : 'Feed is up to date'),
        ),
        action: failed
            ? SnackBarAction(
                label: 'Retry',
                onPressed: () => unawaited(_attemptRefresh()),
              )
            : null,
      ),
    );
  }

  Future<void> _loadMoreIfNeeded(int index) async {
    final client = PulseSupabase.client;
    if (client == null || !state.hasMoreRemote || state.isLoadingMore) return;
    if (index < _display.length - 3) return;
    state.setLoadingMore(true);
    try {
      final page = await SupabaseNewsRepository(client).fetchPage(
        limit: SupabaseNewsRepository.defaultPageSize,
        offset: state.nextRemoteOffset,
      );
      state.appendCards(
        page.items,
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
      );
      _refresh();
    } catch (e) {
      debugPrint('Pagination fetch failed: $e');
      if (mounted) {
        setState(() => _fetchError = 'Could not load more stories.');
      }
    } finally {
      state.setLoadingMore(false);
    }
  }

  void _stepPage(int delta) => _deck.flipTo(_deck.target + delta);

  void _toggleLikeCurrent() {
    if (_currentPage < 0 || _currentPage >= _display.length) return;
    state.toggleLike(_display[_currentPage]);
  }

  void _toggleSaveCurrent() {
    if (_currentPage < 0 || _currentPage >= _display.length) return;
    state.toggleSave(_display[_currentPage]);
  }

  void _subscribeRealtime() {
    final client = PulseSupabase.client;
    if (client == null) return;
    try {
      _realtimeChannel = client
          .channel('news_cards_feed')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'news_cards',
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                final deletedId = payload.oldRecord['id'] as String?;
                if (deletedId != null && deletedId.isNotEmpty) {
                  state.removeCardById(deletedId);
                  _refresh();
                }
                return;
              }
              if (payload.eventType == PostgresChangeEvent.update) {
                // Mostly like/view counters: refresh that one card in place.
                final row = payload.newRecord;
                final added = DateTime.tryParse('${row['added_at']}');
                final justPublished =
                    state.cardById('${row['id']}') == null &&
                    row['archived_at'] == null &&
                    added != null &&
                    DateTime.now().difference(added).inMinutes < 5;
                if (!justPublished) {
                  state.applyRemoteCard(row);
                  return;
                }
              }
              // The newsroom publishes a batch: fetch once when it settles.
              _insertDebounce?.cancel();
              _insertDebounce = Timer(
                const Duration(seconds: 3),
                () => unawaited(_onRemoteChange()),
              );
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Feed realtime subscription failed: $e');
      _realtimeChannel = null;
    }
  }

  Future<void> _onRemoteChange({bool silent = false}) async {
    final client = PulseSupabase.client;
    if (client == null || !mounted) return;
    try {
      final page = await SupabaseNewsRepository(client)
          .fetchPage(limit: SupabaseNewsRepository.defaultPageSize, offset: 0);
      if (page.items.isEmpty) return;
      final existingIds = state.cards.map((c) => c.id).toSet();
      final newCards = page.items
          .where((c) => !existingIds.contains(c.id))
          .toList();
      final newCount = newCards.length;
      state.mergeFreshPage(page.items);
      if (!state.hasMoreRemote && page.hasMore) {
        state.configurePagination(
          hasMore: page.hasMore,
          nextOffset: state.nextRemoteOffset,
        );
      }
      _refresh();
      if (newCount > 0) {
        state.noteNewNewsArrived(newCount, latestCard: newCards.first);
        if (!silent && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                newCount == 1
                    ? '1 new story just arrived'
                    : '$newCount new stories just arrived',
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Remote feed sync failed: $e');
    }
  }

  void _onDoubleTapCard(int index) {
    if (index < 0 || index >= _display.length) return;
    final card = _display[index];
    if (!state.isLiked(card.id)) {
      HapticFeedback.mediumImpact();
      state.toggleLike(card);
    }
    setState(() {
      _heartBurstIndex = index;
      _heartBurstKey++;
    });
  }

  List<NewsCard> _filteredCards() {
    final fresh = state.cards
        .where((c) => isFeedFresh(c) && !state.isReported(c.id))
        .toList();
    final List<NewsCard> base;
    if (_filter == NewsCategory.all) {
      base = fresh;
    } else if (_filter == NewsCategory.following) {
      // Following = cards by people you follow + your saved cards.
      base = fresh
          .where(
            (c) =>
                state.isSaved(c.id) ||
                state.followedHandles.contains(c.authorHandle),
          )
          .toList();
    } else {
      base = fresh.where((c) => c.category == _filter).toList();
    }
    // Goal mode: only content matching your goal interests — no
    // distractions from other categories/topics.
    if (state.hasGoal) {
      final matched = base
          .where((c) => matchesGoal(c, state.goalInterests))
          .toList();
      // Graceful fallback: a goal that matches nothing yet (e.g. free-text
      // "Chef") must never dead-end on an empty feed whose Browse button
      // re-applies the same filter. Show the base feed instead —
      // _applyGoal tells the user no stories match yet.
      return matched.isEmpty ? base : matched;
    }
    return base;
  }

  /// Fetches the photos around the current card ahead of the swipe, nearest
  /// first, so the next stories appear with their photo already there.
  void _preloadPhotos() {
    for (final offset in const [0, 1, 2, 3, -1, 4, 5, 6]) {
      final index = _currentPage + offset;
      if (index < 0 || index >= _display.length) continue;
      final card = _display[index];
      unawaited(TranslationService.prepare(state.language, card.displayTexts));
      final url = card.imageUrl ?? '';
      if (url.isEmpty) continue;
      unawaited(precacheImage(cardPhoto(url), context, onError: (_, _) {}));
    }
  }

  void _refresh({bool jumpToFirst = false}) {
    final filtered = _filteredCards();
    final previous = _display;
    if (state.hasGoal) {
      // Goal mode: strongest goal matches first, then normal ranking.
      _display = [...filtered]
        ..sort((a, b) {
          double score(NewsCard c) =>
              goalMatchScore(c, state.goalInterests) * 100 +
              feedScore(c, state.profile, seenIds: state.seenIds);
          return score(b).compareTo(score(a));
        });
    } else {
      _display = rankFeed(filtered, state.profile, seenIds: state.seenIds);
    }
    if (!jumpToFirst && previous.isNotEmpty) {
      // Background data never reorders the deck: known stories keep their
      // place (swiping back shows what was there before) and new ones join
      // beyond the furthest card the reader has been near.
      final byId = {for (final card in _display) card.id: card};
      final kept = [for (final card in previous) ?byId.remove(card.id)];
      final joinAt = (_furthestPage + 2).clamp(0, kept.length);
      _display = [
        ...kept.take(joinAt),
        ..._display.where((c) => byId.containsKey(c.id)),
        ...kept.skip(joinAt),
      ];
    }
    _knownCardCount = state.cards.length;
    if (jumpToFirst) {
      _currentPage = 0;
      _furthestPage = 0;
      _deck.jumpTo(0);
    } else if (_currentPage >= _display.length) {
      _currentPage = _display.isEmpty ? 0 : _display.length - 1;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _preloadPhotos();
    });
    if (mounted) setState(() {});
  }

  void _selectCategory(NewsCategory category) {
    setState(() => _filter = category);
    widget.onFilterChanged?.call(category);
    _refresh(jumpToFirst: true);
  }

  Widget _buildLoadingSkeleton() {
    final surface = Theme.of(context).colorScheme.surface;
    final placeholder = Theme.of(context).dividerColor.withValues(alpha: 0.35);
    return Column(
      children: [
        Expanded(
          flex: 11,
          child: Container(
            width: double.infinity,
            color: placeholder,
            alignment: Alignment.center,
            child: const CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
        Expanded(
          flex: 9,
          child: Container(
            width: double.infinity,
            color: surface,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 14, width: 160, color: placeholder),
                const SizedBox(height: 14),
                Container(
                  height: 22,
                  width: double.infinity,
                  color: placeholder,
                ),
                const SizedBox(height: 8),
                Container(height: 22, width: 220, color: placeholder),
                const SizedBox(height: 16),
                Container(
                  height: 14,
                  width: double.infinity,
                  color: placeholder,
                ),
                const SizedBox(height: 8),
                Container(
                  height: 14,
                  width: double.infinity,
                  color: placeholder,
                ),
                const SizedBox(height: 8),
                Container(height: 14, width: 180, color: placeholder),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final strings = AppStrings(state.language);
        if (_knownRanking != state.rankingVersion) {
          _knownRanking = state.rankingVersion;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _refresh(jumpToFirst: true);
          });
        }
        // A user-posted card appeared while on another tab: re-rank once.
        if (_knownCardCount != state.cards.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
        }
        return Scaffold(
          key: _scaffoldKey,
          body: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  _stepPage(1),
              const SingleActivator(LogicalKeyboardKey.keyJ): () =>
                  _stepPage(1),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                  _stepPage(-1),
              const SingleActivator(LogicalKeyboardKey.keyK): () =>
                  _stepPage(-1),
              const SingleActivator(LogicalKeyboardKey.keyL):
                  _toggleLikeCurrent,
              const SingleActivator(LogicalKeyboardKey.keyS):
                  _toggleSaveCurrent,
              const SingleActivator(LogicalKeyboardKey.keyR): () =>
                  unawaited(_attemptRefresh()),
            },
            child: Focus(
              focusNode: _feedFocusNode,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_isRefreshing && _display.isEmpty)
                    _buildLoadingSkeleton()
                  else if (_display.isEmpty)
                    _buildEmpty()
                  else
                    StoryFlip(
                      controller: _deck,
                      itemCount: _display.length,
                      idOf: (index) => _display[index].id,
                      onRefresh: _attemptRefresh,
                      onSettled: (index) {
                        _currentPage = index;
                        if (index > _furthestPage) _furthestPage = index;
                        _preloadPhotos();
                        if (index < _display.length) {
                          state.markSeen(_display[index].id);
                          state.recordView(_display[index].id);
                        }
                        unawaited(_loadMoreIfNeeded(index));
                      },
                      faceBuilder: (context, index) => NewsCardView(
                        card: _display[index],
                        state: state,
                        photoOnly: _photoOnly,
                      ),
                      pageBuilder: (context, index) {
                        final card = _display[index];
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Listener(
                              onPointerSignal: _onPointerSignal,
                              child: GestureDetector(
                                onDoubleTap: () => _onDoubleTapCard(index),
                                child: NewsCardView(
                                  card: card,
                                  state: state,
                                  photoOnly: _photoOnly,
                                ),
                              ),
                            ),
                            if (_heartBurstIndex == index && _heartBurstKey > 0)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Center(
                                    child: TweenAnimationBuilder<double>(
                                      key: ValueKey(_heartBurstKey),
                                      tween: Tween(begin: 0, end: 1),
                                      duration: const Duration(
                                        milliseconds: 650,
                                      ),
                                      builder: (context, t, _) {
                                        final scale =
                                            0.6 +
                                            Curves.easeOutBack.transform(t) *
                                                0.5;
                                        final opacity = t < 0.6
                                            ? t / 0.6
                                            : 1 - (t - 0.6) / 0.4;
                                        return Opacity(
                                          opacity: opacity.clamp(0.0, 1.0),
                                          child: Transform.scale(
                                            scale: scale,
                                            child: const Icon(
                                              Icons.favorite_rounded,
                                              size: 110,
                                              color: PulseColors.primary,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),

                  // Subtle retry banner when a remote fetch/refresh fails.
                  if (_fetchError != null)
                    Positioned(
                      top: MediaQuery.of(context).padding.top + 56,
                      left: 12,
                      right: 12,
                      child: Material(
                        color: PulseColors.primary,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _fetchError!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => unawaited(_attemptRefresh()),
                                child: const Text(
                                  'Retry',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Scrim keeps the white icons readable on bright photos.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _HiddenForPhoto(
                      photoOnly: _photoOnly,
                      child: IgnorePointer(
                        child: Container(
                          height: MediaQuery.of(context).padding.top + 72,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x73000000), Color(0x00000000)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Top bar
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 8,
                    left: 12,
                    right: 12,
                    child: _HiddenForPhoto(
                      photoOnly: _photoOnly,
                      child: Row(
                        children: [
                          _topBarButton(
                            icon: Icons.menu_rounded,
                            tooltip: 'Categories',
                            onPressed: () =>
                                _drawerKey.currentState?.openDrawer(),
                          ),
                          Expanded(
                            child: Text(
                              state.hasGoal
                                  ? '${strings.categoryLabel(_filter)} • ${strings.goalSuffix}'
                                  : strings.categoryLabel(_filter),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                                shadows: [
                                  Shadow(
                                    color: Color(0x59000000),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _topBarButton(
                            icon: Icons.refresh_rounded,
                            tooltip: 'Refresh feed',
                            onPressed: () => unawaited(_attemptRefresh()),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _topBarButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    // Bare icon, no circle background (48dp target, accessible name
    // from the tooltip).
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
      ),
      icon: Icon(icon, size: 26),
    );
  }

  Widget _buildEmpty() {
    final strings = AppStrings(state.language);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bookmark_outline_rounded,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              strings.emptyTitle,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(strings.followingEmpty, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (state.hasGoal) state.clearGoal();
                _selectCategory(NewsCategory.all);
              },
              child: Text(
                state.hasGoal ? strings.clearGoalBrowse : strings.browseAll,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Source page (opened by Read source)
// ---------------------------------------------------------------------------

class SourcePage extends StatelessWidget {
  const SourcePage({super.key, required this.card, this.language = 'English'});

  final NewsCard card;
  final String language;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(card.sourceTag)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SourceCover(card: card),
          if ((card.imageCredit ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${AppStrings(language).photoPrefix}: ${card.imageCredit}',
                style: Theme.of(context).textTheme.bodySmall!
                    .copyWith(fontSize: 10.5),
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        sourceTagIcon(card.sourceTag),
                        color: categoryColor(card.category),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          card.authorName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Chip(label: Text(card.sourceTag)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (card.job case final job?) ...[
                    JobDetails(card: card, job: job, language: language),
                    const SizedBox(height: 14),
                    Text(
                      AppStrings(language).t('job_warning'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ] else ...[
                    TranslatedText(
                      card.headline,
                      language: language,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TranslatedText(
                      card.summary,
                      language: language,
                      style: const TextStyle(fontSize: 15, height: 1.4),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.favorite_border_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(formatCount(card.likeCount)),
                      const SizedBox(width: 16),
                      Icon(
                        Icons.mode_comment_outlined,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(formatCount(card.commentCount)),
                      const SizedBox(width: 16),
                      Icon(
                        Icons.send_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(formatCount(card.shareCount)),
                      const Spacer(),
                      Text(
                        card.displayTime,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (card.job case final job?) ...[
            ApplyButton(job: job, language: language),
            const SizedBox(height: 12),
          ],
          if ((card.sourceUrl ?? '').isNotEmpty) ...[
            FilledButton.icon(
              onPressed: () async {
                final ok = await launchUrlString(
                  card.sourceUrl!,
                  mode: LaunchMode.externalApplication,
                );
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not open the original article'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Open original article'),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// Story photo at the top of the source page, with the category icon on
/// a neutral panel when there is no photo.
class _SourceCover extends StatelessWidget {
  const _SourceCover({required this.card});

  final NewsCard card;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          categoryIcon(card.category),
          size: 56,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
    final Widget cover;
    if (card.localImageBytes != null) {
      cover = Image.memory(card.localImageBytes!, fit: BoxFit.cover);
    } else if ((card.imageUrl ?? '').isNotEmpty) {
      cover = CardPhoto(url: card.imageUrl!, fallback: fallback);
    } else {
      cover = fallback;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(aspectRatio: 16 / 9, child: cover),
    );
  }
}

// ---------------------------------------------------------------------------
// Share sheet (Instagram-style, PRD section C)
// ---------------------------------------------------------------------------

void showShareSheet(BuildContext context, AppState state, NewsCard card) {
  final messenger = ScaffoldMessenger.of(context);
  final noteController = TextEditingController();
  var query = '';
  // Sending inside the app needs an account; links and WhatsApp do not.
  final canSend = !PulseAuth.isAvailable || PulseAuth.isSignedIn;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) => ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final matches = state.peopleFor(query);

            void sendTo(DemoContact contact) {
              state.shareCardTo(card, contact, noteController.text);
              Navigator.of(sheetContext).pop();
              messenger.showSnackBar(
                SnackBar(content: Text('Sent to ${contact.handle}')),
              );
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Share this news',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TranslatedText(
                    card.headline,
                    language: state.language,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (canSend) ...[
                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        labelText: 'Add a note (optional)',
                        hintText: 'Bro check this stock alert!',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      decoration: InputDecoration(
                        hintText: AppStrings(state.language).t('search_people'),
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (value) {
                        setSheetState(() => query = value);
                        state.searchPeople(value);
                      },
                    ),
                    const SizedBox(height: 12),
                    if (matches.isNotEmpty)
                      SizedBox(
                        height: 96,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: matches.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 14),
                          itemBuilder: (context, index) {
                            final contact = matches[index];
                            return InkWell(
                              onTap: () => sendTo(contact),
                              borderRadius: BorderRadius.circular(12),
                              child: SizedBox(
                                width: 72,
                                child: Column(
                                  children: [
                                    ContactAvatar(
                                      name: contact.name,
                                      handle: contact.handle,
                                      colorSeed: contact.colorSeed,
                                      radius: 28,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      contact.handle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  const Divider(),
                  // Takes a second line on narrow phones.
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceEvenly,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            Analytics.share(card, 'link');
                            Clipboard.setData(
                              ClipboardData(text: storyLink(card.id)),
                            );
                            messenger.showSnackBar(
                              const SnackBar(content: Text('Link copied')),
                            );
                          },
                          icon: const Icon(Icons.link_rounded),
                          label: const Text('Copy link'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Analytics.share(card, 'whatsapp');
                            final text = Uri.encodeComponent(
                              '${card.headline}\n${storyLink(card.id)}',
                            );
                            final ok = await launchUrlString(
                              'https://wa.me/?text=$text',
                              mode: LaunchMode.externalApplication,
                            );
                            if (!ok) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Could not open WhatsApp'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(
                            Icons.chat_rounded,
                            color: Colors.green,
                          ),
                          label: const Text('WhatsApp'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Analytics.share(card, 'instagram');
                            await Clipboard.setData(
                              ClipboardData(
                                text: '${card.headline}\n${storyLink(card.id)}',
                              ),
                            );
                            await launchUrlString(
                              'https://www.instagram.com/',
                              mode: LaunchMode.externalApplication,
                            );
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Caption copied — paste it in Instagram',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.photo_camera_rounded,
                            color: Colors.pink,
                          ),
                          label: const Text('Instagram'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Comments sheet
// ---------------------------------------------------------------------------

void showCommentsSheet(BuildContext context, AppState state, NewsCard card) {
  final controller = TextEditingController();
  final client = PulseSupabase.client;
  if (client != null) {
    unawaited(
      SupabaseNewsRepository(client)
          .fetchComments(card.id)
          .then((remote) => state.mergeRemoteComments(card.id, remote))
          .catchError((Object e) {
            debugPrint('Comments fetch failed: $e');
          }),
    );
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      return AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final current = state.cardById(card.id) ?? card;
          final comments = state
              .commentsFor(current)
              .where((c) => !state.isReported(c.id))
              .toList();
          final strings = AppStrings(state.language);
          return SizedBox(
            height: MediaQuery.of(context).size.height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Comments • ${comments.length}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: comments.isEmpty
                      ? const Center(child: Text('No comments yet. Be first!'))
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: comments.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final comment = comments[index];
                            return InkWell(
                              key: ValueKey(comment.id),
                              borderRadius: BorderRadius.circular(8),
                              onLongPress: () => showCommentMenu(
                                context,
                                state,
                                current,
                                comment,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ContactAvatar(
                                    handle: comment.authorHandle,
                                    name: comment.authorHandle.replaceFirst(
                                      '@',
                                      '',
                                    ),
                                    colorSeed: comment.authorHandle.length,
                                    radius: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${comment.authorHandle} • ${comment.displayTime}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(comment.text),
                                        if (comment.editedAt case final edited?)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.edit_rounded,
                                                  size: 11,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '${strings.t('edited')} · '
                                                  '${formatRelativeTime(edited)}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                SafeArea(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 12,
                      right: 12,
                      bottom: MediaQuery.of(context).viewInsets.bottom + 8,
                      top: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            decoration: const InputDecoration(
                              labelText: 'Comment',
                              hintText: 'Add a comment…',
                            ),
                            onSubmitted: (_) {
                              state.addComment(current, controller.text);
                              controller.clear();
                            },
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send comment',
                          icon: Icon(
                            Icons.send_rounded,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          onPressed: () {
                            state.addComment(current, controller.text);
                            controller.clear();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
