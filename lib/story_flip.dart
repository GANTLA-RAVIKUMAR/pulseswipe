// Vertical 3D page flip for the story deck (Flipboard / Way2News feel).
//
// The page folds at a horizontal line through its middle. Going forward the
// lower half lifts and folds over the upper one; going back it unfolds. The
// position is one number: 2.0 is story 2 at rest, 2.25 is story 2 with its
// lower half lifted 45 degrees, 2.75 is story 3's upper half coming down.

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Builds one full-size story. [textScroll] drives the story's own text
/// when it is too long for the screen.
typedef StoryBuilder = Widget Function(
  BuildContext context,
  int index,
  ScrollController textScroll,
);

class StoryFlipController {
  _StoryFlipState? _deck;

  bool get isAttached => _deck != null;

  /// Current position; fractional while a page is turning.
  double get page => _deck?._position.value ?? 0;

  /// The story at rest, or the one the deck is settling on.
  int get target => _deck?._target ?? 0;

  /// Turns to [index] with the flip animation.
  void flipTo(int index) => _deck?._flipTo(index);

  /// Shows [index] immediately.
  void jumpTo(int index) => _deck?._jumpTo(index);

  /// Scrolls the current story's text by [delta]; false when it is already
  /// at that end (or fits the screen).
  bool scrollText(double delta) => _deck?._scrollText(delta) ?? false;
}

class StoryFlip extends StatefulWidget {
  const StoryFlip({
    super.key,
    required this.controller,
    required this.itemCount,
    required this.idOf,
    required this.pageBuilder,
    required this.faceBuilder,
    this.onSettled,
  });

  final StoryFlipController controller;
  final int itemCount;

  /// Stable identity of the story at an index.
  final String Function(int index) idOf;

  /// The interactive story shown at rest.
  final StoryBuilder pageBuilder;

  /// The same story as shown on the turning halves (never interactive).
  final StoryBuilder faceBuilder;

  /// Called once a different story has come to rest.
  final ValueChanged<int>? onSettled;

  @override
  State<StoryFlip> createState() => _StoryFlipState();
}

enum _Drag { none, text, flip }

