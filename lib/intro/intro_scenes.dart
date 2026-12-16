import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'intro_art.dart';
import 'opening_lines.dart';

/// What every scene draws with: the art, the opening's clock and whether
/// motion is reduced.
class IntroStage {
  IntroStage(this.art);

  final IntroArt art;
  double clock = 0;
  bool reduceMotion = false;

  /// The egg's frame [frame] with its foot at ([x], [y]), [s] times its
  /// size, turned [rot] quarter turns.
  void egg(
    Canvas c,
    int frame,
    double x,
    double y, {
    double s = 1,
    int rot = 0,
  }) {
    c
      ..save()
      ..translate(x.roundToDouble(), (y - 17 * s).roundToDouble());
    if (rot != 0) c.rotate(rot * math.pi / 2);
    c
      ..drawImageRect(
        art.egg,
        Rect.fromLTWH(frame * 32.0, 0, 32, 34),
        Rect.fromLTWH(-16 * s, -17 * s, 32 * s, 34 * s),
        crisp,
      )
      ..restore();
  }

  /// Piper on her dragonfly, the egg in her basket while she carries it.
  /// Her pixels are [Courier.s] halves of the stage's, and her basket's egg
  /// is [Courier.eggS] times its size, with its foot at
  /// ([Courier.x] + 25 s, [Courier.y] + 27 s + 34 [Courier.eggS]).
  void courier(Canvas c, Courier k) {
    final s = k.s, q = s / 2;
    const size = IntroArt.courierSize, seat = IntroArt.eggSeat;
    final flap = reduceMotion ? 0 : (clock * 22).floor() % IntroArt.wingFrames;
    final bob = k.landed || reduceMotion ? 0.0 : math.sin(clock * 5) * s;
    final footX = 25 * s, footY = 27 * s + 34 * k.eggS;
    c
      ..save()
      ..translate(
        (k.x + footX - seat.dx * q).roundToDouble(),
        (k.y + footY - seat.dy * q + bob).roundToDouble(),
      );
    if (k.face < 0) {
      c
        ..translate(size.width * q, 0)
        ..scale(-1, 1);
    }
    final dst = Rect.fromLTWH(0, 0, size.width * q, size.height * q);
    c
      ..drawImageRect(
        art.wings,
        Rect.fromLTWH(flap * size.width, 0, size.width, size.height),
        dst,
        Paint()
          ..filterQuality = FilterQuality.none
          ..color = const Color(0xE6000000),
      )
      ..drawImageRect(art.courier, Offset.zero & size, dst, crisp);
    if (k.carry) {
      egg(c, 0, seat.dx * q, seat.dy * q, s: k.eggS);
      c.drawImageRect(art.basket, Offset.zero & size, dst, crisp);
    }
    c.restore();
  }

  /// A soft warm light round ([x], [y]).
  void sun(Canvas c, double x, double y, double r, double a) {
    c.drawRect(
      const Rect.fromLTWH(0, 0, stageW, stageH),
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = ui.Gradient.radial(Offset(x, y), r, [
          Color.fromRGBO(255, 240, 200, a),
          const Color.fromRGBO(255, 240, 200, 0),
        ]),
    );
  }
}

/// Piper's place and pose on the stage.
class Courier {
  Courier({
    required this.x,
    required this.y,
    this.s = 2,
    this.carry = false,
    this.eggS = 1,
  });

  double x, y;

  /// How big it's drawn: its pixels are this many halves of the stage's.
  double s;
  int face = 1;
  bool carry;
  bool landed = false;
  double eggS;
}

/// A scene: drawn once a frame, [dt] seconds after the last.
abstract class IntroScene {
  IntroScene(this.stage);

  final IntroStage stage;
  void paint(Canvas c, double dt);
}

class _Drop {
  _Drop(this.x, this.y, this.v, this.k);
  double x, y;
  final double v, k;
}

List<_Drop> _drops(int n, int seed) {
  final r = math.Random(seed);
  return [
    for (var i = 0; i < n; i++)
      _Drop(
        r.nextDouble() * stageW,
        r.nextDouble() * stageH,
        .7 + r.nextDouble() * .6,
        r.nextDouble(),
      ),
  ];
}

