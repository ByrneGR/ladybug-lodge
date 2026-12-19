import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'critter_sprite.dart';
import 'depth.dart';

/// What you see round a bug taking its first flight
/// ([Wander.firstFlight]), after v1's: while it gathers itself a warm pool
/// of light grows under it and gold sparks swirl in to it; as it takes off
/// a ring of light bursts out from it; and all the way round its flight it
/// trails twinkling gold and cream sparkles. Pixel crosses on whole coarse
/// pixels in palette colors, over everything on the ground
/// ([Depth.guide]); the pool is soft light. It goes once the flight's over
/// and its last sparkle has faded. A first flight never starts with Reduce
/// Motion, so neither does this.
class FirstFlightSparks extends Component {
  FirstFlightSparks({required this.critter}) : super(priority: Depth.guide);

  final CritterSprite critter;

  static const double px = TerrariumArt.coarse * 1.0;

  /// The sparks swirling in as it gathers itself: how many, how far out
  /// they start (art pixels) and how fast they turn (radians a second).
  static const swirlSparks = 12, swirlFrom = 56.0, swirlSpin = 2.0;

  /// The ring bursting out as it takes off: how long, and how far.
  static const ringFor = 0.6, ringReach = 64.0;

  /// The trail: a sparkle dropped every [trailEvery] seconds in the air,
  /// each lasting [trailLife], sinking [trailSink] art pixels as it fades.
  static const trailEvery = 0.07, trailLife = 0.9, trailSink = 10.0;

  static const gold = Palette.glow3, deep = Palette.glow1;
  static const white = Palette.cream3;

  double _t = 0;

  /// Seconds since it took off (null till it has).
  double? _air;

  double _untilDrop = 0;
  int _dropped = 0;

  /// The trail's sparkles: where (art pixels) and how old.
  final _trail = <({ui.Offset at, double age, int n})>[];

  /// Where its heart is drawn: the middle of its body, in art pixels.
  ui.Offset get heart =>
      critter.topLeft +
      ui.Offset(critter.stage.size.width / 2, critter.stage.size.height * 0.55);

  @override
  void update(double dt) {
    _t += dt;
    final w = critter.wander;
    if (w.onFirstFlight) _air = (_air ?? 0) + dt;
    for (var i = 0; i < _trail.length; i++) {
      final s = _trail[i];
      _trail[i] = (at: s.at, age: s.age + dt, n: s.n);
    }
    _trail.removeWhere((s) => s.age >= trailLife);
    if (w.onFirstFlight && (w.flight?.airborne ?? false)) {
      _untilDrop -= dt;
      if (_untilDrop <= 0) {
        _untilDrop += trailEvery;
        final side = _dropped.isEven ? 1.0 : -1.0;
        _trail.add((at: heart + ui.Offset(side * 4, 6), age: 0, n: _dropped++));
      }
    }
    final ringDone = _air == null || _air! >= ringFor;
    if (w.gathering == null && !w.onFirstFlight && _trail.isEmpty && ringDone) {
      removeFromParent();
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final points = <ui.Color, List<ui.Offset>>{};
    void spark(ui.Offset at, ui.Color color, {bool cross = true}) {
      final c = ui.Offset(
        TerrariumArt.snapCoarse(at.dx),
        TerrariumArt.snapCoarse(at.dy),
      );
      final list = points[color] ??= [];
      list.add(c);
      if (cross) {
        list.addAll([
          c.translate(px, 0),
          c.translate(-px, 0),
          c.translate(0, px),
          c.translate(0, -px),
        ]);
      }
    }

    final w = critter.wander;
    final h = heart;
    if (w.gathering case final g?) {
      // The pool, soft light under its feet, growing as it gathers.
      final feet = critter.topLeft + critter.stage.footFacing(critter.facing);
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: feet,
          width: 40 + 36 * g,
          height: 10 + 6 * g,
        ),
        ui.Paint()
          ..color = gold.withValues(alpha: 0.45 * g)
          ..blendMode = ui.BlendMode.screen,
      );
      // Sparks swirling in to its heart.
      final r = swirlFrom * (1 - math.pow(g, 1.5)) + 4;
      for (var i = 0; i < swirlSparks; i++) {
        final a = i / swirlSparks * 2 * math.pi + _t * swirlSpin;
        spark(
          h + ui.Offset(math.cos(a) * r, math.sin(a) * r * 0.7),
          i % 3 == 0 ? white : gold,
          cross: i.isEven,
        );
      }
    }
    // The ring bursting out from where it took off.
    if (_air case final air? when air < ringFor) {
      final u = air / ringFor;
      final e = u * u * (3 - 2 * u);
      final radius = 8 + ringReach * e;
      final steps = (radius / px * 1.2).round();
      final color = (u < 0.5 ? white : gold).withValues(alpha: 1 - u);
      for (var i = 0; i < steps; i++) {
        if (i % 4 == 3) continue;
        final a = i / steps * 2 * math.pi;
        spark(
          h + ui.Offset(math.cos(a) * radius, math.sin(a) * radius * 0.7),
          color,
          cross: false,
        );
      }
    }
    // The trail, twinkling (every other one a cross, swapping) as it fades.
    final twinkle = (_t / 0.12).floor();
    for (final s in _trail) {
      final k = s.age / trailLife;
      final base = s.n % 3 == 0 ? white : (s.n.isEven ? gold : deep);
      spark(
        s.at + ui.Offset(0, trailSink * k),
        base.withValues(alpha: 1 - k * k),
        cross: (s.n + twinkle).isEven,
      );
    }

    final paint = ui.Paint()
      ..strokeWidth = px
      ..strokeCap = ui.StrokeCap.square
      ..isAntiAlias = false;
    for (final MapEntry(key: color, value: dots) in points.entries) {
      canvas.drawPoints(ui.PointMode.points, [
        for (final d in dots) d + const ui.Offset(px / 2, px / 2),
      ], paint..color = color);
    }
  }
}
