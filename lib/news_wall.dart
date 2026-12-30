// The start screen's background: slowly moving columns of news cards with
// today's real headlines, so a newcomer sees at once what the app is.

import 'package:flutter/material.dart';

import 'card_photo.dart';
import 'localization.dart';
import 'models.dart';

/// Dark tone the wall fades into; also behind the start screen's text.
const Color wallColor = Color(0xFF0C0A09);

// A first screen is no place for these.
final RegExp _grim = RegExp(
  r'\b(dead|die[sd]?|death|kill\w*|murder\w*|rape\w*|blast|bomb\w*|shoot\w*|'
  r'shot|attack\w*|suicide|crash\w*|accident|assault\w*|arrest\w*|abus\w*|'
  r'violence|war|terror\w*|injur\w*|victim\w*|funeral|massacre|hoarding\w*)\b',
  caseSensitive: false,
);

/// The newest stories with a photo for the wall, categories taking turns.
List<NewsCard> wallStories(List<NewsCard> cards) {
  final photos = <String>{};
  final lanes = [
    for (final category in realCategories)
      [
        for (final card in cards)
          if (card.category == category &&
              isFeedFresh(card) &&
              (card.imageUrl ?? '').isNotEmpty &&
              !_grim.hasMatch('${card.headline} ${card.summary}') &&
              photos.add(card.imageUrl!))
            card,
      ],
  ];
  return [
    for (var i = 0; i < 2; i++)
      for (final lane in lanes)
        if (i < lane.length) lane[i],
  ];
}

class NewsWall extends StatefulWidget {
  const NewsWall({super.key, required this.cards, required this.language});

  /// From [wallStories].
  final List<NewsCard> cards;
  final String language;

  @override
  State<NewsWall> createState() => _NewsWallState();
}

class _NewsWallState extends State<NewsWall>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 70),
  );

  /// Three columns of up to four stories.
  late final List<List<NewsCard>> _columns = [
    for (var i = 0; i < 3; i++)
      [for (var k = i; k < widget.cards.length; k += 3) widget.cards[k]],
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ColoredBox(
        color: wallColor,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The start screen's text and buttons take the lowest 350 px.
            final text = (1 - 350 / constraints.maxHeight).clamp(0.2, 0.8);
            final tile = (constraints.maxWidth * 0.44).clamp(140.0, 230.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    child: Transform.rotate(
                      angle: -0.12,
                      child: SizedBox(
                        width: tile * 3 + 20,
                        height: constraints.maxHeight * 1.3,
                        child: Row(
                          children: [
                            for (var i = 0; i < _columns.length; i++) ...[
                              if (i > 0) const SizedBox(width: 10),
                              SizedBox(width: tile, child: _column(i, tile)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [
                        Color(0x400C0A09),
                        Color(0x260C0A09),
                        Color(0xE60C0A09),
                        wallColor,
                      ],
                      stops: [0, text * 0.45, text, text + 0.1],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _column(int index, double width) {
    // Without stories (no connection) the wall is plain dark.
    if (_columns[index].isEmpty) return const SizedBox.shrink();
    final height = width * 4 / 3;
    const gap = 10.0;
    final round = (height + gap) * _columns[index].length;
    final tiles = OverflowBox(
      alignment: Alignment.topCenter,
      maxHeight: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Enough rounds to cover tall screens while one scrolls past.
          for (var i = 0; i < (_columns[index].length < 3 ? 6 : 4); i++)
            for (final card in _columns[index])
              Padding(
                padding: const EdgeInsets.only(bottom: gap),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: _tile(card),
                ),
              ),
        ],
      ),
    );
    return AnimatedBuilder(
      animation: _drift,
      child: RepaintBoundary(child: tiles),
      builder: (context, child) {
        // Neighbouring columns move in opposite directions.
        final along = index.isOdd ? 1 - _drift.value : _drift.value;
        return Transform.translate(
          offset: Offset(0, -along * round - index * 40),
          child: child,
        );
      },
    );
  }

  Widget _tile(NewsCard card) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Stack(
      fit: StackFit.expand,
      children: [
        CardPhoto(
          url: card.imageUrl!,
          fallback: const ColoredBox(color: Color(0xFF292524)),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0xD9000000)],
              stops: [0.35, 0.8],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings(widget.language).categoryLabel(card.category),
                style: const TextStyle(
                  color: Color(0xFFFCA5A5),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              TranslatedText(
                card.headline,
                language: widget.language,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge!
                    .copyWith(color: Colors.white, fontSize: 14, height: 1.2),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Names the photographers of the wall's pictures, as their licences ask.
void showWallCredits(BuildContext context, List<NewsCard> cards) {
  showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          for (final card in cards)
            if ((card.imageCredit ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(card.imageCredit!),
              ),
        ],
      ),
    ),
  );
}
