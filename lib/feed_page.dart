// Feed: the vertical swipe deck (PRD section A) + weighted re-ranking.
//
// Gestures: swipe up/down = next/previous card (PageView),
// swipe left = open source page, swipe right = category drawer.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'app_state.dart';
import 'services/news_repository.dart';
import 'services/sound_service.dart';
import 'services/supabase_client.dart';
import 'demo_data.dart';
import 'demo_data_generated.dart';
import 'localization.dart';
import 'models.dart';
import 'notifications_page.dart';
import 'recommendation.dart';
import 'theme.dart';
import 'search_page.dart';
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
  NewsCategory.following => Colors.pink,
  NewsCategory.all => Colors.grey,
};

IconData categoryIcon(NewsCategory category) => switch (category) {
  NewsCategory.local => Icons.location_on_rounded,
  NewsCategory.stock => Icons.show_chart_rounded,
  NewsCategory.sports => Icons.sports_cricket_rounded,
  NewsCategory.movies => Icons.movie_rounded,
  NewsCategory.tech => Icons.smartphone_rounded,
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

/// Circular avatar with initials (demo avatars — no image assets needed).
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.name,
    required this.colorSeed,
    this.radius = 22,
  });

  final String name;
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
    return CircleAvatar(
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
  }
}

// ---------------------------------------------------------------------------
// One news card (full-screen in feed, reused in chat detail view)
// ---------------------------------------------------------------------------

class NewsCardView extends StatelessWidget {
  const NewsCardView({
    super.key,
    required this.card,
    required this.state,
    this.showActions = true,
    this.showHint = false,
  });

  final NewsCard card;
  final AppState state;
  final bool showActions;

  /// Shows the gesture hint inside the dock (first feed card only).
  final bool showHint;

  // Editorial duotone covers from the PulseSwipe palette
  // (breaking red / link blue / ink) — Swiss, minimal, geometric.
  static const List<List<Color>> _gradients = [
    [Color(0xFFDC2626), Color(0xFF450A0A)],
    [Color(0xFF1E40AF), Color(0xFF172554)],
    [Color(0xFF991B1B), Color(0xFF450A0A)],
    [Color(0xFF1E3A8A), Color(0xFF450A0A)],
  ];

