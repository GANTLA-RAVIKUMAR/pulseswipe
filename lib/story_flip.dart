// Vertical 3D page flip for the story deck (Flipboard / Way2News feel).
//
// The page folds at a horizontal line through its middle. Going forward the
// lower half lifts and folds over the upper one; going back it unfolds. The
// position is one number: 2.0 is story 2 at rest, 2.25 is story 2 with its
// lower half lifted 45 degrees, 2.75 is story 3's upper half coming down.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Builds one full-size story.
typedef StoryBuilder = Widget Function(BuildContext context, int index);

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
    this.onRefresh,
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

  /// Pulling the first story down and letting go calls this; the sign stays
  /// until it completes. Without it the first story does not move.
  final Future<void> Function()? onRefresh;

  @override
  State<StoryFlip> createState() => _StoryFlipState();
}

class _StoryFlipState extends State<StoryFlip>
    with SingleTickerProviderStateMixin {
  /// Share of the deck height a finger travels for one whole page.
  static const double _travel = 0.6;

  /// Pixels per second from which a release counts as a flick.
  static const double _flingVelocity = 200;

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
  );

  int _settled = 0;
  int _target = 0;
  double _height = 1;
  bool _dragging = false;

  /// Finger travel, in pixels, from which letting go refreshes.
  static const double _pullToRefresh = 110;

  /// How far the first story has been pulled down.
  final ValueNotifier<double> _pull = ValueNotifier(0);
  bool _refreshing = false;

  Future<void> _release() async {
    final refresh = _pull.value >= _pullToRefresh && !_refreshing;
    if (!refresh) {
      _pull.value = 0;
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _refreshing = true);
    _pull.value = 0;
    try {
      await widget.onRefresh!();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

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
      _dragging = false;
    }
  }

  @override
  void dispose() {
    if (widget.controller._deck == this) widget.controller._deck = null;
    _position.dispose();
    _pull.dispose();
    super.dispose();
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
    _dragging = false;
    final to = _validIndex(index);
    _position.value = to.toDouble();
    if (_settled == to && _target == to) return;
    setState(() => _target = _settled = to);
  }

  void _flipTo(int index) {
    final to = _validIndex(index);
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
    }
    _dragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final delta = details.primaryDelta ?? 0;
    if (delta != 0) _lastMove = _touch.elapsed;
    _moved += delta;
    if (widget.onRefresh != null &&
        !_refreshing &&
        _settled == 0 &&
        _position.value == 0 &&
        (delta > 0 || _pull.value > 0)) {
      _pull.value = math.max(0, _pull.value + delta);
      return;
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
    if (_pull.value > 0) {
      _release();
    } else if (_dragging) {
      final from = _settled;
      final moved = _position.value - from;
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
      // Felt as the finger lets go, when the page is sure to turn.
      if (_target != from) HapticFeedback.mediumImpact();
    }
    _dragging = false;
  }

  void _onDragCancel() {
    if (_dragging) _flipTo(_settled);
    _dragging = false;
    _pull.value = 0;
  }

  // -- Painting --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _height = constraints.maxHeight;
        final half = (_height / 2).roundToDouble();
        // Neighbours are built ahead of the touch, so a turn starts without
        // a hitch and never uncovers an empty page.
        final faces = <int, (Widget, Widget)>{
          for (var i = _settled - 1; i <= _settled + 1; i++)
            if (i >= 0 && i < widget.itemCount)
              i: (
                _Half(
                  top: true,
                  fullHeight: _height,
                  child: widget.faceBuilder(context, i),
                ),
                _Half(
                  top: false,
                  fullHeight: _height,
                  child: widget.faceBuilder(context, i),
                ),
              ),
        };
        final page = KeyedSubtree(
          key: ValueKey('page|${widget.idOf(_settled)}'),
          child: RepaintBoundary(child: widget.pageBuilder(context, _settled)),
        );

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

  /// The round arrow that follows the finger, then turns while loading.
  Widget _refreshSign() {
    return ValueListenableBuilder<double>(
      valueListenable: _pull,
      builder: (context, pull, _) {
        final progress = math.min(pull / _pullToRefresh, 1.0);
        if (pull == 0 && !_refreshing) return const SizedBox.shrink();
        return Positioned(
          top:
              MediaQuery.paddingOf(context).top +
              (_refreshing ? 64 : 12 + 52 * progress),
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: RefreshProgressIndicator(
                // Nearly closed when letting go is enough.
                value: _refreshing ? null : progress * 0.9,
                semanticsLabel: 'Refresh',
              ),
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
        if (widget.onRefresh != null) _refreshSign(),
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