/// Rain falling slantwise, [amount] of [drops] of it. Held still with
/// Reduce Motion.
void _rain(
  Canvas c,
  IntroStage stage,
  List<_Drop> drops,
  double dt, {
  double amount = 1,
}) {
  final n = (drops.length * amount).floor();
  for (var i = 0; i < n; i++) {
    final d = drops[i];
    if (!stage.reduceMotion) {
      d
        ..y += dt * 420 * d.v
        ..x += dt * 120 * d.v;
      if (d.y > stageH) {
        d
          ..y -= stageH + 10
          ..x = (d.x + 173) % stageW;
      }
      if (d.x > stageW) d.x -= stageW;
    }
    final x = coarse(d.x), y = coarse(d.y);
    final col = const Color(0xFF9FB4E0).withValues(alpha: .45 + d.k * .4);
    fill(c, x, y, 2, 2, col);
    fill(c, x - 2, y - 4, 2, 2, col);
    fill(c, x - 2, y - 6, 2, 2, col);
  }
}

/// A black stage.
class BlackScene extends IntroScene {
  BlackScene(super.stage);

  @override
  void paint(Canvas c, double dt) {}
}

/// The town by the sea, from the Lodge's window: by day with birds and the
/// lighthouse winking, or at night in the storm.
class TownScene extends IntroScene {
  TownScene(super.stage, {this.pan = 0, this.storm = false});

  double pan;
  final bool storm;
  Courier? courier;

  /// Far birds, each `[x, y, speed]`.
  final _birds = [
    [-20.0, 70.0, 14.0],
    [-60.0, 82.0, 12.0],
    [-40.0, 64.0, 13.0],
  ];
  final _rainDrops = _drops(160, 7);
  final _clouds = _drops(7, 3);

  @override
  void paint(Canvas c, double dt) {
    final clock = stage.clock;
    c.drawImage(stage.art.town, Offset(0, -pan.roundToDouble()), crisp);
    const lx = 388.0;
    final ly = 196 - pan.roundToDouble();
    if (storm) {
      fill(c, 0, 0, stageW, stageH, const Color.fromRGBO(14, 16, 42, .74));
      for (final cl in _clouds) {
        if (!stage.reduceMotion) {
          cl.x = (cl.x + dt * 10 * cl.v) % (stageW + 120);
        }
        final cx = cl.x - 60, cy = 20 + cl.k * 110;
        for (var i = -3; i <= 3; i++) {
          final up = 3 - i.abs();
          fill(
            c,
            coarse(cx + i * 14),
            coarse(cy - up * 4),
            18,
            14 + up * 6.0,
            const Color(0xFF262C52),
          );
        }
      }
      final a = stage.reduceMotion ? -.4 : clock * .9;
      final beam = Path()
        ..moveTo(lx, ly)
        ..lineTo(lx + math.cos(a - .09) * 600, ly + math.sin(a - .09) * 140)
        ..lineTo(lx + math.cos(a + .09) * 600, ly + math.sin(a + .09) * 140)
        ..close();
      c.drawPath(
        beam,
        Paint()
          ..blendMode = BlendMode.screen
          ..color = const Color.fromRGBO(255, 236, 170, .18),
      );
      fill(c, lx - 2, ly - 2, 4, 4, const Color(0xFFFFE9A8));
      _rain(c, stage, _rainDrops, dt);
    } else {
      fill(c, 0, 0, stageW, stageH, const Color.fromRGBO(255, 190, 140, .12));
      if ((clock * 1.2).floor() % 3 == 0 && !stage.reduceMotion) {
        fill(c, lx - 2, ly, 4, 2, const Color(0xFFFFFBE8));
        fill(c, lx, ly - 2, 2, 6, const Color(0xFFFFFBE8));
      }
      if (!stage.reduceMotion) {
        for (final b in _birds) {
          b[0] += dt * b[2];
          if (b[0] > stageW + 20) b[0] = -20;
          final up = (clock * 4 + b[2]).floor().isOdd;
          final x = coarse(b[0]), y = coarse(b[1] - pan * .5);
          const col = Color(0xFF3B4A6B);
          if (up) {
            fill(c, x, y, 2, 2, col);
            fill(c, x + 4, y, 2, 2, col);
            fill(c, x + 2, y + 2, 2, 2, col);
          } else {
            fill(c, x, y + 2, 6, 2, col);
          }
        }
      }
    }
    if (courier case final k?) {
      if (!stage.reduceMotion) {
        for (var i = 0; i < 4; i++) {
          fill(
            c,
            (k.x - 30 - i * 26 - (clock * 200 % 26)).roundToDouble(),
            (k.y + 30 + i * 9).roundToDouble(),
            18,
            2,
            const Color.fromRGBO(255, 255, 255, .55),
          );
        }
      }
      stage.courier(c, k);
    }
  }
}

