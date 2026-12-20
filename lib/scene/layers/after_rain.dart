import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/day_palettes.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// A raindrop gathering on an eave and letting go ([RainbowPalette.eaves]).
class EaveDrip {
  EaveDrip(this.x, this.row);

  final double x;
  final double row;
  double age = 0;

  /// Seconds it swells on the eave before it lets go.
  static const swell = 0.9;

  /// How fast it falls once it does (art pixels a second squared), and how
  /// far before it's gone into the trees and gardens below.
  static const gravity = 160.0;
  static const fall = 14.0;

  double get dropped {
    final t = age - swell;
    return t <= 0 ? 0 : 0.5 * gravity * t * t;
  }

  bool get done => dropped >= fall;
}

/// A raindrop glinting in a tree's sunlit leaves ([RainbowPalette.glints]).
class LeafGlint {
  LeafGlint(this.at);

  final ui.Offset at;
  double age = 0;

  static const life = 0.6;

  bool get done => age >= life;

  double get brightness => math.sin(math.pi * (age / life).clamp(0, 1));
}

/// The town just after a shower, on the rainbow day (`WindowDay.afterRain`):
/// drips gathering on the eaves and letting go ([EaveDrip], one every
/// [dripEvery]), raindrops glinting in the trees' sunlit leaves
/// ([LeafGlint]), and someone's kite riding the breeze over the beach, its
/// string running down to the sand and its tail of bows waving
/// ([kiteAt]).
///
/// Drawn only in the window's opening ([TerrariumArt.view]), in the day's
/// own colors ([RainbowPalette]), on whole pixels. It fades in and out with
/// the day as the view dissolves. With Reduce Motion none of it shows.
class AfterRain extends Component with HasGameReference<TerrariumGame> {
  AfterRain({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.afterRain) {
    _dripWait = _between(dripEvery);
  }

  final math.Random _random;

  final drips = <EaveDrip>[];
  final glints = <LeafGlint>[];

  /// Seconds between one drip and the next, and how many at once.
  static const dripEvery = (0.3, 1.1);
  static const dripsMost = 5;

  /// Seconds between one glint and the next, and how many at once.
  static const glintEvery = (0.08, 0.3);
  static const glintsMost = 5;

  /// Where the kite flies over the beach, and where its string comes down
  /// to the sand (art pixels).
  static const kiteHome = ui.Offset(104, 14);
  static const kiteHand = ui.Offset(92, 88);

  double _time = 0;
  late double _dripWait;
  double _glintWait = 0;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  /// How much of the view is the rainbow day's now, 0 to 1.
  double get amount {
    final shown = game.windowDay;
    var sum = 0.0;
    for (final (i, day) in WindowDays.all.indexed) {
      if (day.afterRain) sum += shown.showing(i);
    }
    return sum;
  }

  /// Whether it's showing at all.
  bool get showing => !game.reduceMotion && amount > 0;

  /// Where the kite is at [time]: bobbing and swaying on the breeze.
  static ui.Offset kiteAt(double time) => kiteHome.translate(
    5 * math.sin(time * 0.5) + 2 * math.sin(time * 1.3),
    3 * math.sin(time * 0.8 + 1),
  );

  @override
  void update(double dt) {
    if (!showing) {
      drips.clear();
      glints.clear();
      return;
    }
    _time += dt;
    for (final d in drips) {
      d.age += dt;
    }
    drips.removeWhere((d) => d.done);
    _dripWait -= dt;
    if (_dripWait <= 0) {
      _dripWait = _between(dripEvery);
      if (drips.length < dripsMost) drip();
    }
    for (final g in glints) {
      g.age += dt;
    }
    glints.removeWhere((g) => g.done);
    _glintWait -= dt;
    if (_glintWait <= 0 && glints.length < glintsMost) {
      _glintWait = _between(glintEvery);
      final spots = RainbowPalette.glints;
      if (spots.isNotEmpty) {
        glints.add(LeafGlint(spots[_random.nextInt(spots.length)]));
      }
    }
  }

  /// A drip gathers on an eave now.
  void drip() {
    final eaves = RainbowPalette.eaves;
    if (eaves.isEmpty) return;
    final eave = eaves[_random.nextInt(eaves.length)];
    final x = eave.left + _random.nextDouble() * (eave.right - eave.left - 1);
    drips.add(EaveDrip(TerrariumArt.snapCoarse(x), eave.row + 1.0));
  }

  static const double _c = TerrariumArt.coarse * 1.0;

  ui.Paint _paint(ui.Color color, double alpha) => ui.Paint()
    ..color = color.withValues(alpha: color.a * alpha)
    ..isAntiAlias = false;

  void _pixel(ui.Canvas canvas, double x, double y, double size, ui.Paint p) =>
      canvas.drawRect(ui.Rect.fromLTWH(x, y, size, size), p);

  /// The kite: a diamond of coarse pixels, a light cross on its face, its
  /// lower side shaded.
  static const _kite = ['..K..', '.KLK.', 'KLLLK', '.SLS.', '..S..'];

  @override
  void render(ui.Canvas canvas) {
    if (!showing) return;
    final a = amount;
    canvas
      ..save()
      ..clipRect(TerrariumArt.view);

    // The kite's string, sagging toward the sand, a fine pixel a row.
    final kite = kiteAt(_time);
    final tow = kite.translate(2 * _c + 1, 5 * _c);
    final string = _paint(RainbowPalette.kiteString, 0.7 * a);
    final rows = (kiteHand.dy - tow.dy).round();
    for (var k = 0; k < rows; k++) {
      final f = k / rows;
      final x = tow.dx + (kiteHand.dx - tow.dx) * f + 6 * math.sin(math.pi * f);
      _pixel(
        canvas,
        x.floorToDouble(),
        (tow.dy + k).floorToDouble(),
        1,
        string,
      );
    }
    // Its tail, waving, a bow every few coarse pixels.
    final tail = _paint(RainbowPalette.kiteTail, a);
    final cord = _paint(RainbowPalette.kiteString, 0.85 * a);
    for (var k = 0; k < 10; k++) {
      final x = tow.dx - 1 - k * 0.8 + 2.5 * math.sin(k * 0.7 - _time * 3);
      final y = tow.dy + k * 1.6;
      final bow = k % 4 == 2;
      _pixel(
        canvas,
        TerrariumArt.snapCoarse(x),
        TerrariumArt.snapCoarse(y),
        bow ? _c : 1,
        bow ? tail : cord,
      );
    }
    final colors = {
      'K': _paint(RainbowPalette.kite, a),
      'L': _paint(RainbowPalette.kiteLight, a),
      'S': _paint(RainbowPalette.kiteShade, a),
    };
    final kx = TerrariumArt.snapCoarse(kite.dx);
    final ky = TerrariumArt.snapCoarse(kite.dy);
    for (final (row, line) in _kite.indexed) {
      for (var col = 0; col < line.length; col++) {
        final p = colors[line[col]];
        if (p != null) _pixel(canvas, kx + col * _c, ky + row * _c, _c, p);
      }
    }

    for (final g in glints) {
      final b = g.brightness;
      if (b < 0.2) continue;
      _pixel(
        canvas,
        g.at.dx,
        g.at.dy,
        _c,
        _paint(b > 0.6 ? RainbowPalette.dropGlint : RainbowPalette.drop, a),
      );
      if (b > 0.85) {
        final arm = _paint(RainbowPalette.drop, a);
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          _pixel(canvas, g.at.dx + dx * _c, g.at.dy + dy * _c, _c, arm);
        }
      }
    }

    for (final d in drips) {
      final swell = (d.age / EaveDrip.swell).clamp(0.0, 1.0);
      final y = TerrariumArt.snapCoarse(d.row + d.dropped);
      if (swell < 1) {
        // Gathering: a fine bead, then a coarse drop with a glint.
        _pixel(
          canvas,
          d.x,
          d.row,
          swell < 0.5 ? 1 : _c,
          _paint(RainbowPalette.dropShade, a),
        );
        if (swell >= 0.5) {
          _pixel(canvas, d.x, d.row, 1, _paint(RainbowPalette.dropGlint, a));
        }
        continue;
      }
      _pixel(canvas, d.x, y, _c, _paint(RainbowPalette.drop, a));
      _pixel(
        canvas,
        d.x,
        y - _c,
        _c,
        _paint(RainbowPalette.dropShade, a * 0.5),
      );
    }
    canvas.restore();
  }
}
