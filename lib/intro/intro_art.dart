import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The opening's stage is this many fine pixels across and down: the
/// mockup's screen (`docs/opening-cinematic/`).
const stageW = 480.0, stageH = 320.0;

/// A crisp paint: pixel art never smooths.
final crisp = Paint()
  ..isAntiAlias = false
  ..filterQuality = FilterQuality.none;

/// Fills [r] in [color], crisp.
void fill(Canvas c, double x, double y, double w, double h, Color color) =>
    c.drawRect(
      Rect.fromLTWH(x, y, w, h),
      Paint()
        ..isAntiAlias = false
        ..color = color,
    );

/// Rounds [v] to the coarse grid (two fine pixels).
double coarse(double v) => (v / 2).roundToDouble() * 2;

/// Colors of the opening's placeholder sprites (Skipper, the Lodge), as
/// the mockup drew them. Not on the game's palette yet: their art is to
/// be drawn (`docs/opening-cinematic-plan.md`).
abstract final class IntroColors {
  static const ink = Color(0xFF2B1A2E);
  static const teal = Color(0xFF3FAE9C);
  static const tealD = Color(0xFF24786F);
  static const tealL = Color(0xFF9AE6CC);
  static const eye = Color(0xFF1D4A66);
  static const eyeL = Color(0xFF4FA3D1);
  static const white = Color(0xFFFFFFFF);
  static const maroon = Color(0xFF8A2F3F);
  static const maroonD = Color(0xFF5A1F2C);
  static const cream = Color(0xFFF8EAD0);
  static const blue = Color(0xFF4A6FC4);
  static const blueD = Color(0xFF2E4A8C);
  static const blueL = Color(0xFF7D9BE0);
  static const pink = Color(0xFFF08AA0);
  static const blush = Color(0xFFF2A0A0);
  static const tan = Color(0xFFC8964F);
  static const tanD = Color(0xFF8E6330);
  static const gold = Color(0xFFF3C64A);
  static const wing = Color(0xFFE3F6FC);
  static const wingO = Color(0xFF7FC3D6);
  static const vein = Color(0xFFA9D8E6);
}

/// Draws a sprite a pixel at a time, as the mockup's `mk` did: pixels,
/// ellipses, outlined blobs, rects, lines and capsules.
class Px {
  Px(this.w, this.h) {
    canvas = Canvas(_rec);
  }

  final int w, h;
  final _rec = ui.PictureRecorder();
  late final Canvas canvas;

  void p(num x, num y, Color c) =>
      fill(canvas, x.floorToDouble(), y.floorToDouble(), 1, 1, c);

  void r(num x, num y, num w, num h, Color c) =>
      fill(canvas, x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble(), c);

  void e(num cx, num cy, num rx, num ry, Color c) {
    for (var y = (cy - ry - 1).floor(); y <= cy + ry + 1; y++) {
      for (var x = (cx - rx - 1).floor(); x <= cx + rx + 1; x++) {
        final dx = (x + .5 - cx) / rx, dy = (y + .5 - cy) / ry;
        if (dx * dx + dy * dy <= 1) p(x, y, c);
      }
    }
  }

  /// Blobs, each `(cx, cy, rx, ry, color)`, outlined together in [o].
  void b(List<(num, num, num, num, Color)> list, [Color o = IntroColors.ink]) {
    for (final (x, y, rx, ry, _) in list) {
      e(x, y, rx + 1, ry + 1, o);
    }
    for (final (x, y, rx, ry, c) in list) {
      e(x, y, rx, ry, c);
    }
  }

  void l(int x0, int y0, int x1, int y1, Color c) {
    final dx = (x1 - x0).abs(), sx = x0 < x1 ? 1 : -1;
    final dy = -(y1 - y0).abs(), sy = y0 < y1 ? 1 : -1;
    var err = dx + dy;
    for (;;) {
      p(x0, y0, c);
      if (x0 == x1 && y0 == y1) break;
      final e2 = 2 * err;
      if (e2 >= dy) {
        err += dy;
        x0 += sx;
      }
      if (e2 <= dx) {
        err += dx;
        y0 += sy;
      }
    }
  }

  void cap(num x0, num y0, num x1, num y1, num rad, Color c) {
    final n = math.sqrt(math.pow(x1 - x0, 2) + math.pow(y1 - y0, 2)).ceil();
    for (var i = 0; i <= n; i++) {
      e(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, rad, rad, c);
    }
  }

  ui.Image image() => _rec.endRecording().toImageSync(w, h);
}

/// Everything the opening draws with: the game's own egg, planter, room
/// and window view, and the mockup's placeholder Skipper.
class IntroArt {
  IntroArt._({
    required this.egg,
    required this.town,
    required this.room,
    required this.terrarium,
    required this.ladybug,
    required this.ladybugBaby,
  });

