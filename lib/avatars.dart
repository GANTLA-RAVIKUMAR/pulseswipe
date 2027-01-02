// Profile pictures: twenty drawn avatars, or a photo the reader uploaded.
// The avatars are painted (avatar_art.dart), so there is nothing to download.

import 'dart:async';

import 'package:flutter/material.dart';

import 'avatar_art.dart';
import 'demo_data_generated.dart';
import 'services/supabase_client.dart';

const int avatarCount = 20;

// Looks for the invented sample reporters, so that their pictures suit their
// names. Real readers are never sorted like this: they start with a random
// avatar and choose for themselves.
const _womenNames = {
  'Sara', 'Jasleen', 'Sunita', 'Fatima', 'Divya', 'Geeta', 'Ira', 'Meera', //
  'Diya', 'Ayesha', 'Pooja', 'Anita', 'Zara', 'Lakshmi', 'Simran', 'Pallavi',
  'Preeti', 'Kavita', 'Myra', 'Priya', 'Prisha', 'Ananya', 'Seema', 'Deepa',
  'Shreya',
};
const _womenLooks = [2, 13, 4, 14, 9, 16, 15, 11, 17];
const _menLooks = [1, 18, 3, 12, 20, 7, 10, 19, 8];

Map<String, String> _reporterAvatars() {
  var women = 0;
  var men = 0;
  return {
    for (final user in seedDummyUsers)
      user.handle: _womenNames.contains(user.name.split(' ').first)
          ? 'a${_womenLooks[women % _womenLooks.length]}r${women++}'
          : 'a${_menLooks[men % _menLooks.length]}r${men++}',
  };
}

/// Pictures by handle. Unknown handles are asked for together, once.
class Avatars extends ChangeNotifier {
  Avatars._();

  static final Avatars instance = Avatars._();

  final Map<String, String?> _known = {..._reporterAvatars()};
  final Set<String> _wanted = {};
  Timer? _timer;

  String? of(String handle) {
    if (!_known.containsKey(handle)) _ask(handle);
    return _known[handle];
  }

  void put(String handle, String? avatar) {
    if (_known.containsKey(handle) && _known[handle] == avatar) return;
    _known[handle] = avatar;
    notifyListeners();
  }

  void _ask(String handle) {
    final client = PulseSupabase.client;
    if (client == null || !handle.startsWith('@') || !_wanted.add(handle)) {
      return;
    }
    _timer ??= Timer(const Duration(milliseconds: 250), () async {
      _timer = null;
      final handles = _wanted.take(100).toList();
      try {
        final rows = await client
            .from('profiles')
            .select('handle,avatar')
            .inFilter('handle', handles);
        for (final handle in handles) {
          _known[handle] = null;
        }
        for (final row in rows) {
          _known[row['handle'] as String] = row['avatar'] as String?;
        }
        notifyListeners();
      } catch (_) {
        // Initials stay; asked again when next shown.
      }
      _wanted.removeAll(handles);
    });
  }
}

/// The picture [avatar] names, or [fallback].
class AvatarPicture extends StatelessWidget {
  const AvatarPicture({
    super.key,
    required this.avatar,
    required this.radius,
    required this.fallback,
  });

  final String? avatar;
  final double radius;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final avatar = this.avatar ?? '';
    // 'a7' is a drawn avatar, 'a7r12' the same person as a reporter.
    final drawn = RegExp(r'^a(\d{1,2})(?:r(\d{1,2}))?$').firstMatch(avatar);
    final number = int.parse(drawn?[1] ?? '0');
    if (number >= 1 && number <= avatarCount) {
      return ClipOval(
        child: CustomPaint(
          size: Size.square(radius * 2),
          painter: AvatarPainter(
            number - 1,
            reporter: int.tryParse(drawn?[2] ?? ''),
          ),
        ),
      );
    }
    if (avatar.startsWith('https://')) {
      return ClipOval(
        child: Image.network(
          avatar,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    return fallback;
  }
}
