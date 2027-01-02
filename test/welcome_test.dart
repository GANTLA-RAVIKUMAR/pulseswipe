import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulseswipe/account_page.dart';
import 'package:pulseswipe/app_state.dart';
import 'package:pulseswipe/localization.dart';
import 'package:pulseswipe/main.dart';
import 'package:pulseswipe/models.dart';
import 'package:pulseswipe/news_wall.dart';
import 'package:pulseswipe/places.dart';
import 'package:pulseswipe/reader_prefs.dart';
import 'package:pulseswipe/recommendation.dart';
import 'package:pulseswipe/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewsCard _card(
  String id,
  NewsCategory category, {
  String headline = 'A story',
  List<String> tags = const [],
  String? location,
}) => NewsCard(
  id: id,
  category: category,
  headline: headline,
  summary: 'Summary',
  sourceTag: 'AI Digest',
  authorHandle: '@a',
  authorName: 'A',
  timeLabel: 'now',
  createdAt: DateTime.now(),
  vScore: 80,
  tags: tags,
  location: location,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('places', () {
    test('coordinates give the right state and language', () {
      String? languageAt(double lat, double lon) {
        final city = nearestCity(lat, lon);
        return city == null ? null : languageForPlace(city);
      }

      expect(nearestCity(17.44, 78.38), 'Hyderabad');
      expect(languageAt(17.44, 78.38), 'తెలుగు');
      expect(languageAt(16.99, 81.78), 'తెలుగు');
      expect(languageAt(13.05, 80.25), 'தமிழ்');
      expect(languageAt(12.93, 77.62), 'ಕನ್ನಡ');
      expect(languageAt(10.02, 76.31), 'മലയാളം');
      expect(languageAt(19.12, 72.85), 'मराठी');
      expect(languageAt(22.55, 88.35), 'বাংলা');
      expect(languageAt(28.65, 77.19), 'हिन्दी');
      expect(languageAt(51.5, -0.12), isNull);
    });

    test('every state language is one the app has', () {
      for (final state in stateNames) {
        expect(appLanguages, contains(languageForPlace(state)));
        expect(stateOf(state), state);
      }
    });

    test('stories are matched to the reader\u2019s area', () {
      final city = _card('1', NewsCategory.local, location: 'Hyderabad');
      final state = _card('2', NewsCategory.local, tags: ['telangana']);
      final other = _card('3', NewsCategory.local, location: 'Lucknow');
      final national = _card('4', NewsCategory.local, location: 'New Delhi');
      final sport = _card('5', NewsCategory.sports, location: 'Lucknow');
      expect(matchHome(city, 'Hyderabad'), HomeMatch.city);
      expect(matchHome(city, 'Telangana'), HomeMatch.state);
      expect(matchHome(state, 'Hyderabad'), HomeMatch.state);
      expect(matchHome(other, 'Hyderabad'), HomeMatch.elsewhere);
      expect(matchHome(national, 'Hyderabad'), HomeMatch.none);
      expect(matchHome(sport, 'Hyderabad'), HomeMatch.none);
      expect(matchHome(city, allIndia), HomeMatch.none);
    });
  });

  test('chosen topics and home news lead the feed', () {
    final profile = InterestProfile()
      ..location = 'Hyderabad'
      ..topics = {NewsCategory.local, NewsCategory.movies};
    final ranked = rankFeed(
      [
        _card('stock', NewsCategory.stock),
        _card('away', NewsCategory.local, location: 'Lucknow'),
        _card('movie', NewsCategory.movies),
        _card('home', NewsCategory.local, location: 'Warangal'),
      ],
      profile,
      seenIds: const {},
    );
    // Local news of another state is not the reader's own.
    expect(ranked.take(2).map((c) => c.id).toSet(), {'home', 'movie'});
  });

  test(
    'changing topics asks the feed to rank anew and is remembered',
    () async {
      final state = AppState();
      state.setTopics({NewsCategory.tech});
      state.setLocation('Kerala');
      expect(state.rankingVersion, 2);
      await Future<void>.delayed(Duration.zero);
      final saved = await ReaderPrefs.load();
      expect(saved.topics, {NewsCategory.tech});
      expect(saved.location, 'Kerala');
    },
  );

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    testWidgets('a new guest is welcomed at ${size.width}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const PulseSwipeApp(reader: ReaderPrefs()));
      await tester.pump();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.ensureVisible(find.text('Continue as guest'));
      await tester.pump();
      await tester.tap(find.text('Continue as guest'));
      await tester.pump();
      FilledButton action() =>
          tester.widget<FilledButton>(find.byType(FilledButton).last);
      expect(action().onPressed, isNull);

      // No position on this device: the reader is told and picks by hand.
      await tester.tap(find.text('Use my location'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Could not get your location'), findsOne);

      await tester.tap(find.text('Choose your state or city'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), 'waran');
      await tester.pump();
      await tester.tap(find.text('Warangal'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.text('Warangal, Telangana'), findsOneWidget);
      const telugu = AppStrings('తెలుగు');
      expect(find.text(telugu.t('where_title')), findsOneWidget);

      await tester.tap(find.text(telugu.t('next')));
      await tester.pump();
      expect(action().onPressed, isNull);
      await tester.tap(find.text(telugu.categoryLabel(NewsCategory.movies)));
      await tester.pump();
      await tester.tap(find.text(telugu.t('start_reading')));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text(telugu.navNews), findsWidgets);

      final saved = await ReaderPrefs.load();
      expect(saved.welcomed, isTrue);
      expect(saved.location, 'Warangal');
      expect(saved.language, 'తెలుగు');
      expect(saved.topics, {NewsCategory.movies});
    });
  }

  testWidgets('returning readers go straight to the news', (tester) async {
    await tester.pumpWidget(const PulseSwipeApp());
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  test('the start screen shows varied, cheerful stories with photos', () {
    NewsCard story(String id, NewsCategory category, String headline) =>
        NewsCard(
          id: id,
          category: category,
          headline: headline,
          summary: 'Summary',
          sourceTag: 'AI Digest',
          authorHandle: '@a',
          authorName: 'A',
          timeLabel: 'now',
          createdAt: DateTime.now(),
          vScore: 80,
          tags: const [],
          imageUrl: id == 'plain' ? null : 'https://example.org/$id.webp',
        );
    final picked = wallStories([
      story('grim', NewsCategory.local, 'Two killed in bus accident'),
      story('plain', NewsCategory.local, 'Metro opens'),
      story('l1', NewsCategory.local, 'Park opens'),
      story('s1', NewsCategory.sports, 'India wins'),
      story('s2', NewsCategory.sports, 'Final tonight'),
      story('s3', NewsCategory.sports, 'New captain'),
    ]);
    expect(picked.map((c) => c.id), ['l1', 's1', 's2']);
  });

  for (final language in const ['English', 'தமிழ்']) {
    testWidgets('sign up checks the form in $language', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final strings = AppStrings(language);
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: AccountPage(language: language),
        ),
      );
      final submit = find.widgetWithText(
        FilledButton,
        strings.t('create_account'),
      );
      Future<void> press() async {
        await tester.ensureVisible(submit);
        await tester.pump();
        await tester.tap(submit);
        await tester.pump();
      }

      await tester.enterText(find.byType(TextField).at(1), '1x');
      await tester.enterText(find.byType(TextField).at(2), 'short');
      await press();
      expect(find.text(strings.t('username_bad')), findsOneWidget);
      expect(find.text(strings.t('password_short')), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(1), 'sita.reddy');
      await tester.enterText(find.byType(TextField).at(2), 'longenough1');
      await press();
      await tester.pump();
      // No server in tests: the form stays, with a plain message.
      expect(find.text(strings.t('try_later')), findsOneWidget);

      final toLogIn = find.text(strings.t('have_account'));
      await tester.ensureVisible(toLogIn);
      await tester.pump();
      await tester.tap(toLogIn);
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }
}