  Widget _railAction({
    required IconData icon,
    required String semanticLabel,
    required Color backgroundColor,
    required Color iconColor,
    required VoidCallback onPressed,
    String? underLabel,
    bool active = false,
    double size = 44,
  }) {
    final iconWidget = Icon(icon, size: size * 0.62, color: iconColor);
    // Count/label under the icon: white over the cover, dark on the
    // light mini-dock surfaces.
    final effectiveLabelColor = backgroundColor == PulseColors.muted
        ? PulseColors.foreground
        : Colors.white;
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
                    color: effectiveLabelColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Compact horizontal action bar for short screens, where the
  /// vertical rail cannot fit without overflowing (see widget tests
  /// at 320x568 and landscape).
  Widget _miniDock(BuildContext context, NewsCard current) {
    final glass = PulseColors.muted;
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
              icon: state.isLiked(current.id)
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              semanticLabel: 'Like, ${formatCount(current.likeCount)} likes',
              underLabel: '${current.likeCount}',
              backgroundColor: state.isLiked(current.id)
                  ? PulseColors.primary
                  : glass,
              iconColor: state.isLiked(current.id)
                  ? PulseColors.primary
                  : (Theme.of(context).textTheme.bodyLarge?.color ??
                        PulseColors.foreground),
              active: state.isLiked(current.id),
              size: 44,
              onPressed: () => state.toggleLike(current),
            ),
            _railAction(
              icon: Icons.mode_comment_outlined,
              semanticLabel:
                  'Comment, ${formatCount(current.commentCount)} comments',
              underLabel: '${current.commentCount}',
              backgroundColor: glass,
              iconColor:
                  Theme.of(context).textTheme.bodyLarge?.color ??
                  PulseColors.foreground,
              size: 44,
              onPressed: () => showCommentsSheet(context, state, current),
            ),
            _railAction(
              icon: state.isSaved(current.id)
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              semanticLabel: 'Save',
              underLabel: 'Save',
              backgroundColor: state.isSaved(current.id)
                  ? PulseColors.accent
                  : glass,
              iconColor: state.isSaved(current.id)
                  ? PulseColors.accent
                  : (Theme.of(context).textTheme.bodyLarge?.color ??
                        PulseColors.foreground),
              active: state.isSaved(current.id),
              size: 44,
              onPressed: () => state.toggleSave(current),
            ),
            _railAction(
              icon: Icons.send_rounded,
              semanticLabel: 'Share news card',
              underLabel: '${current.shareCount}',
              backgroundColor: PulseColors.accent,
              iconColor: PulseColors.accent,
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 800.0;
        // Tall screens: vertical rail over the cover. Short screens:
        // compact horizontal dock (the rail would overflow there).
        final useRail = totalH >= 640;
        return Column(
          children: [
            // ---- Visual (smaller share: text gets more room) -------------
            Expanded(
              flex: 10,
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
                        child: Image.network(
                          current.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const SizedBox.shrink(),
                          loadingBuilder: (context, child, progress) =>
                              progress == null
                              ? child
                              : const SizedBox.shrink(),
                        ),
                      ),
                    if (current.localImageBytes == null &&
                        (current.imageUrl ?? '').isEmpty)
                      Center(
                        child: Icon(
                          categoryIcon(current.category),
                          size: 72,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    // Clean cover: no decorative circles.
                    // No category/source banners — only a minimal
                    // location label (see below), so photos stay clean.
                    if (current.location != null)
                      Positioned(
                        top: MediaQuery.of(context).padding.top + 64,
                        left: 12,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              current.location!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(
                                    color: Color(0x66000000),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (current.sharedByHandle != null)
                      Positioned(
                        bottom: showHint ? 52 : 12,
                        left: 12,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.person_add_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Shared by ${current.sharedByHandle}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(
                                    color: Color(0x66000000),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (showHint)
                      Positioned(
                        left: 12,
                        bottom: 12,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.swipe_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'Swipe up/down \u2022 Left: source',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                                shadows: [
                                  Shadow(
                                    color: Color(0x66000000),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (showActions && useRail)
                      Positioned(
                        // Reserve the top-bar zone (menu/title/refresh) so
                        // the rail's top button never slides under it.
                        top: 60,
                        right: 12,
                        bottom: 12,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final h = constraints.maxHeight.isFinite
                                ? constraints.maxHeight
                                : 400.0;
                            final size = h >= 320
                                ? 48.0
                                : (h >= 290 ? 44.0 : 40.0);
                            final gap = h >= 295 ? 10.0 : 6.0;
                            final glass = Colors.black.withValues(alpha: 0.38);
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                _railAction(
                                  icon: state.isLiked(current.id)
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  semanticLabel:
                                      'Like, ${formatCount(current.likeCount)} likes',
                                  underLabel: '${current.likeCount}',
                                  backgroundColor: state.isLiked(current.id)
                                      ? PulseColors.primary
                                      : glass,
                                  iconColor: state.isLiked(current.id)
                                      ? PulseColors.primary
                                      : Colors.white,
                                  active: state.isLiked(current.id),
                                  size: size,
                                  onPressed: () => state.toggleLike(current),
                                ),
                                SizedBox(height: gap),
                                _railAction(
                                  icon: Icons.mode_comment_outlined,
                                  semanticLabel:
                                      'Comment, ${formatCount(current.commentCount)} comments',
                                  underLabel: '${current.commentCount}',
                                  backgroundColor: glass,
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
                                  icon: state.isSaved(current.id)
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  semanticLabel: 'Save',
                                  underLabel: 'Save',
                                  backgroundColor: state.isSaved(current.id)
                                      ? PulseColors.accent
                                      : glass,
                                  iconColor: state.isSaved(current.id)
                                      ? PulseColors.accent
                                      : Colors.white,
                                  active: state.isSaved(current.id),
                                  size: size,
                                  onPressed: () {
                                    final wasSaved = state.isSaved(current.id);
                                    state.toggleSave(current);
                                    if (wasSaved) {
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(
                                          SnackBar(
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
                                  icon: Icons.send_rounded,
                                  semanticLabel: 'Share news card',
                                  underLabel: '${current.shareCount}',
                                  backgroundColor: PulseColors.accent,
                                  iconColor: PulseColors.accent,
                                  size: size + 4,
                                  onPressed: () =>
                                      showShareSheet(context, state, current),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ---- Headline + summary ----------------------------------------
            Expanded(
              flex: 9,
              child: Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.surface,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => UserProfilePage(
                            handle: current.authorHandle,
                            state: state,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          ContactAvatar(
                            name: current.authorName,
                            colorSeed: current.coverIndex + 2,
                            radius: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${current.authorName}  ${current.authorHandle}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodyLarge!
                                    .color,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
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
                    if ((current.imageCredit ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${AppStrings(state.language).photoPrefix}: ${current.imageCredit}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: Theme.of(context).textTheme.bodySmall!.color,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: TranslatedText(
                        current.headline,
                        language: state.language,
                        style: Theme.of(context).textTheme.headlineMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: TranslatedText(
                          current.summary,
                          language: state.language,
                          style: Theme.of(context).textTheme.bodyLarge,
                          maxLines: 8,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!useRail && showActions) _miniDock(context, current),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Feed page
// ---------------------------------------------------------------------------

class FeedPage extends StatefulWidget {
  const FeedPage({super.key, required this.state});

  final AppState state;

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final PageController _pageController = PageController();
  final TextEditingController _goalController = TextEditingController();
  final GlobalKey _goalFieldKey = GlobalKey();
  final FocusNode _feedFocusNode = FocusNode(debugLabel: 'feed-deck');

  NewsCategory _filter = NewsCategory.all;
  List<NewsCard> _display = [];
  int _knownCardCount = -1;
  int _currentPage = 0;
  int _heartBurstKey = 0;
  int _heartBurstIndex = -1;
  bool _isRefreshing = false;
  String? _fetchError;
  RealtimeChannel? _realtimeChannel;
  Timer? _pollTimer;

  AppState get state => widget.state;

  @override
  void dispose() {
    _pollTimer?.cancel();
    final client = PulseSupabase.client;
    final channel = _realtimeChannel;
    if (client != null && channel != null) {
      unawaited(client.removeChannel(channel));
    }
    _feedFocusNode.dispose();
    _pageController.dispose();
    _goalController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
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
        final page = await SupabaseNewsRepository(client).fetchPage(
          limit: SupabaseNewsRepository.defaultPageSize,
          offset: 0,
        );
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
      _fetchError = failed ? 'Could not refresh feed. Showing cached stories.' : null;
    });
    messenger.showSnackBar(
      SnackBar(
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

  void _stepPage(int delta) {
    if (_display.isEmpty || !_pageController.hasClients) return;
    final target = (_currentPage + delta).clamp(0, _display.length - 1);
    if (target == _currentPage) return;
    unawaited(
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      ),
    );
  }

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
              unawaited(
                _onRemoteChange(
                  silent: payload.eventType != PostgresChangeEvent.insert,
                ),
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
      final page = await SupabaseNewsRepository(client).fetchPage(
        limit: SupabaseNewsRepository.defaultPageSize,
        offset: 0,
      );
      if (page.items.isEmpty) return;
      final existingIds = state.cards.map((c) => c.id).toSet();
      final newCards =
          page.items.where((c) => !existingIds.contains(c.id)).toList();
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
    final List<NewsCard> base;
    if (_filter == NewsCategory.all) {
      base = state.cards;
    } else if (_filter == NewsCategory.following) {
      // Following = cards by people you follow + your saved cards.
      base = state.cards
          .where(
            (c) =>
                state.isSaved(c.id) ||
                state.followedHandles.contains(c.authorHandle),
          )
          .toList();
    } else {
      base = state.cards.where((c) => c.category == _filter).toList();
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

  void _refresh({bool jumpToFirst = false}) {
    final filtered = _filteredCards();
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
    _knownCardCount = state.cards.length;
    if (jumpToFirst) {
      _currentPage = 0;
      if (_pageController.hasClients) _pageController.jumpToPage(0);
    } else if (_currentPage >= _display.length) {
      _currentPage = _display.isEmpty ? 0 : _display.length - 1;
    }
    if (mounted) setState(() {});
  }

  void _selectCategory(NewsCategory category) {
    setState(() => _filter = category);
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
                Container(height: 22, width: double.infinity, color: placeholder),
                const SizedBox(height: 8),
                Container(height: 22, width: 220, color: placeholder),
                const SizedBox(height: 16),
                Container(height: 14, width: double.infinity, color: placeholder),
                const SizedBox(height: 8),
                Container(height: 14, width: double.infinity, color: placeholder),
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
        // A user-posted card appeared while on another tab: re-rank once.
        if (_knownCardCount != state.cards.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
        }
        return Scaffold(
          key: _scaffoldKey,
          drawer: _buildDrawer(),
          // Readable measure on large/web screens (skill: layout).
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
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Stack(
                    children: [
                      if (_isRefreshing && _display.isEmpty)
                        _buildLoadingSkeleton()
                      else if (_display.isEmpty)
                        _buildEmpty()
                      else
                        PageView.builder(
                          controller: _pageController,
                          scrollDirection: Axis.vertical,
                          itemCount: _display.length,
                          onPageChanged: (index) {
                            _currentPage = index;
                            if (index < _display.length) {
                              state.markSeen(_display[index].id);
                              state.recordView(_display[index].id);
                            }
                            unawaited(_loadMoreIfNeeded(index));
                            unawaited(SoundService.instance.playPageTurn());
                          },
                          itemBuilder: (context, index) {
                            final card = _display[index];
                            // RepaintBoundary per card (Flutter stack guideline).
                            return RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _pageController,
                                builder: (context, child) {
                                  // Way2News-style transition: neighbouring
                                  // cards scale down + fade while swiping.
                                  final page = _pageController.hasClients
                                      ? (_pageController.page ??
                                          index.toDouble())
                                      : index.toDouble();
                                  final delta = (index - page).abs().clamp(
                                    0.0,
                                    1.0,
                                  );
                                  return Opacity(
                                    opacity: 1 - delta * 0.35,
                                    child: Transform.scale(
                                      scale: 1 - delta * 0.06,
                                      child: child,
                                    ),
                                  );
                                },
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    GestureDetector(
                                      onDoubleTap: () =>
                                          _onDoubleTapCard(index),
                                      onHorizontalDragEnd: (details) {
                                        final velocity =
                                            details.primaryVelocity ?? 0;
                                        if (velocity < -350) {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) => SourcePage(
                                                card: card,
                                                language: state.language,
                                              ),
                                            ),
                                          );
                                        } else if (velocity > 350) {
                                          _scaffoldKey.currentState
                                              ?.openDrawer();
                                        }
                                      },
                                      child: NewsCardView(
                                        card: card,
                                        state: state,
                                        showHint: index == 0,
                                      ),
                                    ),
                                    if (_heartBurstIndex == index &&
                                        _heartBurstKey > 0)
                                      Positioned.fill(
                                        child: IgnorePointer(
                                          child: Center(
                                            child:
                                                TweenAnimationBuilder<double>(
                                              key: ValueKey(_heartBurstKey),
                                              tween: Tween(begin: 0, end: 1),
                                              duration: const Duration(
                                                milliseconds: 650,
                                              ),
                                              builder: (context, t, _) {
                                                final scale =
                                                    0.6 +
                                                    Curves.easeOutBack
                                                            .transform(t) *
                                                        0.5;
                                                final opacity = t < 0.6
                                                    ? t / 0.6
                                                    : 1 - (t - 0.6) / 0.4;
                                                return Opacity(
                                                  opacity: opacity.clamp(
                                                    0.0,
                                                    1.0,
                                                  ),
                                                  child: Transform.scale(
                                                    scale: scale,
                                                    child: const Icon(
                                                      Icons.favorite_rounded,
                                                      size: 110,
                                                      color:
                                                          PulseColors.primary,
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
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
                                    onPressed: () =>
                                        unawaited(_attemptRefresh()),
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

                      // Top bar
                      Positioned(
                        top: MediaQuery.of(context).padding.top + 8,
                        left: 8,
                        right: 8,
                        child: Row(
                          children: [
                            _topBarButton(
                              icon: Icons.menu_rounded,
                              tooltip: 'Categories',
                              onPressed: () =>
                                  _scaffoldKey.currentState?.openDrawer(),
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
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                NotificationBellButton(
                                  state: state,
                                  color: Colors.white,
                                ),
                                const ThemeToggleIconButton(
                                  color: Colors.white,
                                ),
                                _topBarButton(
                                  icon: Icons.refresh_rounded,
                                  tooltip: 'Refresh feed',
                                  onPressed: () =>
                                      unawaited(_attemptRefresh()),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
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

  /// When the goal field is tapped (keyboard about to cover the drawer
  /// bottom), scroll the field + submit button into the visible area
  /// above the keyboard instead of leaving the button hidden behind it.
  void _scrollGoalFieldIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fieldContext = _goalFieldKey.currentContext;
      if (fieldContext != null) {
        Scrollable.ensureVisible(
          fieldContext,
          duration: const Duration(milliseconds: 250),
          alignment: 0.12,
        );
      }
    });
  }

  void _applyGoal(String raw) {
    final prompt = raw.trim();
    if (prompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Write your goal first — e.g. I want to become a Cricketer',
          ),
        ),
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    state.setGoal(prompt);
    final strings = AppStrings(state.language);
    final matchedCount = state.cards
        .where((c) => matchesGoal(c, state.goalInterests))
        .length;
    _goalController.text = prompt;
    Navigator.of(context).pop();
    _selectCategory(NewsCategory.all);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          matchedCount == 0
              ? strings.noMatchMessage(prompt)
              : strings.goalSetMessage,
        ),
      ),
    );
  }

  void _resetAlgorithm() {
    final messenger = ScaffoldMessenger.of(context);
    state.resetAlgorithm();
    _goalController.clear();
    Navigator.of(context).pop();
    _selectCategory(NewsCategory.all);
    messenger.showSnackBar(
      SnackBar(content: Text(AppStrings(state.language).algorithmResetMessage)),
    );
  }

  Widget _buildGoalSection() {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    final fill = ink.withValues(alpha: 0.06);
    final strings = AppStrings(state.language);
    const presets = [
      ('Cricketer', 'I want to become a Cricketer'),
      ('Footballer', 'I want to become a Footballer'),
      ('Stock Trader', 'I want to become a Stock Trader'),
      ('Actor', 'I want to become an Actor'),
      ('Software Engineer', 'I want to become a Software Engineer'),
      ('Startup Founder', 'I want to become a Startup Founder'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.yourGoal.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
              color: sub,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            strings.goalQuestion,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: 20),
          ),
          const SizedBox(height: 6),
          Text(
            strings.goalDesc,
            style: TextStyle(fontSize: 13, height: 1.45, color: sub),
          ),
          const SizedBox(height: 10),
          TextField(
            key: _goalFieldKey,
            controller: _goalController,
            onTap: _scrollGoalFieldIntoView,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _applyGoal(_goalController.text),
            decoration: InputDecoration(
              labelText: strings.yourGoal,
              hintText: strings.goalHint,
              suffixIcon: IconButton(
                tooltip: 'Set goal',
                icon: Icon(Icons.arrow_forward_rounded, color: sub),
                onPressed: () => _applyGoal(_goalController.text),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Submit directly under the field (above the preset chips) so
          // it stays reachable when the keyboard covers the drawer bottom.
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _applyGoal(_goalController.text),
              style: FilledButton.styleFrom(
                backgroundColor: ink,
                foregroundColor: theme.colorScheme.surface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.flag_rounded, size: 18),
              label: Text(strings.setMyGoal),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, prompt) in presets)
                ActionChip(
                  backgroundColor: fill,
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                  label: Text(label),
                  onPressed: () {
                    _goalController.text = prompt;
                    _applyGoal(prompt);
                  },
                ),
            ],
          ),
          if (state.hasGoal) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '“${state.goalPrompt}”',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                fontStyle: FontStyle.italic,
                                color: ink,
                              ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Reset algorithm',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: _resetAlgorithm,
                      ),
                    ],
                  ),
                  Text(
                    strings.yourInterests,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.4,
                      color: sub,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final interest in state.goalInterests)
                        Chip(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surface,
                          side: BorderSide(color: theme.dividerColor),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: ink,
                          ),
                          label: Text(interest.displayLabel),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.goalFilteredNote,
                    style: TextStyle(fontSize: 12, color: sub),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Quiet neutral icon chip used for every drawer row (no per-category
  /// colours — colour stays out of the way of the labels).
  Widget _drawerNavIcon(IconData icon, {required bool selected}) {
    // Theme-resolved colours only: raw PulseColors constants are the
    // light-mode values and broke contrast in dark mode (the original
    // illegible-drawer bug).
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: selected ? ink : ink.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(
        icon,
        size: 19,
        color: selected ? theme.colorScheme.surface : sub,
      ),
    );
  }

  Widget _buildDrawer() {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    final hairline = theme.dividerColor;
    final fill = ink.withValues(alpha: 0.06);
    final strings = AppStrings(state.language);
    return Drawer(
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                DrawerHeader(
                  margin: EdgeInsets.zero,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    border: Border(bottom: BorderSide(color: hairline)),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          'assets/branding/logo.png',
                          height: 40,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Instanews',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontSize: 21),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              strings.tagline,
                              style: TextStyle(fontSize: 13, color: sub),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    minTileHeight: 60,
                    leading: _drawerNavIcon(
                      Icons.search_rounded,
                      selected: false,
                    ),
                    title: Text(
                      strings.searchNews,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    subtitle: Text(
                      strings.searchTopicsSub,
                      style: TextStyle(fontSize: 12.5, color: sub),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: sub,
                    ),
                    onTap: () {
                      final nav = Navigator.of(context);
                      nav.pop();
                      nav.push(
                        MaterialPageRoute<void>(
                          builder: (_) => SearchPage(state: state),
                        ),
                      );
                    },
                  ),
                ),
                const Divider(height: 1, indent: 20, endIndent: 20),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 6),
                  child: Text(
                    strings.categories.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.4,
                      color: sub,
                    ),
                  ),
                ),
                for (final category in NewsCategory.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      minTileHeight: 56,
                      selectedTileColor: fill,
                      leading: _drawerNavIcon(
                        categoryIcon(category),
                        selected: _filter == category,
                      ),
                      title: Text(
                        strings.categoryLabel(category),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: _filter == category
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: ink,
                        ),
                      ),
                      trailing: _filter == category
                          ? Icon(Icons.check_rounded, size: 18, color: ink)
                          : null,
                      selected: _filter == category,
                      onTap: () {
                        Navigator.of(context).pop();
                        _selectCategory(category);
                      },
                    ),
                  ),
                const Divider(height: 1, indent: 20, endIndent: 20),
                _buildGoalSection(),
                const SizedBox(height: 16),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _resetAlgorithm,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: BorderSide(color: hairline),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(strings.resetAlgorithm),
                ),
              ),
            ),
          ),
        ],
      ),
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
            const Icon(
              Icons.bookmark_outline_rounded,
              size: 64,
              color: Colors.black38,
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
// Source page (swipe-left destination)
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
                          '${card.authorName} ${card.authorHandle}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Chip(label: Text(card.sourceTag)),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.favorite_border_rounded,
                        size: 18,
                        color: PulseColors.mutedForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(formatCount(card.likeCount)),
                      const SizedBox(width: 16),
                      const Icon(
                        Icons.mode_comment_outlined,
                        size: 18,
                        color: PulseColors.mutedForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(formatCount(card.commentCount)),
                      const SizedBox(width: 16),
                      const Icon(
                        Icons.send_rounded,
                        size: 18,
                        color: PulseColors.mutedForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(formatCount(card.shareCount)),
                      const Spacer(),
                      Text(
                        card.displayTime,
                        style: const TextStyle(
                          color: PulseColors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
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
          Card(
            color: PulseColors.background,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Live articles from the daily newsroom open the original '
                'publisher page here. Seed/demo cards have no source link yet.',
                style: TextStyle(color: PulseColors.mutedForeground),
              ),
            ),
          ),
        ],
      ),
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
  // Frequent contacts first, then the 100 dummy users (searchable).
  final sharePool = [
    ...seedContacts,
    for (final user in seedDummyUsers) user.toContact(),
  ];

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final q = query.toLowerCase();
          final matches = sharePool
              .where(
                (c) =>
                    q.isEmpty ||
                    c.name.toLowerCase().contains(q) ||
                    c.handle.toLowerCase().contains(q),
              )
              .toList();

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
                      color: Colors.black26,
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
                  style: const TextStyle(color: PulseColors.mutedForeground),
                ),
                const SizedBox(height: 12),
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
                  decoration: const InputDecoration(
                    labelText: 'Search people',
                    prefixIcon: Icon(Icons.search_rounded),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => setSheetState(() => query = value),
                ),
                const SizedBox(height: 12),
                if (matches.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No people match your search.'),
                  )
                else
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
                const SizedBox(height: 8),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(
                            text: 'https://instanews.live/news/${card.id}',
                          ),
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
                        final text = Uri.encodeComponent(
                          '${card.headline}\nhttps://instanews.live/news/${card.id}',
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
                      icon: const Icon(Icons.chat_rounded, color: Colors.green),
                      label: const Text('WhatsApp'),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text:
                                '${card.headline}\nhttps://instanews.live/news/${card.id}',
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
              ],
            ),
          );
        },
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
          final comments = state.commentsFor(current);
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
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ContactAvatar(
                                  name: comment.authorHandle,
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
                                    ],
                                  ),
                                ),
                              ],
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
                          icon: const Icon(
                            Icons.send_rounded,
                            color: PulseColors.accent,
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
