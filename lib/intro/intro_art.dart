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

/// Colors of the opening's placeholder sprites (the Lodge, the gardens), as
/// the mockup drew them. Not on the game's palette yet: their art is to
/// be drawn (`docs/opening-cinematic-plan.md`).
abstract final class IntroColors {
  static const ink = Color(0xFF2B1A2E);
  static const white = Color(0xFFFFFFFF);
  static const maroon = Color(0xFF8A2F3F);
  static const maroonD = Color(0xFF5A1F2C);
  static const cream = Color(0xFFF8EAD0);
  static const pink = Color(0xFFF08AA0);
  static const blush = Color(0xFFF2A0A0);
  static const gold = Color(0xFFF3C64A);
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
/// and window view, Piper, and the mockup's placeholders.
class IntroArt {
  IntroArt._({
    required this.egg,
    required this.town,
    required this.room,
    required this.terrarium,
    required this.ladybug,
    required this.ladybugBaby,
    required this.courier,
    required this.basket,
    required this.wings,
    required this.portraits,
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

  /// Piper on her dragonfly (`art/pipeline/build_piper.py`), facing
  /// right: wings off and her basket empty, [courierSize] across and down.
  final ui.Image courier;

  /// Her basket's front, drawn over the egg riding in it.
  final ui.Image basket;

  /// The dragonfly's wings, [wingFrames] frames side by side, folding and
  /// spreading.
  final ui.Image wings;

  /// Piper's portrait, mouth shut then open.
  final List<ui.Image> portraits;

  static const courierSize = Size(150, 122);
  static const wingFrames = 4;

  /// Where the egg's foot sits in her basket, in [courier]'s pixels.
  static const eggSeat = Offset(57, 79);

  /// The gardens' other families, placeholders like Piper: an ant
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
      courier,
      basket,
      wings,
      portrait,
      talking,
    ] = await Future.wait([
      _image('assets/images/critters/ladybug_egg.png'),
      _image(townFile),
      _image('assets/images/room.png'),
      _image('assets/images/terrarium.png'),
      _image('assets/images/critters/ladybug.png'),
      _image('assets/images/critters/ladybug_baby.png'),
      _image('$_piper.png'),
      _image('${_piper}_basket.png'),
      _image('${_piper}_wings.png'),
      _image('${_piper}_portrait.png'),
      _image('${_piper}_portrait_talk.png'),
    ]);
    return IntroArt._(
      egg: egg,
      town: town,
      room: room,
      terrarium: terrarium,
      ladybug: ladybug,
      ladybugBaby: ladybugBaby,
      courier: courier,
      basket: basket,
      wings: wings,
      portraits: [portrait, talking],
    );
  }

  static const _piper = 'assets/images/intro/piper';

  static Future<ui.Image> _image(String path) async {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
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
