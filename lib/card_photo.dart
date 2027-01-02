// Story photos: one provider everywhere, so a photo loaded once (feed,
// preload, profile, source page) is shown instantly everywhere else.

import 'dart:async';

import 'package:flutter/material.dart';

/// The photo at [url], decoded no larger than a phone screen needs.
ImageProvider cardPhoto(String url) =>
    ResizeImage(NetworkImage(url), width: 960);

/// Loads [url] into the image cache before any widget needs it. Gives up
/// quietly after [limit] so a slow photo never holds up the app.
Future<void> warmCardPhoto(
  String url, {
  Duration limit = const Duration(seconds: 2),
}) async {
  final done = Completer<void>();
  final stream = cardPhoto(url).resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  listener = ImageStreamListener((image, _) {
    image.dispose();
    finish();
  }, onError: (_, _) => finish());
  stream.addListener(listener);
  await done.future.timeout(limit, onTimeout: () {});
  stream.removeListener(listener);
}

/// A story photo that fades in over a quiet dark surface. A photo that does
/// not load (weak signal) is asked for again a few times; [fallback], the
/// colour cover, appears only when it never comes.
class CardPhoto extends StatefulWidget {
  const CardPhoto({super.key, required this.url, required this.fallback});

  final String url;
  final Widget fallback;

  /// Pauses before the second, third and fourth try.
  static const List<Duration> retries = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 8),
  ];

  @override
  State<CardPhoto> createState() => _CardPhotoState();
}

class _CardPhotoState extends State<CardPhoto> {
  int _tries = 0;
  bool _waiting = false;
  Timer? _timer;

  @override
  void didUpdateWidget(CardPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _timer?.cancel();
      _waiting = false;
      _tries = 0;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _retryLater() {
    if (_waiting) return;
    _waiting = true;
    _timer = Timer(CardPhoto.retries[_tries], () async {
      await cardPhoto(widget.url).evict();
      if (mounted) {
        setState(() {
          _waiting = false;
          _tries++;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Image(
      // A new widget for each try: a failed image does not load again.
      key: ValueKey(_tries),
      image: cardPhoto(widget.url),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) {
        if (_tries >= CardPhoto.retries.length) return widget.fallback;
        _retryLater();
        return const ColoredBox(
          color: Color(0xFF292524),
          child: SizedBox.expand(),
        );
      },
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return ColoredBox(
          color: const Color(0xFF292524),
          child: AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: const Duration(milliseconds: 180),
            child: SizedBox.expand(child: child),
          ),
        );
      },
    );
  }
}