/// The ladybug's clutch on a broad leaf, the branch tossing in the storm.
class BranchScene extends IntroScene {
  BranchScene(super.stage);

  /// The hero egg's frame, place and turn while it's apart from its
  /// clutch (null: where it was laid).
  int eggFrame = 0;
  double? eggX, eggY;
  int eggRot = 0;

  /// Whether the hero egg is still drawn.
  bool showsEgg = true;

  /// Whether the hero egg wobbles in the wind.
  bool wobbling = true;

  /// Where the hero egg sits in its clutch, as last drawn.
  double heroX = 345, heroY = 200;

  final _rainDrops = _drops(140, 11);
  static const _leaves = [
    (40.0, -18.0),
    (120.0, -22.0),
    (200.0, 14.0),
    (90.0, 16.0),
    (170.0, -20.0),
    (20.0, 12.0),
  ];
  static const _clutch = [
    (-30.0, 0.0),
    (0.0, -2.0),
    (30.0, 0.0),
    (-45.0, 12.0),
    (-15.0, 13.0),
    (15.0, 12.0),
  ];

  @override
  void paint(Canvas c, double dt) {
    final clock = stage.clock, rm = stage.reduceMotion;
    c.drawImage(stage.art.stormSky, Offset.zero, crisp);
    final wind = rm
        ? 0.0
        : math.sin(clock * 7) * 3 + math.sin(clock * 13) * 1.5;
    double by(double x) => 214 - x * .12 + wind * (x / 300);
    for (var x = 0.0; x < 330; x += 2) {
      final y = coarse(by(x));
      final th = ((22 - x * .03).round() & ~1).toDouble();
      fill(c, x, y - 2, 2, th + 4, const Color(0xFF2E1D16));
      fill(c, x, y, 2, th, const Color(0xFF6B4A33));
      fill(c, x, y, 2, 2, const Color(0xFF8A6446));
    }
    for (final (lx, ly) in _leaves) {
      final y = by(lx) + ly + (rm ? 0 : math.sin(clock * 9 + lx) * 2);
      for (var dy = -10; dy <= 10; dy += 2) {
        for (var dx = -24; dx <= 24; dx += 2) {
          final e = math.pow(dx / 24, 2) + math.pow(dy / 10, 2);
          if (e > 1) continue;
          fill(
            c,
            coarse(lx + dx + wind * .5),
            coarse(y + dy),
            2,
            2,
            e > .7
                ? const Color(0xFF1F3D22)
                : dy < 0
                ? const Color(0xFF5F9A43)
                : const Color(0xFF3F7A34),
          );
        }
      }
    }
    // The broad leaf the clutch was laid on.
    final lx = 300 + coarse(wind), ly = coarse(by(300) - 14);
    fill(c, lx - 92, ly + 8, 14, 6, const Color(0xFF2E1D16));
    fill(c, lx - 92, ly + 10, 14, 2, const Color(0xFF5A7A34));
    for (var dy = -26; dy <= 26; dy += 2) {
      for (var dx = -84; dx <= 84; dx += 2) {
        final tip = dx > 0 ? 1 + dx / 160 : 1;
        final e = math.pow(dx / 84, 2) + math.pow(dy * tip / 26, 2);
        if (e > 1) continue;
        var col = e > .82
            ? const Color(0xFF1F3D22)
            : dy < -6
            ? const Color(0xFF6FAE4C)
            : dy < 8
            ? const Color(0xFF5A9A40)
            : const Color(0xFF467F35);
        if ((dy - dx * .04).abs() < 2 && e < .9) col = const Color(0xFFA9D46C);
        if (e < .8 && ((dx + 200) % 28 - dy.abs() * .9).abs() < 1.5) {
          col = const Color(0xFF86C05A);
        }
        fill(c, lx + dx, ly + 10 + dy, 2, 2, col);
      }
    }
    for (final (i, (dx, dy)) in _clutch.indexed) {
      final f = !rm && (clock * 7 + i * 1.7).floor() % 6 < 2 ? 1 + i % 2 : 0;
      stage.egg(c, f, lx + dx, ly + dy, s: 2);
    }
    heroX = lx + 45;
    heroY = ly + 12;
    if (showsEgg) {
      final f = wobbling && !rm ? 1 + (clock / .14).floor() % 2 : eggFrame;
      stage.egg(c, f, eggX ?? heroX, eggY ?? heroY, s: 2, rot: eggRot);
    }
    if (!rm) {
      for (var i = 0; i < 5; i++) {
        final x = ((clock * 520 + i * 137) % (stageW + 200)) - 100;
        fill(
          c,
          coarse(x),
          30.0 + i * 37,
          40.0 + i * 8,
          2,
          const Color.fromRGBO(230, 240, 255, .5),
        );
      }
    }
    _rain(c, stage, _rainDrops, dt);
  }
}

