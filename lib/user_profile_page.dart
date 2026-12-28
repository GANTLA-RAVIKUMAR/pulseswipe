// Visit-anyone profiles: published-news counts (total + per category
// tabs), followers/following lists, and a Follow toggle.

import 'dart:async';

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'chat_pages.dart' show NewsDetailPage;
import 'feed_page.dart';
import 'localization.dart';
import 'models.dart';
import 'services/news_repository.dart';
import 'services/supabase_client.dart';
import 'social.dart';
import 'theme.dart';

class UserProfilePage extends StatefulWidget {
  const UserProfilePage({super.key, required this.handle, required this.state});

  final String handle;
  final AppState state;

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  String get handle => widget.handle;
  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    unawaited(_loadHistory());
  }

  /// The feed only holds three days; a profile shows everything published.
  Future<void> _loadHistory() async {
    final client = PulseSupabase.client;
    if (client == null) return;
    try {
      final posts = await SupabaseNewsRepository(client).fetchByAuthor(handle);
      if (mounted) state.addCards(posts);
    } catch (e) {
      debugPrint('Profile posts fetch failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final cards = state.cards;
        final profile = profileForHandle(handle, cards);
        final published = publishedBy(handle, cards);
        final following = followingOf(handle, state, cards);
        final isYou = handle == state.currentHandle;
        final followers = isYou
            ? const <UserProfileData>[]
            : followersOf(handle, cards);
        final counts = <NewsCategory, int>{
          for (final c in realCategories)
            c: published.where((card) => card.category == c).length,
        };

        final theme = Theme.of(context);
        final ink = theme.textTheme.bodyLarge?.color ?? PulseColors.foreground;
        final sub =
            theme.textTheme.bodySmall?.color ?? PulseColors.mutedForeground;
        return DefaultTabController(
          length: 1 + realCategories.length,
          child: Scaffold(
            appBar: AppBar(title: Text(isYou ? 'Your profile' : profile.name)),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ContactAvatar(
                                name: isYou ? 'You' : profile.name,
                                colorSeed: profile.handle.length,
                                radius: 32,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isYou ? 'You' : profile.name,
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: ink,
                                      ),
                                    ),
                                    Text(
                                      profile.handle,
                                      style: TextStyle(color: sub),
                                    ),
                                    if (profile.city != null)
                                      Text(
                                        profile.city!,
                                        style: TextStyle(
                                          color: sub,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (!isYou)
                                state.isFollowingHandle(handle)
                                    ? OutlinedButton(
                                        onPressed: () =>
                                            state.toggleFollowHandle(handle),
                                        child: const Text('Following'),
                                      )
                                    : FilledButton(
                                        onPressed: () =>
                                            state.toggleFollowHandle(handle),
                                        child: const Text('Follow'),
                                      ),
                            ],
                          ),
                          if (profile.favoriteCategories.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final category
                                    in profile.favoriteCategories)
                                  Chip(
                                    avatar: Icon(
                                      categoryIcon(category),
                                      size: 14,
                                      color: categoryColor(category),
                                    ),
                                    label: Text(category.label),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _statTile(
                                'Published',
                                published.length,
                                null,
                                ink,
                                sub,
                              ),
                              _statTile(
                                'Followers',
                                followers.length,
                                () =>
                                    _openList(context, 'Followers', followers),
                                ink,
                                sub,
                              ),
                              _statTile(
                                'Following',
                                following.length,
                                () =>
                                    _openList(context, 'Following', following),
                                ink,
                                sub,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    TabBar(
                      isScrollable: true,
                      labelColor: PulseColors.primary,
                      unselectedLabelColor: sub,
                      indicatorColor: PulseColors.primary,
                      tabs: [
                        Tab(text: 'All (${published.length})'),
                        for (final category in realCategories)
                          Tab(
                            text:
                                '${category.label} (${counts[category] ?? 0})',
                          ),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _publishedList(context, published, 'All', sub),
                          for (final category in realCategories)
                            _publishedList(
                              context,
                              published
                                  .where((c) => c.category == category)
                                  .toList(),
                              category.label,
                              sub,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _openList(
    BuildContext context,
    String title,
    List<UserProfileData> profiles,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SocialListPage(title: title, profiles: profiles, state: state),
      ),
    );
  }

  Widget _statTile(
    String label,
    int value,
    VoidCallback? onTap,
    Color ink,
    Color sub,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: ink,
              ),
            ),
            Text(label, style: TextStyle(color: sub)),
          ],
        ),
      ),
    );
  }

  Widget _publishedList(
    BuildContext context,
    List<NewsCard> cards,
    String tabLabel,
    Color sub,
  ) {
    if (cards.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No $tabLabel news published yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: sub),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: cards.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final card = cards[index];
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
            '${AppStrings(state.language).categoryLabel(card.category)} • ${card.displayTime} • ${card.likeCount} ${AppStrings(state.language).likes}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NewsDetailPage(state: state, card: card),
            ),
          ),
        );
      },
    );
  }
}

/// Followers / Following list; tap a person to visit their profile.
class SocialListPage extends StatelessWidget {
  const SocialListPage({
    super.key,
    required this.title,
    required this.profiles,
    required this.state,
  });

  final String title;
  final List<UserProfileData> profiles;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final sub =
        Theme.of(context).textTheme.bodySmall?.color ??
        PulseColors.mutedForeground;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: profiles.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Nobody here yet.\nVisit profiles from the feed and tap Follow.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: sub),
                ),
              ),
            )
          : ListView.separated(
              itemCount: profiles.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final profile = profiles[index];
                return ListTile(
                  leading: ContactAvatar(
                    name: profile.name,
                    colorSeed: profile.handle.length,
                    radius: 24,
                  ),
                  title: Text(profile.name),
                  subtitle: Text(
                    [
                      profile.handle,
                      if (profile.city != null) profile.city!,
                      if (profile.favoriteCategories.isNotEmpty)
                        profile.favoriteLabels,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          UserProfilePage(handle: profile.handle, state: state),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// Simple tappable news list (Liked / Saved / Commented from Me page).
class NewsCardListPage extends StatelessWidget {
  const NewsCardListPage({
    super.key,
    required this.title,
    required this.cards,
    required this.state,
  });

  final String title;
  final List<NewsCard> cards;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView.separated(
            itemCount: cards.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final card = cards[index];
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
                  '${AppStrings(state.language).views} ${state.viewsFor(card)} • ${AppStrings(state.language).likes} ${card.likeCount} • '
                  '${AppStrings(state.language).categoryLabel(card.category)} • ${card.displayTime}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NewsDetailPage(state: state, card: card),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
