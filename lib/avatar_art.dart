// The drawn profile pictures: flat portraits without facial features, painted
// on a 100 by 100 grid. Original artwork of this app.

import 'package:flutter/material.dart';

enum _Hair {
  sidePart,
  quiff,
  cropped,
  curls,
  fringeMan,
  bald,
  turban,
  straight,
  waves,
  bob,
  topBun,
  lowBun,
  bigCurls,
  bangs,
  braid,
  scarf,
}

enum _Wear { shirt, suit, blazer, saree, kurta, tee, vest, turtleneck }

enum _Beard { none, full, goatee, moustache }

class _Look {
  const _Look(
    this.back,
    this.skin,
    this.hairColor,
    this.hair,
    this.wear,
    this.cloth,
    this.accent, {
    this.beard = _Beard.none,
    this.glasses = false,
    this.earrings = false,
    this.bindi = false,
  });

  final int back, skin, hairColor, cloth, accent;
  final _Hair hair;
  final _Wear wear;
  final _Beard beard;
  final bool glasses, earrings, bindi;
}

const _black = 0xFF1B1718;
const _brown = 0xFF4A2C1D;
const _dark = 0xFF2C1A17;

const _teal = 0xFF2FA58C;
const _coral = 0xFFE8695B;
const _navy = 0xFF2F4558;
const _amber = 0xFFDB7C35;
const _sun = 0xFFF8CF6B;
const _blue = 0xFF2C9FCF;
const _sky = 0xFF93CDE6;
const _mist = 0xFFCFDCDB;
const _plum = 0xFF7D5A8C;
const _sage = 0xFF8FB58B;

const _looks = [
  _Look(
    _mist,
    0xFFE3B17C,
    _black,
    _Hair.sidePart,
    _Wear.shirt,
    0xFF3D5A6C,
    0xFF56788C,
  ),
  _Look(
    _teal,
    0xFFE0AC7A,
    _black,
    _Hair.straight,
    _Wear.saree,
    0xFFF0C23F,
    0xFFC0392B,
    bindi: true,
  ),
  _Look(
    _amber,
    0xFFC58A57,
    _black,
    _Hair.quiff,
    _Wear.shirt,
    0xFF7FA23A,
    0xFFA3C45C,
    beard: _Beard.goatee,
  ),
  _Look(
    _sun,
    0xFFD39B6A,
    _brown,
    _Hair.topBun,
    _Wear.turtleneck,
    0xFFD9502F,
    0xFFB63F22,
    glasses: true,
  ),
  _Look(
    _sky,
    0xFFC98F5C,
    0xFFD9622B,
    _Hair.turban,
    _Wear.kurta,
    0xFFF3EDE0,
    0xFFCFC4AE,
    beard: _Beard.full,
  ),
  _Look(
    _coral,
    0xFFE7BB90,
    0xFF1F6F78,
    _Hair.scarf,
    _Wear.tee,
    0xFF174F57,
    0xFF174F57,
  ),
  _Look(
    _blue,
    0xFF96603A,
    _black,
    _Hair.curls,
    _Wear.vest,
    0xFF2E5FA3,
    0xFFE8EEF2,
  ),
  _Look(
    _coral,
    0xFFDDA873,
    _dark,
    _Hair.fringeMan,
    _Wear.tee,
    0xFF1F7088,
    0xFF1F7088,
  ),
  _Look(
    _sage,
    0xFFC68E5B,
    _black,
    _Hair.braid,
    _Wear.kurta,
    0xFF9C2F55,
    0xFFE4B94F,
    bindi: true,
    earrings: true,
  ),
  _Look(
    _navy,
    0xFFD6A273,
    0xFFB9BDC1,
    _Hair.sidePart,
    _Wear.suit,
    0xFF55606B,
    0xFF8E2F33,
    beard: _Beard.moustache,
    glasses: true,
  ),
  _Look(
    _plum,
    0xFFDDAA7B,
    0xFFC3C5C9,
    _Hair.lowBun,
    _Wear.saree,
    0xFFB5344A,
    0xFFE9C15A,
    bindi: true,
    glasses: true,
  ),
  _Look(
    _teal,
    0xFFB97F50,
    _black,
    _Hair.cropped,
    _Wear.suit,
    0xFF37424D,
    0xFF1E9AD0,
    beard: _Beard.moustache,
  ),
  _Look(
    _navy,
    0xFF9C663D,
    _black,
    _Hair.bangs,
    _Wear.blazer,
    0xFFE3A736,
    0xFFF4EFE6,
  ),
  _Look(
    _sky,
    0xFFEBBE93,
    _brown,
    _Hair.bob,
    _Wear.blazer,
    0xFF6F4163,
    0xFFEADFEA,
    earrings: true,
  ),
  _Look(
    _amber,
    0xFFCB9462,
    _black,
    _Hair.lowBun,
    _Wear.blazer,
    0xFF153A52,
    0xFF2196B4,
    bindi: true,
    earrings: true,
  ),
  _Look(
    _blue,
    0xFF8C5833,
    _dark,
    _Hair.bigCurls,
    _Wear.blazer,
    0xFFE8602C,
    0xFFF6F1E9,
  ),
  _Look(
    _teal,
    0xFFE2B080,
    _brown,
    _Hair.waves,
    _Wear.shirt,
    0xFFE6E2DD,
    0xFFC9C3BC,
  ),
  _Look(
    _sun,
    0xFFDCA674,
    _dark,
    _Hair.quiff,
    _Wear.suit,
    0xFF2D4A66,
    0xFFD9502F,
    glasses: true,
  ),
  _Look(
    _mist,
    0xFF8F5C38,
    _black,
    _Hair.bald,
    _Wear.turtleneck,
    0xFF8C2F39,
    0xFF6F222B,
    beard: _Beard.full,
  ),
  _Look(
    _coral,
    0xFFC78E5C,
    _black,
    _Hair.curls,
    _Wear.shirt,
    0xFF2B3A4A,
    0xFF43576B,
    beard: _Beard.full,
  ),
];