/// A rain gutter on the harbor side of town, the storm passing into dawn.
class GutterScene extends IntroScene {
  GutterScene(super.stage, {this.dawn = 0, this.rain = 1});

  /// How far night has turned to dawn, 0 to 1.
  double dawn;

  /// How much rain still falls, 0 to 1.
  double rain;

  /// The egg's place along the gutter, or null once it's picked up.
  double? eggX = 300;
  Courier? courier;

  final _rainDrops = _drops(120, 21);
  final _ripples = <List<double>>[];
  final _r = math.Random(9);
  late final ui.Image _tiles = _tilesImage();

  static ui.Image _tilesImage() {
    final px = Px(stageW.toInt(), stageH.toInt());
    for (var row = 0; row < 7; row++) {
      for (var x = -20; x < stageW + 20; x += 24) {
        final ox = x + (row % 2) * 12, y = 214 + row * 16;
        for (var dy = 0; dy < 16; dy += 2) {
          for (var dx = 0; dx < 24; dx += 2) {
            final e = math.pow((dx - 11) / 12, 2) + math.pow((dy - 2) / 14, 2);
            if (e > 1) continue;
            px.r(
              ox + dx,
              y + dy,
              2,
              2,
              e > .78
                  ? const Color(0xFF2C3552)
                  : dy < 4
                  ? const Color(0xFF8EA3C4)
                  : const Color(0xFF5D6F94),
            );
          }
        }
      }
    }
    return px.image();
  }

  @override
  void paint(Canvas c, double dt) {
    final clock = stage.clock, rm = stage.reduceMotion;
    c.drawImage(stage.art.stormSky, Offset.zero, crisp);
    if (dawn > 0) {
      c.drawImage(
        stage.art.dawnSky,
        Offset.zero,
        Paint()
          ..filterQuality = FilterQuality.none
          ..color = Color.fromRGBO(0, 0, 0, dawn),
      );
      stage.sun(c, 400, 120, 220, .35 * dawn);
    }
    // Far roofs.
    final roof = dawn > .5 ? const Color(0xFF6A5F8E) : const Color(0xFF202546);
    for (var x = 0.0; x < stageW; x += 2) {
      final h = 70 + coarse(math.sin(x * .05) * 8 + (x % 120 < 60 ? 10 : 0));
      fill(c, x, 160 - h + 50, 2, h, roof);
    }
    c.drawImage(_tiles, Offset.zero, crisp);
    if (dawn < 1) {
      fill(
        c,
        0,
        170,
        stageW,
        stageH,
        Color.fromRGBO(14, 16, 42, .45 * (1 - dawn)),
      );
    }
    // The gutter's trough.
    fill(c, 0, 186, stageW, 30, const Color(0xFF2A2F3A));
    fill(c, 0, 188, stageW, 26, const Color(0xFF7D8794));
    fill(c, 0, 188, stageW, 4, const Color(0xFFB9C2CC));
    fill(c, 0, 210, stageW, 4, const Color(0xFF5C6674));
    fill(c, 0, 194, stageW, 6, const Color(0xFF3E5A8A));
    final flow = rm ? 0 : (clock * 20).floor() % 16;
    for (var x = flow.toDouble(); x < stageW; x += 16) {
      fill(c, x, 194, 6, 2, const Color(0xFF6F8FC0));
    }
    if (!rm && rain > 0 && _r.nextDouble() < dt * 6 * rain) {
      _ripples.add([coarse(_r.nextDouble() * stageW), 0]);
    }
    for (var i = _ripples.length - 1; i >= 0; i--) {
      final p = _ripples[i];
      p[1] += dt;
      final w = (p[1] * 30).roundToDouble() * 2;
      final col = Color.fromRGBO(200, 220, 255, (1 - p[1] / .6).clamp(0, 1));
      fill(c, p[0] - w, 196, 2, 2, col);
      fill(c, p[0] + w, 196, 2, 2, col);
      if (p[1] > .6) _ripples.removeAt(i);
    }
    if (eggX case final x?) {
      final shiver = !rm && clock % 2.6 < .5 ? 1 + (clock * 10).floor() % 2 : 0;
      stage.egg(c, shiver, x, 200, s: 2);
    }
    if (courier case final k?) stage.courier(c, k);
    _rain(c, stage, _rainDrops, dt, amount: rain);
  }
}

