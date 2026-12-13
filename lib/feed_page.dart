// Feed: the vertical swipe deck (PRD section A) + weighted re-ranking.
//
// Gestures: swipe up/down = next/previous card (PageView),
// swipe left = open source page, swipe right = category drawer.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'demo_data.dart';
import 'models.dart';
import 'recommendation.dart';
import 'theme.dart';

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
    String? badgeLabel,
    bool active = false,
    double size = 44,
  }) {
    final iconWidget = Icon(icon, size: size * 0.52, color: iconColor);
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
          width: size + 4,
          height: size + 4,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey('$semanticLabel-$active-${icon.codePoint}'),
                tween: Tween(begin: active ? 0.55 : 1.0, end: 1.0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: backgroundColor,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ExcludeSemantics(child: iconWidget),
                ),
              ),
              if (badgeLabel != null)
                Positioned(
                  right: -2,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: PulseColors.foreground,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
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
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFEEEEEE))),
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
              badgeLabel: formatCount(current.likeCount),
              backgroundColor: state.isLiked(current.id)
                  ? PulseColors.primary
                  : glass,
              iconColor: state.isLiked(current.id)
                  ? Colors.white
                  : PulseColors.foreground,
              active: state.isLiked(current.id),
              size: 44,
              onPressed: () => state.toggleLike(current),
            ),
            _railAction(
              icon: state.isDisliked(current.id)
                  ? Icons.thumb_down_rounded
                  : Icons.thumb_down_outlined,
              semanticLabel: 'Dislike',
              backgroundColor: state.isDisliked(current.id)
                  ? PulseColors.primary
                  : glass,
              iconColor: state.isDisliked(current.id)
                  ? Colors.white
                  : PulseColors.foreground,
              active: state.isDisliked(current.id),
              size: 44,
              onPressed: () => state.toggleDislike(current),
            ),
            _railAction(
              icon: Icons.mode_comment_outlined,
              semanticLabel:
                  'Comment, ${formatCount(current.commentCount)} comments',
              badgeLabel: formatCount(current.commentCount),
              backgroundColor: glass,
              iconColor: PulseColors.foreground,
              size: 44,
              onPressed: () => showCommentsSheet(context, state, current),
            ),
            _railAction(
              icon: state.isSaved(current.id)
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              semanticLabel: 'Save',
              backgroundColor: state.isSaved(current.id)
                  ? PulseColors.accent
                  : glass,
              iconColor: state.isSaved(current.id)
                  ? Colors.white
                  : PulseColors.foreground,
              active: state.isSaved(current.id),
              size: 44,
              onPressed: () => state.toggleSave(current),
            ),
            _railAction(
              icon: Icons.send_rounded,
              semanticLabel: 'Share news card',
              backgroundColor: PulseColors.accent,
              iconColor: Colors.white,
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
    final catColor = categoryColor(current.category);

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
                    Center(
                      child: Icon(
                        categoryIcon(current.category),
                        size: 96,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                    // Swiss geometric decoration (does not carry information).
                    Positioned(
                      right: -36,
                      top: 36,
                      child: Container(
                        width: 130,
                        height: 130,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: -18,
                      bottom: -18,
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      // Below the feed top bar (menu/title/refresh) — never
                      // in the same row, or they overlap (see screenshot fix).
                      top: MediaQuery.of(context).padding.top + 64,
                      left: 12,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(
                            avatar: Icon(
                              categoryIcon(current.category),
                              size: 16,
                              color: Colors.white,
                            ),
                            label: Text(
                              current.category.label,
                              style: const TextStyle(color: Colors.white),
                            ),
                            backgroundColor: catColor.withValues(alpha: 0.92),
                            side: BorderSide.none,
                          ),
                          Chip(
                            avatar: Icon(
                              sourceTagIcon(current.sourceTag),
                              size: 16,
                              color: Colors.white,
                            ),
                            label: Text(
                              current.sourceTag,
                              style: const TextStyle(color: Colors.white),
                            ),
                            backgroundColor: Colors.black.withValues(
                              alpha: 0.38,
                            ),
                            side: BorderSide.none,
                          ),
                        ],
                      ),
                    ),
                    if (current.location != null)
                      Positioned(
                        // Below the category chips on the left — the right
                        // side now belongs to the action rail.
                        top: MediaQuery.of(context).padding.top + 108,
                        left: 12,
                        child: Chip(
                          avatar: const Icon(
                            Icons.location_on_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          label: Text(
                            current.location!,
                            style: const TextStyle(color: Colors.white),
                          ),
                          backgroundColor: Colors.black.withValues(alpha: 0.38),
                          side: BorderSide.none,
                        ),
                      ),
                    if (current.sharedByHandle != null)
                      Positioned(
                        bottom: 12,
                        left: 12,
                        child: Chip(
                          avatar: const Icon(
                            Icons.person_add_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          label: Text(
                            'Shared by ${current.sharedByHandle}',
                            style: const TextStyle(color: Colors.white),
                          ),
                          backgroundColor: Colors.black.withValues(alpha: 0.45),
                          side: BorderSide.none,
                        ),
                      ),
                    if (showHint)
                      Positioned(
                        left: 12,
                        bottom: 12,
                        child: Chip(
                          avatar: const Icon(
                            Icons.swipe_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Swipe up/down \u2022 Left: source',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.white,
                            ),
                          ),
                          backgroundColor: Colors.black.withValues(alpha: 0.45),
                          side: BorderSide.none,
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
                            final gap = h >= 260 ? 10.0 : 6.0;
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
                                  badgeLabel: formatCount(current.likeCount),
                                  backgroundColor: state.isLiked(current.id)
                                      ? PulseColors.primary
                                      : glass,
                                  iconColor: Colors.white,
                                  active: state.isLiked(current.id),
                                  size: size,
                                  onPressed: () => state.toggleLike(current),
                                ),
                                SizedBox(height: gap),
                                _railAction(
                                  icon: state.isDisliked(current.id)
                                      ? Icons.thumb_down_rounded
                                      : Icons.thumb_down_outlined,
                                  semanticLabel: 'Dislike',
                                  backgroundColor: state.isDisliked(current.id)
                                      ? PulseColors.primary
                                      : glass,
                                  iconColor: Colors.white,
                                  active: state.isDisliked(current.id),
                                  size: size,
                                  onPressed: () => state.toggleDislike(current),
                                ),
                                SizedBox(height: gap),
                                _railAction(
                                  icon: Icons.mode_comment_outlined,
                                  semanticLabel:
                                      'Comment, ${formatCount(current.commentCount)} comments',
                                  badgeLabel: formatCount(current.commentCount),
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
                                  backgroundColor: state.isSaved(current.id)
                                      ? PulseColors.accent
                                      : glass,
                                  iconColor: Colors.white,
                                  active: state.isSaved(current.id),
                                  size: size,
                                  onPressed: () => state.toggleSave(current),
                                ),
                                SizedBox(height: gap),
                                _railAction(
                                  icon: Icons.send_rounded,
                                  semanticLabel: 'Share news card',
                                  backgroundColor: PulseColors.accent,
                                  iconColor: Colors.white,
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
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: PulseColors.foreground,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          current.timeLabel,
                          style: const TextStyle(
                            color: PulseColors.mutedForeground,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: Text(
                        current.headline,
                        style: Theme.of(context).textTheme.headlineMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          current.summary,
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

  NewsCategory _filter = NewsCategory.all;
  List<NewsCard> _display = [];
  int _knownCardCount = -1;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  List<NewsCard> _filteredCards() {
    if (_filter == NewsCategory.all) return state.cards;
    if (_filter == NewsCategory.following) {
      // Demo rule: Following = cards you saved/shared interest in.
      // Falls back to saved cards; empty shows an explanation.
      return state.savedCards;
    }
    return state.cards.where((c) => c.category == _filter).toList();
  }

  void _refresh({bool jumpToFirst = false}) {
    _display = rankFeed(
      _filteredCards(),
      state.profile,
      seenIds: state.seenIds,
    );
    _knownCardCount = state.cards.length;
    if (jumpToFirst && _pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
    if (mounted) setState(() {});
  }

  void _selectCategory(NewsCategory category) {
    setState(() => _filter = category);
    _refresh(jumpToFirst: true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        // A user-posted card appeared while on another tab: re-rank once.
        if (_knownCardCount != state.cards.length) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
        }
        return Scaffold(
          key: _scaffoldKey,
          drawer: _buildDrawer(),
          // Readable measure on large/web screens (skill: layout).
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Stack(
                children: [
                  if (_display.isEmpty)
                    _buildEmpty()
                  else
                    PageView.builder(
                      controller: _pageController,
                      scrollDirection: Axis.vertical,
                      itemCount: _display.length,
                      onPageChanged: (index) {
                        if (index < _display.length) {
                          state.markSeen(_display[index].id);
                        }
                      },
                      itemBuilder: (context, index) {
                        final card = _display[index];
                        // RepaintBoundary per card (Flutter stack guideline).
                        return RepaintBoundary(
                          child: GestureDetector(
                            onHorizontalDragEnd: (details) {
                              final velocity = details.primaryVelocity ?? 0;
                              if (velocity < -350) {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SourcePage(card: card),
                                  ),
                                );
                              } else if (velocity > 350) {
                                _scaffoldKey.currentState?.openDrawer();
                              }
                            },
                            child: NewsCardView(
                              card: card,
                              state: state,
                              showHint: index == 0,
                            ),
                          ),
                        );
                      },
                    ),

                  // Gesture hint moved into the first card's dock
                  // (see NewsCardView.showHint) — no overlay over text.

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
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _filter.label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              shadows: [
                                Shadow(color: Color(0x59000000), blurRadius: 6),
                              ],
                            ),
                          ),
                        ),
                        _topBarButton(
                          icon: Icons.refresh_rounded,
                          tooltip: 'Refresh and re-rank feed',
                          onPressed: () {
                            _refresh(jumpToFirst: true);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Feed re-ranked from your likes, saves and shares.',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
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
    // 44dp circular target with an accessible name (skill priority 1–2).
    return Semantics(
      button: true,
      label: tooltip,
      child: CircleAvatar(
        radius: 22,
        backgroundColor: Colors.black.withValues(alpha: 0.38),
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: Colors.white, size: 20),
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [PulseColors.primary, PulseColors.foreground],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'PulseSwipe',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Categories — feed re-ranks as you engage',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          for (final category in NewsCategory.values)
            ListTile(
              leading: Icon(
                categoryIcon(category),
                color: categoryColor(category),
              ),
              title: Text(category.label),
              trailing: _filter == category
                  ? const Icon(Icons.check_rounded, color: PulseColors.accent)
                  : null,
              selected: _filter == category,
              onTap: () {
                Navigator.of(context).pop();
                _selectCategory(category);
              },
            ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Demo data: cards are built into the app. Real X / Instagram / '
              'Gemini pipeline plugs in later (see services/news_repository.dart).',
              style: TextStyle(
                color: PulseColors.mutedForeground,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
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
            const Text(
              'Nothing here yet',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'In Following, you see cards you saved. Tap the bookmark on any card and it will appear here.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _selectCategory(NewsCategory.all),
              child: const Text('Browse all news'),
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
  const SourcePage({super.key, required this.card});

  final NewsCard card;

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
                  Text(
                    card.headline,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    card.summary,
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
                        card.timeLabel,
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
          FilledButton.icon(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Demo: the original post/embed would open here.'),
              ),
            ),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open original source (demo)'),
          ),
          const SizedBox(height: 12),
          const Card(
            color: Color(0xFFF3F4FB),
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'In the real app, this page embeds the X post or Instagram '
                'Reel player for this story.',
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
          final matches = seedContacts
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
                Text(
                  card.headline,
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
                            text: 'https://pulseswipe.app/news/${card.id}',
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
                      onPressed: () => messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Demo: WhatsApp share would open here.',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.chat_rounded, color: Colors.green),
                      label: const Text('WhatsApp'),
                    ),
                    TextButton.icon(
                      onPressed: () => messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Demo: Instagram Stories share would open here.',
                          ),
                        ),
                      ),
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
                                        '${comment.authorHandle} • ${comment.timeLabel}',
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
