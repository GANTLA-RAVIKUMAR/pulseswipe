// First visit: sign up, log in or continue as guest, then place (which
// sets the app language) and topics. The place and topic pickers are also
// used on the Profile page.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

import 'feed_page.dart' show categoryIcon;
import 'language_fonts.dart';
import 'localization.dart';
import 'login_page.dart';
import 'models.dart';
import 'news_wall.dart';
import 'places.dart';
import 'reader_prefs.dart';
import 'services/auth_service.dart';
import 'services/location_service.dart';
import 'theme.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    required this.onDone,
    this.initial = const ReaderPrefs(),
    this.stories = const [],
  });

  /// Today's stories for the start screen's background ([wallStories]).
  final List<NewsCard> stories;

  /// Earlier choices, offered as the starting point.
  final ReaderPrefs initial;

  /// Called with everything chosen; the page stays busy until it completes.
  final Future<void> Function(ReaderPrefs reader) onDone;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  // After Google the browser loads the app anew, already signed in.
  late int _step = PulseAuth.isSignedIn ? 1 : 0;
  late String _language = widget.initial.language ?? 'English';
  late String? _location = widget.initial.location == allIndia
      ? null
      : widget.initial.location;
  late Set<NewsCategory> _topics = widget.initial.topics;
  StreamSubscription<dynamic>? _authSub;
  bool _signingIn = false;
  bool _locating = false;
  bool _locationFailed = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _authSub = PulseAuth.authStateChanges.listen((event) {
      if (event.event == AuthChangeEvent.signedIn && _step == 0) _goTo(1);
    }, onError: (Object e) => debugPrint('Sign-in state: $e'));
  }

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    super.dispose();
  }

  void _goTo(int step) {
    if (mounted) setState(() => _step = step);
  }

  Future<void> _google() async {
    setState(() => _signingIn = true);
    try {
      await PulseAuth.signInWithGoogle();
    } catch (e) {
      debugPrint('Google sign-in failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Google sign-in failed. Please try again.'),
          ),
        );
      }
    }
    if (mounted) setState(() => _signingIn = false);
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locationFailed = false;
    });
    final position = await LocationService.current();
    // A place picked by hand meanwhile wins.
    if (!mounted || !_locating) return;
    if (position == null) {
      setState(() {
        _locating = false;
        _locationFailed = true;
      });
      return;
    }
    await _setLocation(nearestCity(position.$1, position.$2) ?? allIndia);
  }

  Future<void> _pickPlace() async {
    final place = await showPlacePicker(
      context,
      strings: AppStrings(_language),
      current: _location,
    );
    if (place != null && mounted) await _setLocation(place);
  }

  Future<void> _setLocation(String place) async {
    setState(() {
      _locating = false;
      _locationFailed = false;
      _location = place;
    });
    if (stateOf(place) != null) await _setLanguage(languageForPlace(place));
  }

  Future<void> _setLanguage(String language) async {
    // The letters first, so the page changes in one go.
    await loadLanguageFonts(languageCodeForDisplay(language))
        .timeout(const Duration(seconds: 4), onTimeout: () {});
    if (mounted) setState(() => _language = language);
  }

  Future<void> _finish() async {
    setState(() => _finishing = true);
    await widget.onDone(
      ReaderPrefs(
        language: _language,
        location: _location ?? allIndia,
        topics: _topics,
        welcomed: true,
      ),
    );
    if (mounted) setState(() => _finishing = false);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(_language);
    final first = PulseAuth.isSignedIn ? 1 : 0;
    return PopScope(
      canPop: _step <= first,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_step - 1);
      },
      child: _step == 0
          ? _startStep(strings)
          : Scaffold(
              body: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: switch (_step) {
                      1 => _placeStep(strings, canGoBack: first == 0),
                      _ => _topicStep(strings),
                    },
                  ),
                ),
              ),
            ),
    );
  }

  Widget _startStep(AppStrings strings) {
    final theme = Theme.of(context);
    const soft = Color(0xFFD6D3D1);
    return Scaffold(
      backgroundColor: wallColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          NewsWall(cards: widget.stories, language: _language),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 110, 24, 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: Image.asset(
                                'assets/branding/logo.png',
                                width: 36,
                                height: 36,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'InstaNews',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontSize: 21,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          strings.t('start_title'),
                          style: _titleStyle(theme)
                              ?.copyWith(color: Colors.white, fontSize: 30),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          strings.t('start_sub'),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: soft,
                          ),
                        ),
                        const SizedBox(height: 22),
                        GoogleButton(
                          label: strings.continueGoogle,
                          onPressed: _signingIn ? null : _google,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _darkButton(
                                strings.t('sign_up'),
                                () => openAccountPage(context, _language),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _darkButton(
                                strings.t('log_in'),
                                () => openAccountPage(
                                  context,
                                  _language,
                                  signUp: false,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () => _goTo(1),
                          style: TextButton.styleFrom(
                            foregroundColor: soft,
                            minimumSize: const Size(48, 48),
                          ),
                          child: Text(strings.t('continue_guest')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.stories.isNotEmpty)
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Photo credits',
                  onPressed: () => showWallCredits(context, widget.stories),
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: Color(0xCCFFFFFF),
                    shadows: [Shadow(blurRadius: 6)],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _darkButton(String label, VoidCallback onPressed) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      backgroundColor: const Color(0x1FFFFFFF),
      side: const BorderSide(color: Color(0x66FFFFFF)),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );

  Widget _placeStep(AppStrings strings, {required bool canGoBack}) {
    final theme = Theme.of(context);
    final location = _location;
    return _stepLayout(
      step: 1,
      onBack: canGoBack ? () => _goTo(0) : null,
      title: strings.t('where_title'),
      subtitle: strings.t('where_sub'),
      action: strings.t('next'),
      onAction: location == null ? null : () => _goTo(2),
      children: [
        OutlinedButton.icon(
          onPressed: _locating ? null : _useMyLocation,
          icon: _locating
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.my_location_rounded, size: 20),
          label: Text(strings.t('use_location')),
        ),
        if (_locationFailed) ...[
          const SizedBox(height: 8),
          Text(
            strings.t('location_failed'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        _PlaceField(
          label: location == null
              ? strings.t('choose_state')
              : placeLabel(location, strings),
          chosen: location != null,
          onTap: _pickPlace,
        ),
        const SizedBox(height: 8),
        Text(strings.t('location_private'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 28),
        Text(strings.t('language'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final language in appLanguages)
              ChoiceChip(
                label: Text(language),
                labelStyle: languageNameStyle.copyWith(
                  fontSize: 14,
                  color: language == _language
                      ? theme.colorScheme.surface
                      : theme.colorScheme.onSurface,
                ),
                selectedColor: theme.colorScheme.onSurface,
                checkmarkColor: theme.colorScheme.surface,
                selected: language == _language,
                onSelected: (_) => unawaited(_setLanguage(language)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _topicStep(AppStrings strings) => _stepLayout(
    step: 2,
    onBack: () => _goTo(1),
    title: strings.t('topics_title'),
    subtitle: strings.t('topics_sub'),
    action: strings.t('start_reading'),
    onAction: _topics.isEmpty || _finishing ? null : _finish,
    children: [
      TopicList(
        selected: _topics,
        strings: strings,
        onChanged: (topics) => setState(() => _topics = topics),
      ),
    ],
  );

  TextStyle? _titleStyle(ThemeData theme) =>
      theme.textTheme.headlineMedium?.copyWith(
        fontSize: 26,
        // Indian scripts stack marks above and below the letters.
        height: languageCodeForDisplay(_language) == 'en' ? 1.25 : 1.5,
      );

  Widget _stepLayout({
    required int step,
    required VoidCallback? onBack,
    required String title,
    required String subtitle,
    required String action,
    required VoidCallback? onAction,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                if (onBack != null)
                  BackButton(onPressed: onBack)
                else
                  const SizedBox(width: 16),
                const Spacer(),
                Text('$step / 2', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(step),
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Text(title, style: _titleStyle(theme)),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              ...children,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: FilledButton(
            onPressed: onAction,
            child: _finishing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(action),
          ),
        ),
      ],
    );
  }
}

/// `Hyderabad, Telangana`, `Telangana`, or the translated "All India".
String placeLabel(String place, AppStrings strings) {
  if (place == allIndia) return strings.t('all_india');
  final state = stateOf(place);
  return state == null || state == place ? place : '$place, $state';
}

class _PlaceField extends StatelessWidget {
  const _PlaceField({
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.colorScheme.onSurfaceVariant;
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: chosen ? ink : theme.dividerColor,
          width: chosen ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          Icons.location_on_rounded,
          color: chosen ? PulseColors.primary : sub,
        ),
        title: Text(
          label,
          style: TextStyle(
            color: ink,
            fontWeight: chosen ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        trailing: Icon(Icons.expand_more_rounded, color: sub),
      ),
    );
  }
}

/// The categories as large rows with check marks.
class TopicList extends StatelessWidget {
  const TopicList({
    super.key,
    required this.selected,
    required this.strings,
    required this.onChanged,
  });

  final Set<NewsCategory> selected;
  final AppStrings strings;
  final ValueChanged<Set<NewsCategory>> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    return Column(
      children: [
        for (final topic in realCategories)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: theme.colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: selected.contains(topic) ? ink : theme.dividerColor,
                  width: selected.contains(topic) ? 1.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: CheckboxListTile(
                value: selected.contains(topic),
                activeColor: ink,
                checkColor: theme.colorScheme.surface,
                checkboxShape: const CircleBorder(),
                secondary: Icon(categoryIcon(topic), color: ink),
                title: Text(
                  strings.categoryLabel(topic),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                ),
                onChanged: (on) => onChanged({
                  // Always in the app's own order.
                  for (final t in realCategories)
                    if (t == topic ? on! : selected.contains(t)) t,
                }),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lets the reader choose a state, or search for a city; with [allowOther]
/// any typed place. Null if dismissed.
Future<String?> showPlacePicker(
  BuildContext context, {
  required AppStrings strings,
  String? current,
  bool allowOther = false,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      _PlacePicker(strings: strings, current: current, allowOther: allowOther),
);

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({
    required this.strings,
    required this.allowOther,
    this.current,
  });

  /// Offers what the reader typed when no known place has that name.
  final bool allowOther;

  final AppStrings strings;
  final String? current;

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final typed = _query.trim();
    final found = searchPlaces(_query);
    final places = [
      ...found,
      if (widget.allowOther &&
          typed.length > 1 &&
          !found.any((p) => p.name.toLowerCase() == typed.toLowerCase()))
        (name: typed, state: null),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: widget.strings.t('search_place'),
                ),
              ),
            ),
            Expanded(
              child: places.isEmpty
                  ? Center(child: Text(widget.strings.nothingFoundFor(_query)))
                  : ListView.builder(
                      itemCount: places.length,
                      itemBuilder: (context, index) {
                        final (:name, :state) = places[index];
                        return ListTile(
                          title: Text(
                            name == allIndia
                                ? widget.strings.t('all_india')
                                : name,
                            style: TextStyle(color: ink),
                          ),
                          subtitle: state == null ? null : Text(state),
                          trailing: name == widget.current
                              ? Icon(Icons.check_rounded, color: ink)
                              : null,
                          onTap: () => Navigator.of(context).pop(name),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Changes the topics from the Profile page. Null if dismissed.
Future<Set<NewsCategory>?> showTopicPicker(
  BuildContext context, {
  required AppStrings strings,
  required Set<NewsCategory> current,
}) {
  var topics = current;
  return showModalBottomSheet<Set<NewsCategory>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t('topics_title'),
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              TopicList(
                selected: topics,
                strings: strings,
                onChanged: (value) => setSheet(() => topics = value),
              ),
              const SizedBox(height: 6),
              FilledButton(
                onPressed: topics.isEmpty
                    ? null
                    : () => Navigator.of(sheetContext).pop(topics),
                child: Text(strings.usernameSave),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
