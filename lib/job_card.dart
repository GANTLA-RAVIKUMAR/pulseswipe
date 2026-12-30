// Job openings: the facts as a short table instead of a paragraph, and the
// button to the official site.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'localization.dart';
import 'models.dart';

/// `05/01/2027`: the same in every app language.
String formatJobDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// Headline and job facts, complete within [maxHeight]: text shrinks first,
/// then long values are cut (the source page shows them in full).
class JobDetails extends StatelessWidget {
  const JobDetails({
    super.key,
    required this.card,
    required this.job,
    required this.language,
    this.maxHeight = double.infinity,
  });

  final NewsCard card;
  final JobInfo job;
  final String language;
  final double maxHeight;

  static const double _rowGap = 5;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings(language);
    final latin = strings.code == 'en';
    final scaler = MediaQuery.textScalerOf(context);

    return TranslatedBuilder(
      texts: card.displayTexts,
      language: language,
      builder: (context, texts) => LayoutBuilder(
        builder: (context, constraints) {
          final notice = strings.t('see_notice');
          final rows = [
            (strings.t('job_role'), texts[1]),
            (strings.t('vacancies'), job.vacancies?.toString() ?? notice),
            (
              strings.t('eligibility'),
              job.eligibility == null ? notice : texts[2],
            ),
            (
              strings.t('start_date'),
              job.startDate == null ? notice : formatJobDate(job.startDate!),
            ),
            (strings.t('last_date'), formatJobDate(job.lastDate)),
            (strings.t('fee'), job.fee == null ? notice : texts.last),
          ];

          Size measure(String text, TextStyle style, double width, int? lines) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: lines,
              ellipsis: lines == null ? null : '\u2026',
            )..layout(maxWidth: width);
            final size = painter.size;
            painter.dispose();
            return size;
          }

          final width = constraints.maxWidth;
          late TextStyle headline, label, value;
          late double labelWidth;
          int? lines;
          var fits = false;
          for (final (headlineSize, size, maxLines) in const [
            (21.0, 15.0, null),
            (20.0, 14.5, null),
            (19.0, 14.0, null),
            (18.0, 13.5, null),
            (18.0, 13.5, 2),
            (17.0, 13.0, 2),
            (17.0, 13.0, 1),
          ]) {
            lines = maxLines;
            headline = theme.textTheme.headlineMedium!.copyWith(
              fontSize: headlineSize,
              height: latin ? 1.25 : 1.4,
              letterSpacing: latin ? null : 0,
            );
            value = theme.textTheme.bodyLarge!.copyWith(
              fontSize: size,
              height: latin ? 1.35 : 1.45,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            );
            label = value.copyWith(
              fontWeight: FontWeight.w400,
              color: theme.colorScheme.onSurfaceVariant,
            );
            labelWidth = math.min(
              width * 0.42,
              rows
                      .map((r) => measure(r.$1, label, width, 1).width)
                      .reduce(math.max) +
                  16,
            );
            var height = measure(texts[0], headline, width, 2).height + 8;
            for (final (name, text) in rows) {
              height +=
                  _rowGap +
                  math.max(
                    measure(name, label, labelWidth, 1).height,
                    measure(text, value, width - labelWidth, lines).height,
                  );
            }
            fits = height <= maxHeight;
            if (fits) break;
          }

          final table = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                texts[0],
                style: headline,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              for (final (name, text) in rows)
                Padding(
                  padding: const EdgeInsets.only(top: _rowGap),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: labelWidth,
                        child: Text(
                          name,
                          style: label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          text,
                          style: value,
                          maxLines: lines,
                          overflow: lines == null
                              ? null
                              : TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
          if (fits) return table;
          // Very short screens (landscape): all facts, smaller.
          return SizedBox(
            height: math.max(40, maxHeight),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: table),
            ),
          );
        },
      ),
    );
  }
}

/// Opens the official application page (or site, for offline applications).
class ApplyButton extends StatelessWidget {
  const ApplyButton({super.key, required this.job, required this.language});

  final JobInfo job;
  final String language;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        var opened = false;
        try {
          opened = await launchUrlString(
            job.applyUrl,
            mode: LaunchMode.externalApplication,
          );
        } catch (e) {
          debugPrint('Apply link failed: $e');
        }
        if (!opened) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Could not open the official site')),
          );
        }
      },
      icon: const Icon(Icons.open_in_new_rounded, size: 18),
      label: Text(
        AppStrings(language).t(job.online ? 'apply_now' : 'official_site'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
    );
  }
}