/// Inside the Lodge: the planter under its window, as the game shows it.
class RoomScene extends IntroScene {
  RoomScene(super.stage);

  bool egg = false;
  Courier? courier;

  @override
  void paint(Canvas c, double dt) {
    final art = stage.art;
    c
      ..drawImageRect(
        art.room,
        const Rect.fromLTWH(0, 200, 1, 320),
        const Rect.fromLTWH(0, 0, 24, 320),
        crisp,
      )
      ..drawImageRect(
        art.room,
        const Rect.fromLTWH(431, 200, 1, 320),
        const Rect.fromLTWH(456, 0, 24, 320),
        crisp,
      )
      ..drawImageRect(
        art.room,
        const Rect.fromLTWH(0, 200, 432, 320),
        const Rect.fromLTWH(24, 0, 432, 320),
        crisp,
      )
      ..drawImageRect(
        art.terrarium,
        const Rect.fromLTWH(0, 40, 352, 320),
        const Rect.fromLTWH(64, 0, 352, 320),
        crisp,
      );
    stage.sun(c, 110, 0, 260, .18);
    if (egg) {
      const shade = Color.fromRGBO(30, 50, 10, .28);
      fill(c, 228, 194, 24, 4, shade);
      fill(c, 232, 192, 16, 2, shade);
      final clock = stage.clock;
      final shiver = !stage.reduceMotion && clock % 3.2 < .45
          ? 1 + (clock * 10).floor() % 2
          : 0;
      stage.egg(c, shiver, 240, 196);
    }
    if (courier case final k?) stage.courier(c, k);
  }
}

/// The Ladybug Lodge from outside: a cottage on the hill over the harbor.
/// A placeholder, as the mockup drew it, till its painting is done.
class LodgeScene extends IntroScene {
  LodgeScene(super.stage);

  Courier? courier;

  final _r = math.Random(31);
  final _smoke = <List<double>>[];
  late final ui.Image _ground = _groundImage();
  late final ui.Image _house = _houseImage();
  late final _sign = [
    _text(OpeningLines.title, 12, FontWeight.w700, const Color(0xFF3A2433)),
    _text(OpeningLines.subtitle, 9, FontWeight.w500, const Color(0xFF7A4F33)),
  ];