  /// The ladybug's egg sheet: rest, wobble left, wobble right, crack,
  /// burst, 32 × 34 each.
  final ui.Image egg;

  /// The window's view, shrunk onto the stage (480 × 360).
  final ui.Image town;
  final ui.Image room;
  final ui.Image terrarium;

  /// The game's grown ladybug and baby sheets, a frame per pose (as their
  /// manifest lists them), 76 wide.
  final ui.Image ladybug;
  final ui.Image ladybugBaby;

  /// The gardens' other families, placeholders like Skipper: an ant
  /// carrying an egg and its little ones, caterpillars inching (flat, then
  /// arched) and a butterfly (wings open, then half shut). Two frames each.
  late final List<ui.Image> ant = [_ant(0), _ant(1)];
  late final List<ui.Image> antKid = [_antKid(0), _antKid(1)];
  late final List<ui.Image> caterpillar = [
    _caterpillar(false),
    _caterpillar(true),
  ];
  late final List<ui.Image> butterfly = [_butterfly(true), _butterfly(false)];

  /// A summer sky.
  late final ui.Image daySky = _bands(const [
    Color(0xFF8CC8EC),
    Color(0xFFA6D6EE),
    Color(0xFFC2E2EE),
    Color(0xFFDCEDE6),
    Color(0xFFF2F0DA),
  ]);

  late final ui.Image courier = _courier();
  late final List<ui.Image> wings = [for (final ws in _wingFrames) _wing(ws)];

  /// Skipper's portrait, mouth shut then open.
  late final List<ui.Image> portraits = [_portrait(false), _portrait(true)];

  late final ui.Image stormSky = _bands(const [
    Color(0xFF151832),
    Color(0xFF1B2040),
    Color(0xFF222A4F),
    Color(0xFF2B3660),
    Color(0xFF34416E),
  ]);
  late final ui.Image dawnSky = _bands(const [
    Color(0xFF5B5A9A),
    Color(0xFF8A6FA8),
    Color(0xFFC98AA8),
    Color(0xFFF2A99A),
    Color(0xFFFFD3A1),
  ]);

  static const townFile = 'assets/images/intro/town.png';

  static Future<IntroArt> load() async {
    final [
      egg,
      town,
      room,
      terrarium,
      ladybug,
      ladybugBaby,
    ] = await Future.wait([
      _image('assets/images/critters/ladybug_egg.png'),
      _image(townFile),
      _image('assets/images/room.png'),
      _image('assets/images/terrarium.png'),
      _image('assets/images/critters/ladybug.png'),
      _image('assets/images/critters/ladybug_baby.png'),
    ]);
    return IntroArt._(
      egg: egg,
      town: town,
      room: room,
      terrarium: terrarium,
      ladybug: ladybug,
      ladybugBaby: ladybugBaby,
    );
  }

