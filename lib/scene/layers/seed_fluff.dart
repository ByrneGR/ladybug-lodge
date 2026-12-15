import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// A seed's fluff drifting in through the window: a dandelion seed under
/// its little parachute, bobbing and swaying as it floats down across the
/// planter, carried along faster when a gust passes (`Breeze.push`).
class Fluff {
  Fluff(this.position, this.phase, this.fall);

  Offset position;
  final double phase;

  /// How fast it sinks, art pixels a second.
  final double fall;
  double age = 0;
}

/// Now and then ([every]) a seed's fluff ([Fluff]) floats in at the window
/// and drifts down over the planter, swaying, until it's past the planter's
/// front or sides, fading in and out at either end. At most [most] at once.
/// Drawn on whole art pixels in the creams (its seed `bark3`), over the
/// ground band and under the light. With Reduce Motion none drift.
class SeedFluff extends Component with HasGameReference<TerrariumGame> {
  SeedFluff({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.sunGlow - 10) {
    _wait = _between(first);
  }

  final math.Random _random;

  /// Seconds between one fluff setting off and the next.
  static const every = (9.0, 22.0);

  /// Seconds before the first, so the jar opens still.
  static const first = (3.0, 8.0);

  static const most = 2;

  /// Where they come in: along the window's sill.
  static const enter = Rect.fromLTRB(60, 150, 300, 165);

  /// Where they're gone: past these.
  static const area = Rect.fromLTRB(-8, 120, 360, 640);

  /// Seconds to fade in, and art pixels before [area]'s edge to fade out.
  static const fadeIn = 1.5;
  static const fadeOut = 40.0;

  /// The drift: a few pixels a second, sideways and down, and how far it
  /// sways either side, art pixels.
  static const drift = Offset(4, 0);
  static const swayWide = 7.0;

  final fluffs = <Fluff>[];
  late double _wait;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  /// Sends one off now (for tests).
  void send() => fluffs.add(
    Fluff(
      Offset(
        enter.left + _random.nextDouble() * enter.width,
        enter.top + _random.nextDouble() * enter.height,
      ),
      _random.nextDouble() * math.pi * 2,
      6 + _random.nextDouble() * 5,
    ),
  );

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      fluffs.clear();
      return;
    }
    _wait -= dt;
    if (_wait <= 0) {
      _wait = _between(every);
      if (fluffs.length < most) send();
    }
    for (final f in fluffs) {
      f.age += dt;
      // It sways like a pendulum under its parachute, and bobs as it does.
      final sway = math.cos(f.age * 0.9 + f.phase) * swayWide * 0.9;
      final bob = math.sin(f.age * 1.8 + f.phase) * 2.5;
      final gust = game.isLoaded
          ? game.breeze.push(f.position) * 2.2
          : Offset.zero;
      f.position += (drift + Offset(sway, f.fall + bob) + gust) * dt;
    }
    fluffs.removeWhere((f) => !area.contains(f.position));
  }

  /// How much of [f] shows, 0 to 1: fading in, and out near the edge.
  double opacityOf(Fluff f) {
    final p = f.position;
    final edge = [
      p.dx - area.left,
      area.right - p.dx,
      area.bottom - p.dy,
    ].reduce(math.min);
    return math.min(f.age / fadeIn, edge / fadeOut).clamp(0.0, 1.0);
  }

  /// Its pixels, from its seed up: the parachute's spokes (`cream3`) on a
  /// stalk (`cream1`), the seed (`bark3`) at the bottom.
  static const pixels = [
    (0, 0, Palette.bark3),
    (0, -1, Palette.cream1),
    (0, -2, Palette.cream1),
    (-1, -3, Palette.cream3),
    (0, -3, Palette.cream2),
    (1, -3, Palette.cream3),
    (-2, -4, Palette.cream3),
    (0, -4, Palette.cream3),
    (2, -4, Palette.cream3),
  ];

  @override
  void render(Canvas canvas) {
    final paint = Paint()..isAntiAlias = false;
    for (final f in fluffs) {
      final a = opacityOf(f);
      if (a <= 0) continue;
      final x = f.position.dx.floorToDouble(),
          y = f.position.dy.floorToDouble();
      for (final (dx, dy, c) in pixels) {
        paint.color = c.withValues(alpha: a);
        canvas.drawRect(Rect.fromLTWH(x + dx, y + dy, 1, 1), paint);
      }
    }
  }
}
