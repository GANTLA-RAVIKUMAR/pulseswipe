import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulseswipe/app_state.dart';
import 'package:pulseswipe/feed_page.dart';
import 'package:pulseswipe/job_card.dart';
import 'package:pulseswipe/models.dart';
import 'package:pulseswipe/services/news_repository.dart';
import 'package:pulseswipe/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewsCard _job({Map<String, dynamic> changes = const {}}) =>
    SupabaseNewsRepository.cardFromRow({
      'id': 'job-1',
      'category': 'jobs',
      'headline': 'Railway Hiring for 35600 Level 1 Track Maintainer Posts',
      'summary': 'Railway Recruitment Board is hiring.',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'source_url': 'https://example.org/story',
      'job': {
        'role': 'Track Maintainer, Pointsman, Assistant and more',
        'vacancies': 35600,
        'eligibility':
            '10th pass with ITI or apprenticeship certificate; '
            'age 18 to 33 years on 1 January 2027',
        'start_date': '2027-01-05',
        'last_date': '2099-02-03',
        'fee': 'General and OBC \u20b9500, others \u20b9250 (refundable)',
        'online': true,
        'apply_url': 'https://www.rrbapply.gov.in/',
        ...changes,
      },
    });

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a job leaves the feed the day after its last date', () {
    final card = _job(changes: {'last_date': '2027-02-03'});
    expect(card.job!.isClosed(now: DateTime(2027, 2, 3, 23)), isFalse);
    expect(card.job!.isClosed(now: DateTime(2027, 2, 4)), isTrue);
  });

  test('jobs without a last date or a web link are not shown as jobs', () {
    expect(_job(changes: {'last_date': null}).job, isNull);
    expect(_job(changes: {'apply_url': 'javascript:alert(1)'}).job, isNull);
  });

  for (final size in const [
    Size(390, 700),
    Size(360, 640),
    Size(320, 488),
    Size(844, 310),
  ]) {
    testWidgets('all job facts fit at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final card = _job(changes: {'start_date': null});
      await tester.pumpWidget(
        MaterialApp(
          theme: PulseTheme.data(),
          home: Scaffold(
            body: NewsCardView(
              photoOnly: ValueNotifier(false),
              card: card,
              state: AppState(initialCards: [card]),
            ),
          ),
        ),
      );
      await tester.pump();
      for (final text in [
        'Vacancies',
        '35600',
        'Eligibility',
        'Start date',
        'See official notice',
        'Last date',
        '03/02/2099',
        'Fee',
        'Apply',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });
  }

  testWidgets('the source page shows the facts and a warning', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PulseTheme.data(),
        home: SourcePage(card: _job()),
      ),
    );
    await tester.pump();
    expect(find.byType(JobDetails), findsOneWidget);
    expect(find.text('05/01/2027'), findsOneWidget);
    await tester.scrollUntilVisible(find.byType(ApplyButton), 200);
    expect(find.textContaining('Check the official notice'), findsOneWidget);
  });
}
