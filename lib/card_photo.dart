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

/// A story photo that fades in over a quiet dark surface. [fallback] (the
/// colour cover) appears only when the photo cannot be loaded at all, never
/// while it is still on its way.
class CardPhoto extends StatelessWidget {
  const CardPhoto({super.key, required this.url, required this.fallback});

  final String url;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: cardPhoto(url),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => fallback,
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