  static TextPainter _text(String s, double size, FontWeight w, Color c) =>
      TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontSize: size, fontWeight: w, color: c),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  static double _hill(double x) =>
      196 + (math.pow((x - 250) / 250, 2) * 22 / 2).roundToDouble() * 2;

  ui.Image _groundImage() {
    final px = Px(stageW.toInt(), stageH.toInt());
    for (var x = 0; x < stageW; x += 2) {
      final top = _hill(x.toDouble()).toInt();
      for (var y = top; y < stageH; y += 2) {
        final d = y - top;
        var col = d < 2
            ? const Color(0xFFA7D468)
            : d < 6 && (x ~/ 2 + y ~/ 2).isOdd
            ? const Color(0xFFA7D468)
            : d < 40
            ? const Color(0xFF6FA84A)
            : const Color(0xFF5C9440);
        if (d > 8 && _r.nextDouble() < .04) col = const Color(0xFF8CC057);
        px.r(x, y, 2, 2, col);
      }
    }
    return px.image();
  }

  static ui.Image _houseImage() {
    const wall = Color(0xFFF2E3C6), wallD = Color(0xFFD9C3A0);
    const trim = Color(0xFF7A4F33), trimD = Color(0xFF4E301F);
    final px = Px(stageW.toInt(), stageH.toInt())
      // The chimney.
      ..r(300, 40, 16, 36, trimD)
      ..r(302, 42, 12, 34, const Color(0xFFB55D45));
    for (var y = 46; y < 76; y += 6) {
      px.r(302, y, 12, 1, const Color(0xFF8E4434));
    }
    px
      ..r(298, 38, 20, 4, trimD)
      // The walls.
      ..r(150, 96, 180, 102, trimD)
      ..r(152, 98, 176, 98, wall)
      ..r(152, 186, 176, 10, wallD);
    for (final x in [152, 238, 326]) {
      px.r(x, 98, 2, 98, trim);
    }
    // The roof: rows of tiles narrowing upward.
    for (var row = 0; row < 6; row++) {
      final y = 96 - (row + 1) * 9, inset = row * 14;
      final x0 = 132 + inset, x1 = 348 - inset;
      px.r(x0, y, x1 - x0, 10, const Color(0xFF2C3552));
      for (var x = x0 + 2; x < x1 - 2; x += 12) {
        px
          ..r(x, y + 2, 10, 7, const Color(0xFF5D6F94))
          ..r(x, y + 2, 10, 2, const Color(0xFF8EA3C4));
      }
    }
    px
      ..r(204, 36, 72, 6, const Color(0xFF2C3552))
      ..r(206, 38, 68, 2, const Color(0xFF8EA3C4));
    // The big arched window, warm inside, the planter showing.
    const wx = 240, wy = 150;
    px
      ..e(wx, wy - 14, 34, 30, trimD)
      ..r(wx - 35, wy - 14, 70, 44, trimD)
      ..e(wx, wy - 14, 30, 26, const Color(0xFFFFE4A6))
      ..r(wx - 30, wy - 14, 60, 40, const Color(0xFFFFE4A6))
      ..e(wx, wy - 14, 22, 18, const Color(0xFFFFF3CF))
      ..r(wx - 28, wy + 12, 56, 8, const Color(0xFF8FBF4A))
      ..r(wx - 28, wy + 12, 56, 2, const Color(0xFFB7DA72))
      ..r(wx - 30, wy + 20, 60, 6, const Color(0xFF8FD0C4))
      ..r(wx - 30, wy + 20, 60, 1, const Color(0xFFF8EAD0));
    for (final x in [wx - 15, wx, wx + 15]) {
      px.r(x, wy - 40, 2, 60, trim);
    }
    px
      ..r(wx - 30, wy - 8, 60, 2, trim)
      // The flower box.
      ..r(wx - 38, wy + 30, 76, 8, trim)
      ..r(wx - 38, wy + 30, 76, 2, const Color(0xFFA3704A));
    for (var i = 0; i < 12; i++) {
      final x = wx - 34 + i * 6;
      final bloom = i % 3 != 0
          ? const Color(0xFFE8637A)
          : const Color(0xFFF3C64A);
      px
        ..r(x, wy + 25, 4, 5, const Color(0xFF4F8A3C))
        ..p(x + 1, wy + 24, bloom)
        ..p(x + 2, wy + 24, bloom);
    }
    px
      // The little round window.
      ..e(186, 130, 11, 11, trimD)
      ..e(186, 130, 9, 9, const Color(0xFFFFE4A6))
      ..r(185, 121, 2, 18, trim)
      ..r(177, 129, 18, 2, trim)
      // The door.
      ..r(286, 140, 30, 58, trimD)
      ..r(288, 142, 26, 56, const Color(0xFFB5523F))
      ..r(288, 142, 26, 3, const Color(0xFFCF6B55))
      ..e(301, 154, 5, 5, const Color(0xFFF3C64A))
      ..r(308, 170, 3, 3, const Color(0xFFF3C64A))
      ..r(290, 168, 22, 1, const Color(0xFF8E3D2F))
      ..r(290, 184, 22, 1, const Color(0xFF8E3D2F))
      // The lamp by the door.
      ..r(322, 140, 6, 8, trimD)
      ..r(323, 141, 4, 6, const Color(0xFFFFE9A8))
      // The sign on two posts, a ladybug on its top edge.
      ..r(358, 176, 4, 34, trimD)
      ..r(438, 176, 4, 34, trimD)
      ..r(346, 148, 108, 40, trimD)
      ..r(348, 150, 104, 36, const Color(0xFFF8EAD0))
      ..r(348, 182, 104, 4, const Color(0xFFE2CDA4))
      ..e(360, 146, 6, 5, IntroColors.ink)
      ..e(360, 147, 5, 4, const Color(0xFFD9453A))
      ..r(360, 143, 1, 8, IntroColors.ink)
      ..p(357, 146, IntroColors.ink)
      ..p(363, 148, IntroColors.ink)
      ..p(358, 145, const Color(0xFFFFB0A0))
      ..r(366, 145, 3, 3, IntroColors.ink);
    return px.image();
  }

  @override
  void paint(Canvas c, double dt) {
    final clock = stage.clock, rm = stage.reduceMotion;
    c.drawImage(stage.art.dawnSky, Offset.zero, crisp);
    stage.sun(c, 420, 60, 260, .4);
    fill(c, 0, 178, stageW, 50, const Color(0xFF5BA7D9));
    final lap = rm ? 0 : ((clock * 6).floor() * 2) % 24;
    for (var x = lap.toDouble(); x < stageW; x += 24) {
      fill(c, x, 182, 8, 2, const Color(0xFF8FC8EA));
    }
    c.drawImage(_ground, Offset.zero, crisp);
    const path = [
      (300.0, 198.0),
      (306.0, 230.0),
      (318.0, 270.0),
      (334.0, 320.0),
    ];
    for (var i = 0; i < path.length - 1; i++) {
      for (var k = 0; k <= 20; k++) {
        final t = k / 20;
        final x = path[i].$1 + (path[i + 1].$1 - path[i].$1) * t;
        final y = path[i].$2 + (path[i + 1].$2 - path[i].$2) * t;
        final w = 18.0 + i * 10;
        fill(c, coarse(x - w / 2), coarse(y), w, 4, const Color(0xFFD8B98A));
      }
    }
    c
      ..drawImage(_house, Offset.zero, crisp)
      ..drawRect(
        const Rect.fromLTWH(160, 70, 160, 140),
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = ui.Gradient.radial(const Offset(240, 140), 70, const [
            Color.fromRGBO(255, 214, 140, .5),
            Color.fromRGBO(255, 214, 140, 0),
          ]),
      );
    final [name, what] = _sign;
    name.paint(c, Offset(400 - name.width / 2, 166 - name.height + 3));
    what.paint(c, Offset(400 - what.width / 2, 179 - what.height + 2));
    if (!rm) {
      if (_r.nextDouble() < dt * 2.2) {
        _smoke.add([308, 36, 0, 4 + _r.nextInt(3) * 2.0]);
      }
      for (var i = _smoke.length - 1; i >= 0; i--) {
        final p = _smoke[i];
        p[2] += dt;
        p[1] -= dt * 14;
        p[0] += dt * 8;
        final s = p[3] + (p[2] * 2).roundToDouble() * 2;
        fill(
          c,
          coarse(p[0]),
          coarse(p[1]),
          s,
          s,
          Color.fromRGBO(240, 232, 230, (.7 * (1 - p[2] / 3.5)).clamp(0, 1)),
        );
        if (p[2] > 3.5) _smoke.removeAt(i);
      }
    }
    if (courier case final k?) stage.courier(c, k);
  }
}

/// The title card: the egg on a dark wooden ground.
class TitleScene extends IntroScene {
  TitleScene(super.stage);

  @override
  void paint(Canvas c, double dt) {
    final clock = stage.clock;
    fill(c, 0, 0, stageW, stageH, const Color(0xFF24170F));
    for (var y = 0.0; y < stageH; y += 16) {
      fill(c, 0, y, stageW, 2, const Color(0xFF2E1E14));
    }
    final f = !stage.reduceMotion && clock % 2.4 < .5
        ? 1 + (clock * 8).floor() % 2
        : 0;
    stage.egg(c, f, 240, 256, s: 2);
  }
}