class _StoryFlipState extends State<StoryFlip>
    with SingleTickerProviderStateMixin {
  /// Share of the deck height a finger travels for one whole page.
  static const double _travel = 0.6;

  /// Pixels per second from which a release counts as a flick.
  static const double _flingVelocity = 200;

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
  );
  final Map<String, ScrollController> _textScrolls = {};

  int _settled = 0;
  int _target = 0;
  double _height = 1;
  _Drag _drag = _Drag.none;

  /// The current touch took over a page that was still turning.
  bool _caughtMidAir = false;

  // The movement of the current touch, for [_releaseVelocity].
  final Stopwatch _touch = Stopwatch();
  Duration _lastMove = Duration.zero;
  double _moved = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._deck = this;
  }

  @override
  void didUpdateWidget(StoryFlip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller._deck == this) oldWidget.controller._deck = null;
      widget.controller._deck = this;
    }
    final last = math.max(0, widget.itemCount - 1);
    if (_target > last || _settled > last) {
      _position.stop();
      _target = _settled = last;
      _position.value = last.toDouble();
      _drag = _Drag.none;
    }
  }

  @override
  void dispose() {
    if (widget.controller._deck == this) widget.controller._deck = null;
    _position.dispose();
    for (final scroll in _textScrolls.values) {
      scroll.dispose();
    }
    super.dispose();
  }

  // -- Text of the current story ---------------------------------------------

  ScrollController _textScroll(int index, String part) {
    final id = widget.idOf(index);
    return _textScrolls.putIfAbsent('$part|$id', () {
      // A page that comes to rest continues from the offset its faces show.
      final face = _textScrolls['top|$id'];
      final offset = part == 'page' && face != null && face.hasClients
          ? face.offset
          : 0.0;
      return ScrollController(initialScrollOffset: offset);
    });
  }

  ScrollPosition? get _pageText {
    if (_settled >= widget.itemCount) return null;
    final scroll = _textScrolls['page|${widget.idOf(_settled)}'];
    return scroll != null && scroll.hasClients ? scroll.position : null;
  }

  bool _scrollText(double delta) {
    final text = _pageText;
    if (text == null || _position.isAnimating) return false;
    final to = (text.pixels + delta).clamp(
      text.minScrollExtent,
      text.maxScrollExtent,
    );
    if ((to - text.pixels).abs() < 1) return false;
    text.jumpTo(to);
    return true;
  }

  /// The turning halves must show the text exactly as the reader left it.
  void _matchFacesToPage() {
    final text = _pageText;
    if (text == null) return;
    for (final part in const ['top', 'bottom']) {
      final face = _textScrolls['$part|${widget.idOf(_settled)}'];
      if (face != null && face.hasClients) face.jumpTo(text.pixels);
    }
  }

  void _dropUnusedScrolls(Set<String> used) {
    final unused = _textScrolls.keys.where((k) => !used.contains(k)).toList();
    if (unused.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final key in unused) {
        final scroll = _textScrolls[key];
        if (scroll == null || scroll.hasClients) continue;
        _textScrolls.remove(key);
        scroll.dispose();
      }
    });
  }

  // -- Movement --------------------------------------------------------------

  int _validIndex(int index) =>
      math.max(0, math.min(index, widget.itemCount - 1));

  void _settle() {
    if (!mounted || _settled == _target) return;
    setState(() => _settled = _target);
    widget.onSettled?.call(_settled);
  }

  void _jumpTo(int index) {
    _position.stop();
    _drag = _Drag.none;
    final to = _validIndex(index);
    _position.value = to.toDouble();
    if (_settled == to && _target == to) return;
    setState(() => _target = _settled = to);
  }

  void _flipTo(int index) {
    final to = _validIndex(index);
    if (!_position.isAnimating && _drag != _Drag.flip) _matchFacesToPage();
    _target = to;
    final distance = (to - _position.value).abs();
    if (distance == 0) return _settle();
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = to.toDouble();
      return _settle();
    }
    _position
        .animateTo(
          to.toDouble(),
          duration: Duration(
            milliseconds: (180 + 300 * math.min(distance, 1)).round(),
          ),
          curve: Curves.easeOutCubic,
        )
        // Not reached when a new touch takes over mid-way.
        .whenComplete(() {
          if (_position.value == to) _settle();
        });
  }

  /// Flutter reports 0 when the last movement came over 40 ms before the
  /// release, which on a busy phone swallows real flicks. Then the average
  /// of the whole swipe decides, unless the finger had stopped.
  double _releaseVelocity(DragEndDetails details) {
    final reported = details.primaryVelocity ?? 0;
    final elapsed = _touch.elapsed;
    if (reported != 0 ||
        elapsed - _lastMove > const Duration(milliseconds: 120)) {
      return reported;
    }
    return _moved / math.max(elapsed.inMilliseconds, 1) * 1000;
  }

  void _onDragStart(DragStartDetails details) {
    _touch
      ..reset()
      ..start();
    _lastMove = Duration.zero;
    _moved = 0;
    _caughtMidAir = _position.isAnimating || _position.value != _settled;
    if (_caughtMidAir) {
      // Catch the page mid-air; the turn already decided on counts.
      _position.stop();
      _settle();
      _drag = _Drag.flip;
      return;
    }
    _drag = _Drag.none;
    final text = _pageText;
    final box = text?.context.storageContext.findRenderObject();
    if (text != null && box is RenderBox && box.attached) {
      final area = box.localToGlobal(Offset.zero) & box.size;
      if (text.maxScrollExtent > 1 && area.contains(details.globalPosition)) {
        _drag = _Drag.text;
      }
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    var delta = details.primaryDelta ?? 0;
    if (delta != 0) _lastMove = _touch.elapsed;
    _moved += delta;
    if (_drag == _Drag.text) {
      final text = _pageText;
      if (text != null) {
        final wanted = text.pixels - delta;
        final to = wanted.clamp(text.minScrollExtent, text.maxScrollExtent);
        if (to != text.pixels) text.jumpTo(to);
        if (wanted == to) return;
        // The text has ended: the rest of the movement turns the page.
        delta = to - wanted;
      }
      _drag = _Drag.none;
    }
    if (_drag == _Drag.none) {
      _matchFacesToPage();
      _drag = _Drag.flip;
    }
    final lowest = math.max(0, _settled - 1);
    final highest = math.min(widget.itemCount - 1, _settled + 1);
    _position.value = (_position.value - delta / (_height * _travel)).clamp(
      math.min(lowest.toDouble(), _position.value),
      math.max(highest.toDouble(), _position.value),
    );
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = _releaseVelocity(details);
    if (_drag == _Drag.text) {
      final text = _pageText;
      if (text != null && velocity.abs() > 50) {
        text.animateTo(
          (text.pixels - velocity * 0.25).clamp(
            text.minScrollExtent,
            text.maxScrollExtent,
          ),
          duration: const Duration(milliseconds: 350),
          curve: Curves.decelerate,
        );
      }
    } else if (_drag == _Drag.flip) {
      final moved = _position.value - _settled;
      final direction = moved.sign.toInt();
      final along = -velocity * direction;
      if (_caughtMidAir && velocity.abs() > _flingVelocity) {
        // Flicking on while the previous page is still landing.
        _flipTo(_settled - velocity.sign.toInt());
      } else {
        final turn =
            along > _flingVelocity ||
            (moved.abs() >= 0.5 && along > -_flingVelocity);
        _flipTo(turn ? _settled + direction : _settled);
      }
    }
    _drag = _Drag.none;
  }

  void _onDragCancel() {
    if (_drag == _Drag.flip) _flipTo(_settled);
    _drag = _Drag.none;
  }

  // -- Painting --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _height = constraints.maxHeight;
        final half = (_height / 2).roundToDouble();
        final used = <String>{};
        ScrollController scrollFor(int index, String part) {
          used.add('$part|${widget.idOf(index)}');
          return _textScroll(index, part);
        }

        // Neighbours are built ahead of the touch, so a turn starts without
        // a hitch and never uncovers an empty page.
        final faces = <int, (Widget, Widget)>{
          for (var i = _settled - 1; i <= _settled + 1; i++)
            if (i >= 0 && i < widget.itemCount)
              i: (
                _Half(
                  top: true,
                  fullHeight: _height,
                  child: widget.faceBuilder(context, i, scrollFor(i, 'top')),
                ),
                _Half(
                  top: false,
                  fullHeight: _height,
                  child: widget.faceBuilder(context, i, scrollFor(i, 'bottom')),
                ),
              ),
        };
        final page = KeyedSubtree(
          key: ValueKey('page|${widget.idOf(_settled)}'),
          child: RepaintBoundary(
            child: widget.pageBuilder(
              context,
              _settled,
              scrollFor(_settled, 'page'),
            ),
          ),
        );
        _dropUnusedScrolls(used);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: _onDragStart,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          onVerticalDragCancel: _onDragCancel,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _position,
              builder: (context, _) => _buildDeck(half, faces, page),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDeck(
    double half,
    Map<int, (Widget, Widget)> faces,
    Widget page,
  ) {
    final value = _position.value;
    final resting = value == _settled;
    final under = value.floor();
    final turned = value - under;
    // First half of a turn: the old lower half rises. Second half: the new
    // upper half comes down.
    final rising = turned < 0.5;

    Widget place(int index, bool top) {
      final isFlap =
          !resting &&
          (rising ? !top && index == under : top && index == under + 1);
      final isFlat = !resting && (top ? index == under : index == under + 1);
      final angle = !isFlap
          ? 0.0
          : (top ? (1 - turned) * math.pi : -turned * math.pi);
      // Light falls from above: the flap dims towards upright, and shades
      // the page it is about to cover or has just uncovered.
      final shade = isFlap
          ? 0.16 * math.sin(turned * math.pi)
          : isFlat && top
          ? 0.2 * math.max(0, 2 * turned - 1)
          : isFlat
          ? 0.2 * math.max(0, 1 - 2 * turned)
          : 0.0;
      return Positioned(
        key: ValueKey('${top ? 'top' : 'bottom'}|${widget.idOf(index)}'),
        top: top ? 0 : half,
        bottom: top ? null : 0,
        height: top ? half : null,
        left: 0,
        right: 0,
        child: Offstage(
          offstage: !isFlap && !isFlat,
          child: Transform(
            alignment: top ? Alignment.bottomCenter : Alignment.topCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0007)
              ..rotateX(angle),
            child: Stack(
              fit: StackFit.expand,
              children: [
                top ? faces[index]!.$1 : faces[index]!.$2,
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: shade),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // The flap is painted last, above both flat halves.
    final flap = rising ? (under, false) : (under + 1, true);
    final order = [
      for (final index in faces.keys) ...[(index, true), (index, false)],
    ]..sort((a, b) => (a == flap ? 1 : 0) - (b == flap ? 1 : 0));
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final (index, top) in order) place(index, top),
        Offstage(offstage: !resting, child: page),
      ],
    );
  }
}

/// The upper or lower half of a full-size story.
class _Half extends StatelessWidget {
  const _Half({
    required this.top,
    required this.fullHeight,
    required this.child,
  });

  final bool top;
  final double fullHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: OverflowBox(
        alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
        minHeight: fullHeight,
        maxHeight: fullHeight,
        child: RepaintBoundary(child: child),
      ),
    );
  }
}
