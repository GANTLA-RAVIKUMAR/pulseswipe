// Feed drawer (Categories / Search / Goal), rendered on the ROOT
// scaffold so its scrim also dims the bottom navigation bar.
//
// The drawer content is a scrollable ListView with the Reset button
// pinned below it — the goal description can never be hidden behind
// that button; anything off-screen is reachable by scrolling.

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'feed_page.dart' show categoryIcon;
import 'localization.dart';
import 'models.dart';
import 'recommendation.dart';
import 'search_page.dart';

/// Drawer body used by the root Scaffold (see main.dart). [currentFilter]
/// highlights the active category; [onSelectCategory] lets the feed
/// respond, [onResetAlgorithm] clears goal + learned profile.
class FeedDrawer extends StatefulWidget {
  const FeedDrawer({
    super.key,
    required this.state,
    this.currentFilter = NewsCategory.all,
    this.onSelectCategory,
    this.onResetAlgorithm,
  });

  final AppState state;
  final NewsCategory currentFilter;
  final ValueChanged<NewsCategory>? onSelectCategory;
  final VoidCallback? onResetAlgorithm;

  @override
  State<FeedDrawer> createState() => _FeedDrawerState();
}

class _FeedDrawerState extends State<FeedDrawer> {
  final TextEditingController _goalController = TextEditingController();
  final GlobalKey _goalFieldKey = GlobalKey();

  AppState get state => widget.state;

  @override
  void dispose() {
    _goalController.dispose();
    super.dispose();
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
        .where((c) => isFeedFresh(c) && matchesGoal(c, state.goalInterests))
        .length;
    _goalController.text = prompt;
    Navigator.of(context).pop();
    widget.onSelectCategory?.call(NewsCategory.all);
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
    widget.onResetAlgorithm?.call();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    final hairline = theme.dividerColor;
    final fill = ink.withValues(alpha: 0.06);
    final strings = AppStrings(state.language);
    return Column(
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
                            'InstaNews',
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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    minTileHeight: 56,
                    selectedTileColor: fill,
                    leading: _drawerNavIcon(
                      categoryIcon(category),
                      selected: widget.currentFilter == category,
                    ),
                    title: Text(
                      strings.categoryLabel(category),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: widget.currentFilter == category
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: ink,
                      ),
                    ),
                    trailing: widget.currentFilter == category
                        ? Icon(Icons.check_rounded, size: 18, color: ink)
                        : null,
                    selected: widget.currentFilter == category,
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onSelectCategory?.call(category);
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
    );
  }
}
