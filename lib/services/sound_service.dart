import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Paper-turn sound on feed swipes (Way2News feel).
/// Failures are silent — a missing/blocked audio context must never
/// break scrolling.
class SoundService {
  SoundService._();

  static final SoundService instance = SoundService._();

  AudioPlayer? _player;
  DateTime _lastPlay = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> playPageTurn() async {
    final now = DateTime.now();
    if (now.difference(_lastPlay).inMilliseconds < 250) return;
    _lastPlay = now;
    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(AssetSource('sounds/page_turn.wav'));
    } catch (e) {
      debugPrint('page-turn sound skipped: $e');
    }
  }

  Future<void> dispose() async {
    try {
      await _player?.dispose();
    } catch (_) {}
    _player = null;
  }
}