  static Future<ui.Image> _image(String path) async {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static ui.Image _courier() {
    const c = IntroColors.ink;
    final px = Px(46, 33)
      ..l(22, 24, 21, 27, c)
      ..l(25, 24, 26, 27, c)
      ..l(28, 23, 30, 26, c)
      ..b([
        (11, 22, 9, 1.6, IntroColors.teal),
        (24, 21.5, 4, 3.2, IntroColors.teal),
        (30.5, 20.5, 3.2, 3, IntroColors.teal),
        (22.5, 15.5, 2.6, 3, IntroColors.maroon),
        (25, 10.5, 3.6, 3.2, IntroColors.maroon),
      ])
      ..r(4, 21, 14, 1, IntroColors.tealL);
    for (final x in [5, 8, 11, 14, 17]) {
      px.r(x, 21, 1, 2, IntroColors.tealD);
    }
    px
      ..p(1, 22, IntroColors.tealD)
      ..e(23, 20, 2, 1, IntroColors.tealL)
      ..e(31.6, 19.6, 2.2, 2.2, IntroColors.eye)
      ..p(32, 18, IntroColors.white)
      ..p(31, 20, IntroColors.eyeL)
      ..e(26.4, 11.3, 2.4, 2.1, IntroColors.cream)
      ..r(27, 10, 1, 2, c)
      ..p(28, 10, IntroColors.white)
      ..p(28, 12, IntroColors.blush)
      ..r(22, 6, 6, 2, IntroColors.blue)
      ..r(23, 5, 4, 1, IntroColors.blue)
      ..r(27, 7, 3, 1, IntroColors.blueD)
      ..r(23, 4, 4, 1, c)
      ..p(22, 5, c)
      ..p(27, 5, c)
      ..p(21, 6, c)
      ..p(21, 7, c)
      ..p(30, 7, c)
      ..p(24, 6, IntroColors.gold)
      ..l(23, 4, 21, 1, c)
      ..p(20, 0, IntroColors.pink)
      ..p(21, 0, IntroColors.pink)
      ..l(26, 4, 28, 1, c)
      ..p(29, 0, IntroColors.pink)
      ..p(28, 0, IntroColors.pink)
      ..b([(20, 16.5, 1.6, 1.6, IntroColors.tan)])
      ..p(19, 16, IntroColors.tanD)
      ..l(21, 14, 25, 13, IntroColors.tanD)
      ..p(24, 18, IntroColors.maroonD)
      ..p(25, 19, IntroColors.maroonD);
    return px.image();
  }

  static const _wingFrames = [
    [(23, 19, 13, 9, 1.8), (24, 19, 10, 13, 1.6)],
    [(23, 19, 9, 17, 1.8), (24, 20, 8, 20, 1.5)],
    [(23, 21, 12, 27, 1.7), (24, 21, 10, 24, 1.5)],
    [(23, 19, 9, 17, 1.8), (24, 20, 8, 20, 1.5)],
  ];

  static ui.Image _wing(List<(int, int, int, int, double)> ws) {
    final px = Px(46, 33);
    for (final (x0, y0, x1, y1, r) in ws) {
      px.cap(x0, y0, x1, y1, r + 1, IntroColors.wingO);
    }
    for (final (x0, y0, x1, y1, r) in ws) {
      px.cap(x0, y0, x1, y1, r, IntroColors.wing);
    }
    for (final (x0, y0, x1, y1, _) in ws) {
      px.l(
        x0,
        y0,
        (x1 + (x0 - x1) * .15).round(),
        (y1 + (y0 - y1) * .15).round(),
        IntroColors.vein,
      );
    }
    return px.image();
  }

  static ui.Image _portrait(bool open) {
    const k = IntroColors.ink;
    final px = Px(32, 32)
      ..b([(16, 34, 11, 5, IntroColors.maroon)])
      ..l(11, 7, 7, 2, k)
      ..l(21, 7, 25, 2, k)
      ..b([
        (6.5, 2, 1.4, 1.4, IntroColors.pink),
        (25.5, 2, 1.4, 1.4, IntroColors.pink),
      ])
      ..b([(16, 20, 11, 9.5, IntroColors.maroon)])
      ..e(16, 23, 8, 6, IntroColors.cream)
      ..b([(16, 10, 10, 4.5, IntroColors.blue)])
      ..r(10, 7, 4, 1, IntroColors.blueL)
      ..r(5, 13, 22, 2, IntroColors.blueD)
      ..r(4, 13, 1, 2, k)
      ..r(27, 13, 1, 2, k)
      ..r(5, 15, 22, 1, k)
      ..e(16, 9.5, 1.6, 1.6, IntroColors.gold)
      ..e(12, 22, 1.6, 2.6, k)
      ..e(20, 22, 1.6, 2.6, k)
      ..p(12, 21, IntroColors.white)
      ..p(20, 21, IntroColors.white)
      ..p(11, 20, IntroColors.white)
      ..p(19, 20, IntroColors.white)
      ..e(8.5, 25.5, 1.7, 1, IntroColors.blush)
      ..e(23.5, 25.5, 1.7, 1, IntroColors.blush);
    if (open) {
      px
        ..b([(16, 27.6, 1.8, 1.4, const Color(0xFF7A2A3A))])
        ..p(16, 28, IntroColors.pink)
        ..p(15, 28, IntroColors.pink);
    } else {
      px
        ..p(14, 27, k)
        ..p(15, 28, k)
        ..p(16, 28, k)
        ..p(17, 28, k)
        ..p(18, 27, k);
    }
    return px.image();
  }

  static const _antShine = Color(0xFFB04A5A);

  /// A grown ant facing right, an egg in its jaws, legs in step [f].
  static ui.Image _ant(int f) {
    const k = IntroColors.ink;
    final px = Px(34, 22);
    for (final (i, x) in [12, 15, 18].indexed) {
      final swing = (i + f).isEven ? -2 : 2;
      px.l(x, 14, x + swing, 20, k);
    }
    px
      ..l(23, 8, 26, 3, k)
      ..l(26, 3, 29, 4, k)
      ..p(29, 4, IntroColors.pink)
      ..l(21, 8, 22, 3, k)
      ..p(22, 2, IntroColors.pink)
      ..b([
        (7, 13, 5.5, 4, IntroColors.maroon),
        (12, 14, 1.5, 1.5, IntroColors.maroon),
        (15.5, 13, 3, 2.5, IntroColors.maroon),
        (22, 11, 4, 3.5, IntroColors.maroon),
      ])
      ..r(5, 10, 3, 1, _antShine)
      ..r(20, 8, 2, 1, _antShine)
      ..e(23.6, 10.4, 1.1, 1.4, k)
      ..p(23, 9, IntroColors.white)
      ..p(24, 13, IntroColors.blush)
      ..b([(29, 13, 3, 2.2, IntroColors.cream)])
      ..p(28, 12, IntroColors.white);
    return px.image();
  }

  /// A little ant: a big head, short legs.
  static ui.Image _antKid(int f) {
    const k = IntroColors.ink;
    final px = Px(19, 14);
    for (final (i, x) in [7, 9].indexed) {
      final swing = (i + f).isEven ? -1 : 1;
      px.l(x, 9, x + swing, 12, k);
    }
    px
      ..l(14, 5, 16, 2, k)
      ..p(17, 2, IntroColors.pink)
      ..b([
        (4, 8, 3, 2.5, IntroColors.maroon),
        (8.5, 8.5, 2, 1.6, IntroColors.maroon),
        (13.5, 7.5, 3.2, 3, IntroColors.maroon),
      ])
      ..p(12, 5, _antShine)
      ..p(15, 7, k)
      ..p(15, 6, IntroColors.white)
      ..p(15, 9, IntroColors.blush);
    return px.image();
  }

  static const _leafGreen = Color(0xFF7CC45A);
  static const _leafLight = Color(0xFFB6E07A);

  /// A baby caterpillar facing right, flat or arched mid-inch.
  static ui.Image _caterpillar(bool arched) {
    const k = IntroColors.ink;
    final px = Px(28, 16);
    const hump = [0, 2, 4, 2, 0];
    final segs = [
      for (var i = 0; i < 5; i++)
        (4.0 + i * (arched ? 3.4 : 4), 11.0 - (arched ? hump[i] : 0)),
    ];
    for (final (x, y) in segs) {
      if (y > 10) px.r(x, y + 3, 1, 2, k);
    }
    px
      ..l(22, 6, 21, 2, k)
      ..l(25, 6, 26, 2, k)
      ..p(21, 1, IntroColors.gold)
      ..p(26, 1, IntroColors.gold)
      ..b([
        for (final (x, y) in segs) (x, y, 3, 3, _leafGreen),
        (arched ? 21.0 : 23.0, 9.0, 3.8, 3.6, _leafGreen),
      ]);
    for (final (x, y) in segs) {
      px.p(x, y - 2, _leafLight);
    }
    final hx = arched ? 21 : 23;
    px
      ..p(hx + 1, 8, k)
      ..p(hx + 1, 7, IntroColors.white)
      ..p(hx + 2, 10, IntroColors.blush)
      ..p(hx - 1, 7, _leafLight);
    return px.image();
  }

  /// A butterfly seen from the front, wings open or half shut.
  static ui.Image _butterfly(bool open) {
    const k = IntroColors.ink;
    const upper = Color(0xFFF08AA0), lower = Color(0xFFF7B9C6);
    final px = Px(36, 30)
      ..l(17, 5, 14, 1, k)
      ..l(19, 5, 22, 1, k)
      ..p(13, 0, IntroColors.gold)
      ..p(23, 0, IntroColors.gold);
    if (open) {
      px
        ..b([
          (10, 11, 8, 7, upper),
          (26, 11, 8, 7, upper),
          (12, 21, 5.5, 5, lower),
          (24, 21, 5.5, 5, lower),
        ])
        ..e(9, 10, 2, 2, IntroColors.gold)
        ..e(27, 10, 2, 2, IntroColors.gold)
        ..p(6, 14, IntroColors.cream)
        ..p(29, 14, IntroColors.cream);
    } else {
      px
        ..b([
          (13, 10, 4, 7, upper),
          (23, 10, 4, 7, upper),
          (14, 20, 3, 5, lower),
          (22, 20, 3, 5, lower),
        ])
        ..p(13, 9, IntroColors.gold)
        ..p(23, 9, IntroColors.gold);
    }
    px
      ..cap(18, 9, 18, 23, 1.4, IntroColors.maroonD)
      ..b([(18, 7, 2.6, 2.4, IntroColors.maroon)])
      ..p(17, 7, IntroColors.white)
      ..p(19, 7, IntroColors.white)
      ..p(16, 8, IntroColors.blush)
      ..p(20, 8, IntroColors.blush);
    return px.image();
  }

  /// A sky of dithered bands, top to bottom, on coarse pixels.
  static ui.Image _bands(List<Color> cols) {
    final px = Px(stageW.toInt(), stageH.toInt());
    final step = stageH / cols.length;
    for (var y = 0; y < stageH; y += 2) {
      for (var x = 0; x < stageW; x += 2) {
        var b = y / step;
        final f = b - b.floor();
        if (f > .75 && ((x + y) ~/ 2).isEven) b += 1;
        if (f > .88) b += 1;
        px.r(x, y, 2, 2, cols[math.min(cols.length - 1, b.floor())]);
      }
    }
    return px.image();
  }
}
