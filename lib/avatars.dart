// Profile pictures: twenty drawn avatars, or a photo the reader uploaded.
// The avatars are painted, so there is nothing to download.

import 'dart:async';

import 'package:flutter/material.dart';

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
const _menLooks = [1, 18, 3, 12, 20, 7, 10, 19];

Map<String, String> _reporterAvatars() {
  var women = 0;
  var men = 0;
  return {
    for (final user in seedDummyUsers)
      user.handle: _womenNames.contains(user.name.split(' ').first)
          ? 'a${_womenLooks[women % _womenLooks.length]}r${women++ % 4}'
          : 'a${_menLooks[men % _menLooks.length]}r${(men + men++ ~/ _menLooks.length) % 4}',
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
    // 'a7' is a drawn avatar, 'a7r2' the same person at work as a reporter.
    final drawn = RegExp(r'^a(\d{1,2})(?:r([0-3]))?$').firstMatch(avatar);
    final number = int.parse(drawn?[1] ?? '0');
    if (number >= 1 && number <= avatarCount) {
      return ClipOval(
        child: CustomPaint(
          size: Size.square(radius * 2),
          painter: _FacePainter(number - 1, int.tryParse(drawn?[2] ?? '')),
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

enum _Hair {
  short,
  long,
  bun,
  curly,
  turban,
  scarf,
  cap,
  braid,
  bob,
  longCurls,
  bald,
}

class _Face {
  const _Face(
    this.back,
    this.skin,
    this.hair,
    this.style,
    this.shirt, {
    this.glasses = false,
    this.beard = false,
    this.moustache = false,
    this.bindi = false,
    this.earrings = false,
  });

  final int back, skin, hair, shirt;
  final _Hair style;
  final bool glasses, beard, moustache, bindi, earrings;
}

const _faces = [
  _Face(0xFFFDE68A, 0xFFC68642, 0xFF1F1410, _Hair.short, 0xFF2563EB),
  _Face(
    0xFFFBCFE8,
    0xFFD9A066,
    0xFF1F1410,
    _Hair.long,
    0xFFDC2626,
    bindi: true,
  ),
  _Face(
    0xFFBFDBFE,
    0xFF9C6237,
    0xFF17100C,
    _Hair.short,
    0xFFF59E0B,
    beard: true,
  ),
  _Face(
    0xFFBBF7D0,
    0xFFB97A4B,
    0xFF1F1410,
    _Hair.bun,
    0xFF7C3AED,
    glasses: true,
  ),
  _Face(
    0xFFE9D5FF,
    0xFFC68642,
    0xFFEA580C,
    _Hair.turban,
    0xFF0F766E,
    beard: true,
  ),
  _Face(0xFFFED7AA, 0xFFE0AC7E, 0xFF0F766E, _Hair.scarf, 0xFF115E59),
  _Face(0xFFCFFAFE, 0xFF8D5524, 0xFF17100C, _Hair.curly, 0xFFDB2777),
  _Face(0xFFFECACA, 0xFFD9A066, 0xFF1D4ED8, _Hair.cap, 0xFF1F2937),
  _Face(
    0xFFD9F99D,
    0xFFC68642,
    0xFF1F1410,
    _Hair.braid,
    0xFFEA580C,
    bindi: true,
  ),
  _Face(
    0xFFE5E7EB,
    0xFFC99462,
    0xFFD1D5DB,
    _Hair.short,
    0xFF374151,
    glasses: true,
    moustache: true,
  ),
  _Face(
    0xFFFEF3C7,
    0xFFD9A066,
    0xFFC4C7CC,
    _Hair.bun,
    0xFFBE123C,
    glasses: true,
    bindi: true,
  ),
  _Face(
    0xFFC7D2FE,
    0xFFB97A4B,
    0xFF2B1A12,
    _Hair.short,
    0xFF16A34A,
    moustache: true,
  ),
  _Face(
    0xFF99F6E4,
    0xFF9C6237,
    0xFF17100C,
    _Hair.long,
    0xFFEAB308,
    glasses: true,
  ),
  _Face(
    0xFFDDD6FE,
    0xFFE0AC7E,
    0xFF3B2314,
    _Hair.bob,
    0xFF0891B2,
    earrings: true,
  ),
  _Face(
    0xFFFDBA74,
    0xFFC68642,
    0xFF1F1410,
    _Hair.bun,
    0xFF15803D,
    bindi: true,
    earrings: true,
  ),
  _Face(
    0xFFFCA5A5,
    0xFF8D5524,
    0xFF17100C,
    _Hair.longCurls,
    0xFFF8FAFC,
    earrings: true,
  ),
  _Face(
    0xFFBAE6FD,
    0xFFD9A066,
    0xFF1F1410,
    _Hair.braid,
    0xFFBE185D,
    glasses: true,
  ),
  _Face(
    0xFFA7F3D0,
    0xFFD9A066,
    0xFF1F1410,
    _Hair.short,
    0xFF7C2D12,
    glasses: true,
  ),
  _Face(
    0xFFFEF08A,
    0xFF9C6237,
    0xFF17100C,
    _Hair.bald,
    0xFF1D4ED8,
    beard: true,
  ),
  _Face(
    0xFFF5D0FE,
    0xFFC68642,
    0xFF1F1410,
    _Hair.curly,
    0xFF334155,
    beard: true,
  ),
];

/// A friendly face on a 100 by 100 grid.
class _FacePainter extends CustomPainter {
  const _FacePainter(this.index, this.kit);

  final int index;

  /// A reporter's tool: microphone, press card, headset or camera.
  final int? kit;

  @override
  void paint(Canvas canvas, Size size) {
    final face = _faces[index];
    canvas.scale(size.width / 100);
    Paint fill(int color) => Paint()..color = Color(color);
    Paint line(int color, double width) => Paint()
      ..color = Color(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    void oval(double x, double y, double rx, double ry, Paint paint) =>
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
          paint,
        );
    final skin = fill(face.skin);
    final shade = Paint()
      ..color = Color.lerp(Color(face.skin), Colors.black, 0.14)!;
    final hair = fill(face.hair);

    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), fill(face.back));
    final kit = this.kit;
    if (kit != null) {
      // A little smaller, which leaves room for the jacket.
      canvas.translate(9, 2);
      canvas.scale(0.82);
    }

    // Behind the head.
    switch (face.style) {
      case _Hair.long:
        canvas.drawRRect(
          RRect.fromLTRBR(24, 20, 76, 84, const Radius.circular(26)),
          hair,
        );
      case _Hair.bun:
        oval(50, 15, 11, 10, hair);
      case _Hair.bob:
        canvas.drawRRect(
          RRect.fromLTRBR(25, 19, 75, 69, const Radius.circular(22)),
          hair,
        );
      case _Hair.longCurls:
        for (final (x, y) in const [
          (33.0, 24.0), (43.0, 18.0), (57.0, 18.0), (67.0, 24.0), //
          (26.0, 35.0), (74.0, 35.0), (24.0, 48.0), (76.0, 48.0),
          (25.0, 61.0), (75.0, 61.0), (29.0, 73.0), (71.0, 73.0),
        ]) {
          oval(x, y, 10, 10, hair);
        }
      case _Hair.braid:
        for (var i = 0; i < 4; i++) {
          oval(74 + i * 0.6, 52 + i * 9, 6.5 - i * 0.6, 6, hair);
        }
      case _Hair.curly:
        for (final (x, y) in const [
          (28.0, 44.0), (27.0, 33.0), (33.0, 23.0), (43.0, 17.0), //
          (57.0, 17.0), (67.0, 23.0), (73.0, 33.0), (72.0, 44.0),
        ]) {
          oval(x, y, 10, 10, hair);
        }
      case _Hair.scarf:
        canvas.drawRRect(
          RRect.fromLTRBR(23, 15, 77, 92, const Radius.circular(27)),
          hair,
        );
      default:
        break;
    }

    // Shoulders, neck, ears, head.
    const jackets = [0xFF1E293B, 0xFF7F1D1D, 0xFF1E3A8A, 0xFF3F3F46];
    final jacket = jackets[(index + (kit ?? 0)) % jackets.length];
    oval(
      50,
      110,
      kit == null ? 38 : 42,
      32,
      fill(kit == null ? face.shirt : jacket),
    );
    if (kit != null) {
      // Shirt between the lapels.
      canvas.drawPath(
        Path()
          ..moveTo(36, 80)
          ..lineTo(64, 80)
          ..lineTo(50, 122)
          ..close(),
        fill(0xFFF8FAFC),
      );
    }
    if (face.style == _Hair.scarf) {
      oval(50, 78, 21, 14, hair);
    } else {
      canvas.drawRRect(
        RRect.fromLTRBR(42, 62, 58, 84, const Radius.circular(8)),
        shade,
      );
      oval(29, 48, 4, 5.5, shade);
      oval(71, 48, 4, 5.5, shade);
    }
    if (kit != null) _paintJacket(canvas, face, jacket);
    oval(50, 46, 21, 24, skin);

    if (face.beard) {
      canvas.drawPath(
        Path()
          ..moveTo(29, 47)
          ..quadraticBezierTo(29, 73, 50, 74)
          ..quadraticBezierTo(71, 73, 71, 47)
          ..quadraticBezierTo(66, 58, 50, 56)
          ..quadraticBezierTo(34, 58, 29, 47)
          ..close(),
        fill(face.style == _Hair.turban ? 0xFF1F1410 : face.hair),
      );
    }

    // Over the forehead.
    switch (face.style) {
      case _Hair.short:
        canvas.drawPath(
          Path()
            ..moveTo(28, 44)
            ..quadraticBezierTo(25, 18, 50, 17)
            ..quadraticBezierTo(75, 18, 72, 44)
            ..quadraticBezierTo(69, 33, 62, 30)
            ..quadraticBezierTo(46, 35, 35, 30)
            ..quadraticBezierTo(30, 36, 28, 44)
            ..close(),
          hair,
        );
      case _Hair.long || _Hair.bun || _Hair.braid || _Hair.longCurls:
        canvas.drawPath(
          Path()
            ..moveTo(28, 48)
            ..quadraticBezierTo(25, 20, 50, 19)
            ..quadraticBezierTo(75, 20, 72, 48)
            ..quadraticBezierTo(68, 32, 50, 25)
            ..quadraticBezierTo(32, 32, 28, 48)
            ..close(),
          hair,
        );
      case _Hair.bald:
        break;
      case _Hair.bob:
        // A fringe to one side.
        canvas.drawPath(
          Path()
            ..moveTo(28, 50)
            ..quadraticBezierTo(24, 19, 50, 18)
            ..quadraticBezierTo(76, 19, 72, 50)
            ..quadraticBezierTo(71, 36, 62, 27)
            ..quadraticBezierTo(50, 39, 32, 38)
            ..quadraticBezierTo(29, 43, 28, 50)
            ..close(),
          hair,
        );
      case _Hair.curly:
        for (final (x, y) in const [(38.0, 25.0), (50.0, 23.0), (62.0, 25.0)]) {
          oval(x, y, 8, 7, hair);
        }
      case _Hair.turban:
        canvas.drawPath(
          Path()
            ..moveTo(25, 38)
            ..quadraticBezierTo(22, 9, 50, 8)
            ..quadraticBezierTo(78, 9, 75, 38)
            ..quadraticBezierTo(62, 30, 50, 22)
            ..quadraticBezierTo(38, 30, 25, 38)
            ..close(),
          hair,
        );
        final fold = line(0x33000000, 1.6);
        canvas.drawLine(const Offset(27, 30), const Offset(54, 11), fold);
        canvas.drawLine(const Offset(73, 30), const Offset(50, 15), fold);
      case _Hair.scarf:
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addOval(const Rect.fromLTRB(25, 16, 75, 76))
            ..addOval(const Rect.fromLTRB(31, 26, 69, 69)),
          hair,
        );
      case _Hair.cap:
        canvas.drawPath(
          Path()
            ..moveTo(28, 36)
            ..quadraticBezierTo(28, 15, 50, 15)
            ..quadraticBezierTo(72, 15, 72, 36)
            ..close(),
          hair,
        );
        canvas.drawRRect(
          RRect.fromLTRBR(26, 33, 82, 39, const Radius.circular(3)),
          Paint()..color = Color.lerp(Color(face.hair), Colors.black, 0.25)!,
        );
    }

    // Face.
    const ink = 0xFF1F1410;
    oval(42, 47, 2.3, 2.8, fill(ink));
    oval(58, 47, 2.3, 2.8, fill(ink));
    final brow = line(ink, 1.6);
    canvas.drawLine(const Offset(38, 41), const Offset(45, 40.4), brow);
    canvas.drawLine(const Offset(55, 40.4), const Offset(62, 41), brow);
    if (face.earrings) {
      oval(29, 56, 2.2, 2.2, fill(0xFFF59E0B));
      oval(71, 56, 2.2, 2.2, fill(0xFFF59E0B));
    }
    if (face.bindi) oval(50, 37, 1.9, 1.9, fill(0xFFB91C1C));
    if (face.glasses) {
      final frame = line(0xFF111827, 1.7);
      canvas.drawCircle(const Offset(41.5, 47.5), 6.6, frame);
      canvas.drawCircle(const Offset(58.5, 47.5), 6.6, frame);
      canvas.drawLine(const Offset(48, 47), const Offset(52, 47), frame);
    }
    if (face.moustache) {
      canvas.drawPath(
        Path()
          ..moveTo(40, 58)
          ..quadraticBezierTo(45, 52, 50, 55)
          ..quadraticBezierTo(55, 52, 60, 58)
          ..quadraticBezierTo(54, 58.5, 50, 57.5)
          ..quadraticBezierTo(46, 58.5, 40, 58)
          ..close(),
        hair,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(43, 60)
        ..quadraticBezierTo(50, 67, 57, 60)
        ..close(),
      fill(0xFFFFFFFF),
    );
    if (kit != null) _paintKit(canvas, kit);
  }

  void _paintJacket(Canvas canvas, _Face face, int jacket) {
    final lapel = Paint()
      ..color = Color.lerp(Color(jacket), Colors.white, 0.16)!;
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(50 + side * 11, 77)
          ..lineTo(50 + side * 21, 84)
          ..lineTo(50 + side * 15, 92)
          ..lineTo(50 + side * 17, 95)
          ..lineTo(50, 121)
          ..close(),
        lapel,
      );
    }
    // A tie in the colour the person wears otherwise.
    if (_menLooks.contains(index + 1)) {
      canvas.drawPath(
        Path()
          ..moveTo(46.5, 85)
          ..lineTo(53.5, 85)
          ..lineTo(52, 90)
          ..lineTo(55, 108)
          ..lineTo(50, 117)
          ..lineTo(45, 108)
          ..lineTo(48, 90)
          ..close(),
        Paint()..color = Color(face.shirt),
      );
    }
  }

  void _paintKit(Canvas canvas, int kit) {
    Paint fill(int color) => Paint()..color = Color(color);
    RRect box(double l, double t, double r, double b, double radius) =>
        RRect.fromLTRBR(l, t, r, b, Radius.circular(radius));
    switch (kit) {
      case 0: // Microphone with the channel's cube.
        canvas.save();
        canvas.translate(78, 88);
        canvas.rotate(-0.28);
        canvas.drawRRect(box(-3.5, 8, 3.5, 40, 2), fill(0xFF111827));
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 19, height: 21),
          fill(0xFF374151),
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(-3, -4), width: 6, height: 7),
          fill(0xFF6B7280),
        );
        canvas.drawRRect(box(-9, 10, 9, 24, 2), fill(0xFFDC2626));
        canvas.drawRRect(box(-5.5, 15.5, 5.5, 18.5, 1), fill(0xFFFFFFFF));
        canvas.restore();
      case 1: // Press card on a ribbon.
        final ribbon = Paint()
          ..color = const Color(0xFFDC2626)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3;
        canvas.drawLine(const Offset(37, 79), const Offset(50, 98), ribbon);
        canvas.drawLine(const Offset(63, 79), const Offset(50, 98), ribbon);
        canvas.drawRRect(box(37, 97, 63, 117, 3), fill(0xFFFFFFFF));
        canvas.drawRRect(box(37, 97, 63, 104, 3), fill(0xFFDC2626));
        canvas.drawRRect(box(41, 107, 49, 115, 1.5), fill(0xFF94A3B8));
        canvas.drawRRect(box(52, 108, 60, 110, 1), fill(0xFF94A3B8));
        canvas.drawRRect(box(52, 112, 58, 114, 1), fill(0xFF94A3B8));
      case 2: // Studio headset.
        final band = Paint()
          ..color = const Color(0xFF111827)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          const Rect.fromLTRB(26, 14, 74, 80),
          3.35,
          2.72,
          false,
          band,
        );
        canvas.drawRRect(box(22, 40, 31, 57, 4.5), fill(0xFFDC2626));
        canvas.drawRRect(box(69, 40, 78, 57, 4.5), fill(0xFFDC2626));
        canvas.drawPath(
          Path()
            ..moveTo(27, 56)
            ..quadraticBezierTo(28, 68, 39, 66),
          band..strokeWidth = 2.4,
        );
        canvas.drawCircle(const Offset(40, 65.5), 3.2, fill(0xFF111827));
      case 3: // Camera.
        canvas.drawRRect(box(60, 91, 70, 98, 2), fill(0xFF111827));
        canvas.drawRRect(box(54, 95, 96, 121, 4), fill(0xFF1F2937));
        canvas.drawRRect(box(54, 100, 96, 103, 0), fill(0xFFDC2626));
        canvas.drawCircle(const Offset(75, 109), 11, fill(0xFF9CA3AF));
        canvas.drawCircle(const Offset(75, 109), 8.5, fill(0xFF0F172A));
        canvas.drawCircle(const Offset(72, 106), 2.6, fill(0xFF93C5FD));
    }
  }

  @override
  bool shouldRepaint(_FacePainter oldDelegate) =>
      oldDelegate.index != index || oldDelegate.kit != kit;
}