/// Backgrounds and jackets that set reporters with the same look apart.
const _reporterBacks = [_teal, _coral, _navy, _sun, _blue, _amber, _sky, _plum];
const _reporterCloths = [
  0xFF2F3B47, 0xFF7A2433, 0xFF1F4E79, 0xFF4A4458, 0xFF1E6462, 0xFF8A5A2B, //
  0xFF394B3C,
];

class AvatarPainter extends CustomPainter {
  const AvatarPainter(this.index, {this.reporter});

  /// Which portrait, from 0.
  final int index;

  /// Number of a sample reporter: the same portrait in working clothes.
  final int? reporter;

  @override
  void paint(Canvas canvas, Size size) {
    final look = _looks[index];
    final reporter = this.reporter;
    var back = look.back;
    var wear = look.wear;
    var cloth = look.cloth;
    var accent = look.accent;
    if (reporter != null) {
      back = _reporterBacks[reporter % _reporterBacks.length];
      cloth = _reporterCloths[reporter % _reporterCloths.length];
      if (_women.contains(look.hair)) {
        wear = reporter % 4 == 3 ? _Wear.shirt : _Wear.blazer;
        accent = const [0xFFF4EFE6, 0xFF2AA0B8, 0xFFF0C23F][reporter % 3];
      } else {
        wear = reporter % 4 == 3 ? _Wear.shirt : _Wear.suit;
        accent = const [0xFF1E9AD0, 0xFFD9502F, 0xFFE3A736][reporter % 3];
      }
      if (wear == _Wear.shirt) accent = _mix(cloth, 0xFFFFFFFF, 0.2);
    }

    canvas.save();
    canvas.scale(size.width / 100);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), _fill(back));
    final hair = _fill(look.hairColor);
    _hairBehind(canvas, look.hair, hair);
    _body(canvas, look, wear, cloth, accent);
    _head(canvas, look);
    _hairInFront(canvas, look.hair, look.hairColor);
    canvas.restore();
  }

  static const _women = {
    _Hair.straight, _Hair.waves, _Hair.bob, _Hair.topBun, _Hair.lowBun, //
    _Hair.bigCurls, _Hair.bangs, _Hair.braid, _Hair.scarf,
  };

  static Paint _fill(int color) => Paint()
    ..color = Color(color)
    ..isAntiAlias = true;

  static int _mix(int a, int b, double t) =>
      Color.lerp(Color(a), Color(b), t)!.toARGB32();

  /// A closed curve through [points]: the first is the start, then pairs of
  /// control point and end point.
  static Path _curve(List<(double, double)> points) {
    final path = Path()..moveTo(points.first.$1, points.first.$2);
    for (var i = 1; i + 1 < points.length; i += 2) {
      path.quadraticBezierTo(
        points[i].$1,
        points[i].$2,
        points[i + 1].$1,
        points[i + 1].$2,
      );
    }
    return path..close();
  }

  static Path _shape(List<(double, double)> points) =>
      Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);

  static void _both(Canvas canvas, void Function() paint) {
    paint();
    canvas.save();
    canvas.translate(100, 0);
    canvas.scale(-1, 1);
    paint();
    canvas.restore();
  }

  // -- Behind the shoulders ---------------------------------------------------

  void _hairBehind(Canvas canvas, _Hair style, Paint hair) {
    void dot(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, hair);
    switch (style) {
      case _Hair.straight:
        canvas.drawPath(
          _curve(const [
            (32, 84), (27, 60), (29, 36), (32, 13), (51, 12), //
            (70, 13), (72, 36), (74, 62), (70, 84), (50, 88), (32, 84),
          ]),
          hair,
        );
      case _Hair.bangs:
        canvas.drawPath(
          _curve(const [
            (30, 80), (28, 58), (30, 34), (33, 12), (50, 12), //
            (67, 12), (70, 34), (72, 58), (70, 80), (50, 84), (30, 80),
          ]),
          hair,
        );
      case _Hair.waves:
        canvas.drawPath(
          _curve(const [
            (28, 86), (20, 78), (27, 69), (22, 60), (29, 51), (27, 40), //
            (31, 30), (35, 11), (52, 12), (70, 13), (71, 34), (72, 44),
            (70, 52), (77, 60), (72, 69), (80, 78), (70, 87), (50, 90),
            (28, 86),
          ]),
          hair,
        );
      case _Hair.bob:
        canvas.drawPath(
          _curve(const [
            (31, 62), (26, 48), (29, 32), (33, 12), (50, 12), //
            (67, 12), (71, 32), (74, 48), (69, 62), (60, 67), (50, 64),
            (40, 67), (31, 62),
          ]),
          hair,
        );
      case _Hair.topBun:
        canvas.drawOval(const Rect.fromLTRB(40, 3, 60, 20), hair);
      case _Hair.lowBun:
        canvas.drawOval(const Rect.fromLTRB(61, 41, 78, 59), hair);
      case _Hair.braid:
        canvas.drawPath(
          _curve(const [
            (34, 60), (29, 46), (31, 32), (35, 13), (50, 13), //
            (66, 13), (69, 32), (71, 46), (67, 60), (50, 64), (34, 60),
          ]),
          hair,
        );
      case _Hair.bigCurls:
        for (final (x, y, r) in const [
          (50.0, 20.0, 11.0), (38.0, 23.0, 10.0), (62.0, 23.0, 10.0), //
          (30.0, 33.0, 10.0), (70.0, 33.0, 10.0), (26.0, 45.0, 10.0),
          (74.0, 45.0, 10.0), (26.0, 57.0, 10.0), (74.0, 57.0, 10.0),
          (31.0, 68.0, 9.0), (69.0, 68.0, 9.0), (38.0, 72.0, 7.0),
          (62.0, 72.0, 7.0),
        ]) {
          dot(x, y, r);
        }
        canvas.drawRect(const Rect.fromLTRB(30, 24, 70, 68), hair);
      case _Hair.scarf:
        canvas.drawPath(
          _curve(const [
            (22, 100), (24, 72), (30, 58), (26, 40), (32, 24), //
            (39, 11), (50, 11), (61, 11), (68, 24), (74, 40), (70, 58),
            (76, 72), (78, 100), (50, 104), (22, 100),
          ]),
          hair,
        );
      default:
        break;
    }
  }

  // -- Clothes and neck -------------------------------------------------------

  void _body(Canvas canvas, _Look look, _Wear wear, int cloth, int accent) {
    final skin = _fill(look.skin);
    final neck = _fill(_mix(look.skin, 0xFF5A2E1A, 0.22));
    final shade = _mix(cloth, 0xFF000000, 0.18);
    final shoulders = _curve(const [
      (8, 104), (10, 80), (27, 75), (39, 72), (43, 67), //
      (50, 65), (57, 67), (61, 72), (73, 75), (90, 80), (92, 104),
      (50, 106), (8, 104),
    ]);
    canvas.drawPath(shoulders, _fill(cloth));

    void drawNeck() => canvas.drawPath(
      _curve(const [
        (42.5, 54), (43, 64), (42, 69), (45, 77), (50, 77.5), //
        (55, 77), (58, 69), (57, 64), (57.5, 54), (50, 50), (42.5, 54),
      ]),
      neck,
    );

    switch (wear) {
      case _Wear.tee:
        canvas.drawOval(const Rect.fromLTRB(37, 64, 63, 80), _fill(shade));
        canvas.drawOval(const Rect.fromLTRB(39, 62, 61, 78), skin);
        drawNeck();
      case _Wear.turtleneck:
        drawNeck();
        canvas.drawPath(
          _curve(const [
            (40, 66), (50, 71), (60, 66), (62, 74), (63, 78), //
            (50, 84), (37, 78), (38, 74), (40, 66),
          ]),
          _fill(accent),
        );
      case _Wear.shirt:
        canvas.drawPath(_shape(const [(41, 68), (59, 68), (50, 87)]), skin);
        drawNeck();
        canvas.drawPath(
          _shape(const [
            (50, 86),
            (51.2, 88),
            (51.2, 101),
            (48.8, 101),
            (48.8, 88),
          ]),
          _fill(shade),
        );
        _both(
          canvas,
          () => canvas.drawPath(
            _shape(const [(41.5, 65), (37, 70), (40, 84), (50, 87)]),
            _fill(accent),
          ),
        );
      case _Wear.suit:
        canvas.drawPath(
          _shape(const [(39, 69), (61, 69), (53, 104), (47, 104)]),
          _fill(0xFFF3F1EC),
        );
        drawNeck();
        canvas.drawPath(
          _shape(const [
            (47, 79), (53, 79), (51.8, 83.5), (54, 96), (50, 103), //
            (46, 96), (48.2, 83.5),
          ]),
          _fill(accent),
        );
        _both(canvas, () {
          canvas.drawPath(
            _shape(const [(41.5, 66), (38, 70), (43, 82), (49.5, 78.5)]),
            _fill(0xFFFFFFFF),
          );
          canvas.drawPath(
            _shape(const [
              (38, 69), (30, 75), (34, 83), (31, 86), (47, 104), (49, 104), //
              (42, 84),
            ]),
            _fill(_mix(cloth, 0xFFFFFFFF, 0.14)),
          );
        });
      case _Wear.blazer:
        canvas.drawPath(
          _shape(const [(38, 70), (62, 70), (57, 104), (43, 104)]),
          _fill(accent),
        );
        canvas.drawPath(
          _curve(const [
            (40, 68), (50, 64), (60, 68), (59, 82), (50, 84), //
            (41, 82), (40, 68),
          ]),
          skin,
        );
        drawNeck();
        _both(
          canvas,
          () => canvas.drawPath(
            _shape(const [
              (40, 68), (31, 75), (35, 85), (31, 88), (41, 104), (46, 104), //
              (40, 84),
            ]),
            _fill(_mix(cloth, 0xFF000000, 0.2)),
          ),
        );
      case _Wear.saree:
        canvas.drawPath(shoulders, _fill(accent));
        canvas.drawOval(const Rect.fromLTRB(37, 60, 63, 82), skin);
        drawNeck();
        canvas.save();
        canvas.clipPath(shoulders);
        canvas.drawPath(
          _curve(const [
            (22, 106), (46, 88), (60, 66), (66, 70), (72, 74), //
            (96, 78), (96, 106), (60, 110), (22, 106),
          ]),
          _fill(cloth),
        );
        canvas.drawPath(
          _curve(const [
            (22, 106), (46, 88), (60, 66), (62, 67), (64, 69), //
            (52, 90), (31, 106), (26, 107), (22, 106),
          ]),
          _fill(_mix(accent, 0xFF000000, 0.14)),
        );
        for (final (x1, x2) in const [(70.0, 50.0), (78.0, 68.0)]) {
          canvas.drawLine(
            Offset(x1, 76),
            Offset(x2, 104),
            Paint()
              ..color = Color(_mix(cloth, 0xFF000000, 0.14))
              ..strokeWidth = 1.2,
          );
        }
        canvas.restore();
      case _Wear.kurta:
        canvas.drawOval(const Rect.fromLTRB(39, 62, 61, 77), skin);
        canvas.drawPath(
          _shape(const [(47, 75), (53, 75), (52.5, 98), (47.5, 98)]),
          _fill(accent),
        );
        drawNeck();
        canvas.drawPath(
          Path()
            ..moveTo(39.5, 68)
            ..quadraticBezierTo(50, 84, 60.5, 68),
          Paint()
            ..color = Color(accent)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6,
        );
        for (final y in const [82.0, 88.0, 94.0]) {
          canvas.drawCircle(Offset(50, y), 0.9, _fill(shade));
        }
      case _Wear.vest:
        // Shirt sleeves beside a V-neck sweater.
        canvas.save();
        canvas.clipPath(shoulders);
        canvas.drawRect(const Rect.fromLTRB(0, 60, 23, 106), _fill(accent));
        canvas.drawRect(const Rect.fromLTRB(77, 60, 100, 106), _fill(accent));
        canvas.restore();
        canvas.drawPath(
          _shape(const [(37, 70), (63, 70), (50, 95)]),
          _fill(accent),
        );
        canvas.drawPath(_shape(const [(42, 68), (58, 68), (50, 84)]), skin);
        drawNeck();
        _both(
          canvas,
          () => canvas.drawPath(
            _shape(const [(41.5, 66), (37, 70), (42, 83), (50, 84)]),
            _fill(_mix(accent, 0xFF8FA3B0, 0.3)),
          ),
        );
    }
  }

  // -- Head -------------------------------------------------------------------

  void _head(Canvas canvas, _Look look) {
    final skin = _fill(look.skin);
    final covered =
        look.hair == _Hair.scarf ||
        look.hair == _Hair.bangs ||
        look.hair == _Hair.straight ||
        look.hair == _Hair.waves ||
        look.hair == _Hair.bob;
    if (!covered) {
      final ear = _fill(_mix(look.skin, 0xFF5A2E1A, 0.16));
      canvas.drawOval(const Rect.fromLTRB(31, 38, 37, 49), ear);
      canvas.drawOval(const Rect.fromLTRB(63, 38, 69, 49), ear);
      if (look.earrings) {
        canvas.drawCircle(const Offset(33.5, 51), 1.8, _fill(0xFFF0C23F));
        canvas.drawCircle(const Offset(66.5, 51), 1.8, _fill(0xFFF0C23F));
      }
    }
    final face = _curve(const [
      (34, 36), (34, 17), (50, 17), (66, 17), (66, 36), //
      (66, 47), (63, 53), (58, 63), (50, 63.5), (42, 63), (37, 53),
      (34, 47), (34, 36),
    ]);
    canvas.drawPath(face, skin);

    canvas.save();
    canvas.clipPath(face);
    final beard = _fill(
      look.hair == _Hair.turban || look.hair == _Hair.bald
          ? _black
          : look.hairColor,
    );
    switch (look.beard) {
      case _Beard.none:
        break;
      case _Beard.full:
        canvas.drawPath(
          Path()
            ..moveTo(32, 38)
            ..lineTo(36, 40)
            ..quadraticBezierTo(38, 50, 43, 50)
            ..quadraticBezierTo(50, 47, 57, 50)
            ..quadraticBezierTo(62, 50, 64, 40)
            ..lineTo(68, 38)
            ..lineTo(68, 66)
            ..lineTo(32, 66)
            ..close()
            ..fillType = PathFillType.evenOdd
            ..addOval(const Rect.fromLTRB(45.5, 53, 54.5, 56.5)),
          beard,
        );
      case _Beard.goatee:
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRRect(
              RRect.fromLTRBR(42, 49, 58, 64, const Radius.circular(6)),
            )
            ..addOval(const Rect.fromLTRB(45.5, 52.5, 54.5, 57)),
          beard,
        );
      case _Beard.moustache:
        canvas.drawPath(
          _curve(const [
            (41, 54), (44, 48.5), (50, 50), (56, 48.5), (59, 54), //
            (54, 53.6), (50, 53), (46, 53.6), (41, 54),
          ]),
          beard,
        );
    }
    canvas.restore();

    if (look.bindi) {
      canvas.drawCircle(const Offset(50, 35.5), 1.6, _fill(0xFFB3202C));
    }
    if (look.glasses) {
      final frame = Paint()
        ..color = const Color(0xFF26323C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      for (final left in const [36.5, 52.0]) {
        final lens = RRect.fromLTRBR(
          left,
          38.5,
          left + 11.5,
          46.5,
          const Radius.circular(3.2),
        );
        canvas.drawRRect(lens, _fill(0x66FFFFFF));
        canvas.drawRRect(lens, frame);
      }
      canvas.drawLine(const Offset(48, 41.5), const Offset(52, 41.5), frame);
      canvas.drawLine(const Offset(34, 41), const Offset(36.5, 41.5), frame);
      canvas.drawLine(const Offset(63.5, 41.5), const Offset(66, 41), frame);
    }
  }

  // -- Over the forehead and the shoulders ------------------------------------

  void _hairInFront(Canvas canvas, _Hair style, int color) {
    final hair = _fill(color);
    final strand = Paint()
      ..color = Color(_mix(color, 0xFFFFFFFF, 0.16))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1;
    void strands(List<List<(double, double)>> lines) {
      for (final line in lines) {
        canvas.drawPath(
          Path()
            ..moveTo(line[0].$1, line[0].$2)
            ..quadraticBezierTo(line[1].$1, line[1].$2, line[2].$1, line[2].$2),
          strand,
        );
      }
    }

    switch (style) {
      case _Hair.sidePart:
        canvas.drawPath(
          _curve(const [
            (33, 43), (29, 29), (35, 20), (41, 11), (54, 12), //
            (69, 12), (69, 29), (69, 37), (67, 43), (66, 34), (62, 29),
            (50, 31), (41, 25), (36, 30), (36, 36), (35, 40), (33, 43),
          ]),
          hair,
        );
        strands(const [
          [(42, 22), (52, 27), (63, 25)],
          [(45, 17.5), (55, 20), (65, 21)],
        ]);
      case _Hair.quiff:
        canvas.drawPath(
          _curve(const [
            (33, 43), (30, 32), (33, 24), (31, 14), (42, 13), //
            (52, 5), (62, 12), (71, 17), (68, 27), (70, 34), (67, 43),
            (65, 35), (64, 29), (56, 22), (46, 26), (39, 26), (36, 30),
            (35, 37), (33, 43),
          ]),
          hair,
        );
        strands(const [
          [(41, 20), (50, 14), (59, 17)],
          [(39, 24), (48, 19), (57, 22)],
        ]);
      case _Hair.cropped:
        canvas.drawPath(
          _curve(const [
            (33.5, 41), (31, 24), (39, 18), (50, 12), (61, 18), //
            (69, 24), (66.5, 41), (65, 33), (62, 28), (50, 25), (38, 28),
            (35, 33), (33.5, 41),
          ]),
          hair,
        );
      case _Hair.fringeMan:
        canvas.drawPath(
          _curve(const [
            (33, 44), (28, 30), (35, 19), (43, 10), (56, 12), //
            (70, 15), (69, 31), (69, 39), (67, 44), (66, 37), (64, 33),
            (62, 34), (59, 31), (56, 35), (52, 31), (48, 36), (44, 31),
            (40, 36), (36, 34), (35, 40), (33, 44),
          ]),
          hair,
        );
        strands(const [
          [(53, 15), (45, 20), (44, 28)],
          [(56, 16), (55, 22), (57, 29)],
        ]);
      case _Hair.curls:
        for (final (x, y, r) in const [
          (35.0, 32.0, 5.0), (36.0, 24.0, 6.5), (43.0, 18.0, 7.0), //
          (52.0, 16.0, 7.0), (60.0, 19.0, 7.0), (65.0, 26.0, 6.0),
          (66.0, 33.0, 4.5), (44.0, 25.0, 6.0), (53.0, 24.0, 6.0),
          (60.0, 26.0, 5.0),
        ]) {
          canvas.drawCircle(Offset(x, y), r, hair);
        }
      case _Hair.bald:
        // A sheen instead of hair.
        canvas.drawOval(const Rect.fromLTRB(40, 20, 50, 25), _fill(0x1FFFFFFF));
      case _Hair.turban:
        canvas.drawPath(
          _curve(const [
            (31, 36), (26, 22), (36, 13), (50, 4), (64, 13), //
            (74, 22), (69, 36), (63, 29), (50, 23), (37, 29), (31, 36),
          ]),
          hair,
        );
        final fold = Paint()
          ..color = Color(_mix(color, 0xFF000000, 0.2))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3;
        for (final (a, b, c, d) in const [
          (31.0, 31.0, 46.0, 9.0), (31.5, 25.0, 42.0, 11.0), //
          (69.0, 31.0, 50.0, 11.0), (69.0, 25.0, 56.0, 10.0),
          (68.0, 35.0, 48.0, 17.0),
        ]) {
          canvas.drawLine(Offset(a, b), Offset(c, d), fold);
        }
      case _Hair.straight:
        canvas.drawPath(
          _curve(const [
            (50, 18), (37, 24), (36, 42), (35, 58), (37, 72), //
            (30, 72), (30, 60), (27, 20), (50, 12), (73, 20), (70, 60),
            (70, 72), (63, 72), (65, 58), (64, 42), (63, 24), (50, 18),
          ]),
          hair,
        );
        strands(const [
          [(45, 17), (34, 24), (33, 46)],
          [(55, 17), (66, 24), (67, 46)],
        ]);
      case _Hair.waves:
        // Parted at the side, one wave falling over the shoulder.
        canvas.drawPath(
          _curve(const [
            (43, 18), (34, 25), (36, 40), (37, 50), (32, 57), //
            (40, 64), (34, 74), (40, 82), (31, 90), (22, 84), (26, 74),
            (19, 66), (27, 56), (26, 42), (30, 29), (35, 11), (52, 12),
            (70, 13), (71, 34), (73, 46), (70, 55), (76, 63), (69, 71),
            (66, 64), (66, 52), (67, 38), (60, 29), (52, 22), (43, 18),
          ]),
          hair,
        );
        strands(const [
          [(41, 19), (31, 30), (32, 46)],
          [(30, 62), (34, 70), (29, 80)],
          [(50, 17), (64, 23), (68, 40)],
        ]);
      case _Hair.bob:
        canvas.drawPath(
          _curve(const [
            (57, 18), (46, 30), (36, 34), (35, 46), (38, 57), //
            (34, 63), (30, 58), (26, 44), (30, 29), (35, 11), (52, 12),
            (70, 14), (71, 34), (74, 48), (69, 60), (64, 64), (62, 57),
            (67, 45), (64, 32), (62, 23), (57, 18),
          ]),
          hair,
        );
        strands(const [
          [(53, 17), (43, 26), (34, 29)],
          [(60, 18), (67, 26), (68, 42)],
        ]);
      case _Hair.topBun || _Hair.lowBun || _Hair.braid:
        canvas.drawPath(
          _curve(const [
            (33, 45), (28, 28), (37, 19), (43, 13), (50, 13), //
            (57, 13), (63, 19), (72, 28), (67, 45), (66, 30), (50, 20.5),
            (34, 30), (33, 45),
          ]),
          hair,
        );
        strands(const [
          [(47, 16.5), (37, 21), (34, 32)],
          [(53, 16.5), (63, 21), (66, 32)],
        ]);
        if (style == _Hair.braid) {
          for (var i = 0; i < 5; i++) {
            canvas.save();
            canvas.translate(69.5 - i * 1.1, 58 + i * 7.2);
            canvas.rotate(i.isEven ? 0.45 : -0.45);
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset.zero,
                width: 10.5 - i * 0.5,
                height: 9,
              ),
              i.isEven ? hair : _fill(_mix(color, 0xFFFFFFFF, 0.1)),
            );
            canvas.restore();
          }
          canvas.drawRRect(
            RRect.fromLTRBR(61, 90, 69, 93.5, const Radius.circular(1.5)),
            _fill(0xFFE4B94F),
          );
        }
      case _Hair.bangs:
        canvas.drawPath(
          _curve(const [
            (30, 76), (29, 54), (30, 34), (33, 12), (50, 12), //
            (67, 12), (70, 34), (71, 54), (70, 76), (66, 78), (64, 74),
            (66, 54), (64, 34), (58, 37), (53, 33), (47, 37.5), (42, 33),
            (38, 36), (36, 34), (34, 54), (36, 74), (34, 78), (30, 76),
          ]),
          hair,
        );
        strands(const [
          [(50, 15), (43, 22), (42, 30)],
          [(53, 15), (58, 22), (57, 31)],
        ]);
      case _Hair.bigCurls:
        for (final (x, y, r) in const [
          (37.0, 25.0, 6.0), (44.0, 20.0, 6.5), (53.0, 20.0, 6.5), //
          (61.0, 24.0, 6.0), (33.0, 33.0, 4.5), (67.0, 33.0, 4.5),
        ]) {
          canvas.drawCircle(Offset(x, y), r, hair);
        }
      case _Hair.scarf:
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addPath(
              _curve(const [
                (31, 40), (30, 13), (50, 12), (70, 13), (69, 40), //
                (72, 62), (62, 72), (50, 78), (38, 72), (28, 62), (31, 40),
              ]),
              Offset.zero,
            )
            ..addOval(const Rect.fromLTRB(36, 22, 64, 62)),
          hair,
        );
        canvas.drawPath(
          _curve(const [
            (32, 62), (46, 78), (70, 66), (76, 78), (66, 92), //
            (44, 90), (30, 76), (28, 68), (32, 62),
          ]),
          _fill(_mix(color, 0xFF000000, 0.12)),
        );
    }
  }

  @override
  bool shouldRepaint(AvatarPainter oldDelegate) =>
      oldDelegate.index != index || oldDelegate.reporter != reporter;
}
