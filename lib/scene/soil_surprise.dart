import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/palette.dart';
import '../art/terrarium_art.dart';

/// What a scoop of soil now and then turns up ([SoilSurprise]).
enum SoilSurpriseKind {
  /// A little worm pokes its head out of the hole, looks about, blinks,
  /// and ducks back down.
  worm,

  /// A shiny pebble pops out with the soil, lands by the mound with a
  /// bounce, and glints.
  pebble,
}

/// A rare little surprise in the soil while a seed's hole is dug
/// (`SowingEffects`): about [chance] of digs turn one up, at most one a
/// sowing. Just for fun: it changes nothing. On whole coarse pixels, from
/// the hole's middle. Not with Reduce Motion.
class SoilSurprise {
  SoilSurprise(this.kind);

  final SoilSurpriseKind kind;

  /// The share of digs that turn one up.
  static const chance = 0.08;

  /// Seconds since it turned up.
  double t = 0;

  /// Seconds it lasts.
  double get life => switch (kind) {
    SoilSurpriseKind.worm => worm.out + worm.look + worm.duck,
    SoilSurpriseKind.pebble => pebble.fly + pebble.lie,
  };

  bool get done => t >= life;

  /// The worm's timing: up out of the hole, looking about, back down.
  static const worm = (out: 0.25, look: 1.1, duck: 0.2);

  /// How many rows of the worm show above the hole at most.
  static const wormRows = 4;

  /// Where the worm comes up, in coarse pixels from the hole's middle.
  static const wormFrom = ui.Offset(-3, 0);

  /// The pebble's timing: its flight out onto the soil, then lying there
  /// glinting before it fades.
  static const pebble = (fly: 0.4, lie: 1.6);

  /// Where the pebble lands, in coarse pixels from the hole's middle:
  /// left of the hole, a little in front (the mound's on the right).
  static const pebbleTo = ui.Offset(-9, 2);

  /// It's ducking back down early: the trowel's coming.
  void duck() {
    if (kind != SoilSurpriseKind.worm) return;
    final down = worm.out + worm.look;
    if (t >= down) return;
    // From as far out as it's got, so it never pops up further first.
    final out = t < worm.out ? t / worm.out : 1.0;
    t = down + (1 - out) * worm.duck;
  }

  /// How many of the worm's rows show now.
  int get rowsShown {
    if (kind != SoilSurpriseKind.worm) return 0;
    if (t < worm.out) return (wormRows * t / worm.out).ceil();
    if (t < worm.out + worm.look) return wormRows;
    final k = (t - worm.out - worm.look) / worm.duck;
    return (wormRows * (1 - k)).ceil().clamp(0, wormRows);
  }

  /// Which way the worm's head leans now, -1, 0 or 1: it looks one way,
  /// then the other.
  int get lean {
    if (kind != SoilSurpriseKind.worm || t < worm.out) return 0;
    final k = (t - worm.out) / worm.look;
    if (k >= 1) return 0;
    return k < 0.3 ? -1 : (k < 0.45 ? 0 : (k < 0.8 ? 1 : 0));
  }

  /// Whether the worm's blinking now.
  bool get blinking {
    final k = (t - worm.out) / worm.look;
    return (k > 0.38 && k < 0.45) || (k > 0.85 && k < 0.9);
  }

  /// Where the pebble is now, in coarse pixels from the hole's middle:
  /// an arc out, then a little bounce where it lands.
  ui.Offset get pebbleAt {
    if (t >= pebble.fly) {
      final b = (t - pebble.fly) / 0.18;
      final hop = b < 1 ? -1.2 * math.sin(math.pi * b) : 0.0;
      return pebbleTo + ui.Offset(0, hop.roundToDouble());
    }
    final k = t / pebble.fly;
    final p = ui.Offset.lerp(ui.Offset.zero, pebbleTo, k)!;
    return p - ui.Offset(0, 10 * 4 * k * (1 - k));
  }

  /// How opaque the pebble is now: it fades at the end of its stay.
  double get pebbleAlpha {
    final left = life - t;
    return left > 0.3 ? 1 : (left / 0.3).clamp(0.0, 1.0);
  }

  /// Whether the pebble's glint is a cross now (it twinkles while lying).
  bool get glinting {
    if (t < pebble.fly) return false;
    final k = (t - pebble.fly) * 3;
    return k - k.floorToDouble() < 0.4;
  }

  void render(ui.Canvas canvas, ui.Offset hole) {
    switch (kind) {
      case SoilSurpriseKind.worm:
        _worm(canvas, hole);
      case SoilSurpriseKind.pebble:
        _pebble(canvas, hole);
    }
  }

  void _worm(ui.Canvas canvas, ui.Offset hole) {
    final rows = rowsShown;
    if (rows <= 0) return;
    final base = wormFrom;
    for (var r = 0; r < rows; r++) {
      // The top two rows lean with its head.
      final x = base.dx + (r >= rows - 2 ? lean : 0);
      final y = base.dy - 1 - r;
      final top = r == rows - 1;
      final band = r == 1;
      _pixel(
        canvas,
        hole,
        x,
        y,
        top ? Palette.rose8 : (band ? Palette.rose4 : Palette.rose6),
      );
      _pixel(canvas, hole, x + 1, y, top ? Palette.rose6 : Palette.rose2);
      if (top && rows == wormRows) {
        // Its eye, toward the way it leans; shut in a blink.
        final eye = lean > 0 ? x + 1 : x;
        _pixel(canvas, hole, eye, y, blinking ? Palette.rose2 : Palette.ink0);
      }
    }
  }

  void _pebble(ui.Canvas canvas, ui.Offset hole) {
    final at = pebbleAt;
    final x = at.dx.roundToDouble(), y = at.dy.roundToDouble();
    final alpha = pebbleAlpha;
    final layered = alpha < 1;
    if (layered) {
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, alpha),
      );
    }
    // A smooth gray pebble, two by two, lit on its top left, with a
    // shadow under it once it's down.
    if (t >= pebble.fly) _pixel(canvas, hole, x + 1, y + 1, Palette.wood1);
    _pixel(canvas, hole, x, y, Palette.pebble2);
    _pixel(canvas, hole, x + 1, y, Palette.pebble1);
    _pixel(canvas, hole, x, y + 1, Palette.pebble1);
    _pixel(canvas, hole, x + 1, y + 1, Palette.pebble0);
    if (glinting) {
      for (final (dx, dy) in const [(0, -1), (-1, 0), (1, 0), (0, 1)]) {
        _pixel(canvas, hole, x - 1 + dx, y - 1 + dy, Palette.cream3);
      }
      _pixel(canvas, hole, x - 1, y - 1, Palette.cream3);
    }
    if (layered) canvas.restore();
  }

  /// Draws one coarse pixel at ([x], [y]) coarse pixels from [origin] (art
  /// pixels).
  static void _pixel(
    ui.Canvas canvas,
    ui.Offset origin,
    num x,
    num y,
    ui.Color color,
  ) {
    const c = TerrariumArt.coarse * 1.0;
    canvas.drawRect(
      ui.Rect.fromLTWH(origin.dx + x * c, origin.dy + y * c, c, c),
      ui.Paint()
        ..isAntiAlias = false
        ..color = color,
    );
  }
}
