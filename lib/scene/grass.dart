import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// A blade of a [GrassTuft]: where it rises from (its [dx] from the tuft's
/// foot), how tall it is, how far it splays out at its tip by itself, how
/// much it gives to the wind ([flex]) and its own flutter's [phase].
class GrassBlade {
  const GrassBlade({
    required this.dx,
    required this.height,
    required this.splay,
    required this.flex,
    required this.phase,
    required this.tipStep,
  });

  final int dx;
  final int height;
  final double splay;
  final double flex;
  final double phase;

  /// How many steps up the moss's ramp its tip is from its base's.
  final int tipStep;
}

/// Where a tuft grows: at the foot of a pebble wall, peeking up from behind
/// one, or along the planter's rim.
enum TuftSpot { wallFoot, wallTop, rim }

/// A tuft of grass blades the moss's own greens, growing where a gardener
/// leaves it: along the pebble walls and the planter's rim, never on a plot.
class Tuft {
  const Tuft(this.foot, this.blades, this.spot, {this.base = 3});

  /// Where it rises from, on whole art pixels.
  final ui.Offset foot;
  final List<GrassBlade> blades;
  final TuftSpot spot;

  /// Its blades' base color, an index into the moss's ramp (`turf`).
  final int base;

  /// Where tufts grow on [map]'s planter, seeded by [seed]: in runs along
  /// each wall's foot and top and the moss's edges (back, sides and front
  /// rim), a few pixels apart, skipping every plot's soil patch (its
  /// [patchReach] round its foot) so no plant ever stands in one.
  static List<Tuft> place(TerrariumMap map, {int seed = 7}) {
    final random = math.Random(seed);
    double between(double a, double b) => a + random.nextDouble() * (b - a);
    final out = <Tuft>[];

    bool onAPlot(ui.Offset p) => map.plots.any(
      (plot) =>
          (p.dx - plot.foot.dx).abs() < patchReach.width &&
          p.dy > plot.foot.dy - patchReach.height &&
          p.dy < plot.foot.dy + patchReach.height,
    );

    void add(ui.Offset at, TuftSpot spot, (int, int) heights, int count) {
      final foot = ui.Offset(at.dx.roundToDouble(), at.dy.roundToDouble());
      if (onAPlot(foot)) return;
      final blades = <GrassBlade>[];
      for (var i = 0; i < count; i++) {
        final dx = (between(-1, 1) * (count + 1) / 2).round();
        final h = heights.$1 + random.nextInt(heights.$2 - heights.$1 + 1);
        blades.add(
          GrassBlade(
            dx: dx,
            height: h,
            splay: dx * 0.6 + between(-0.8, 0.8),
            flex: between(0.75, 1.25),
            phase: between(0, math.pi * 2),
            tipStep: 3 + random.nextInt(2),
          ),
        );
      }
      // Shortest last, so they're drawn over the tall ones behind them.
      blades.sort((a, b) => b.height.compareTo(a.height));
      out.add(Tuft(foot, blades, spot, base: 2 + random.nextInt(2)));
    }

    // The walls: tufts at their feet, and peeking up from behind their
    // stones.
    for (final wall in map.occluders) {
      final b = wall.bounds;
      var x = b.left + between(3, 12);
      while (x < b.right - 2) {
        final top = wall.topAt(x);
        final bottom = _bottomAt(wall, x);
        if (top != null && bottom != null) {
          if (random.nextDouble() < 0.8) {
            final row = math.max(bottom + 2, wall.baseY + 1);
            add(ui.Offset(x, row), TuftSpot.wallFoot, (
              4,
              8,
            ), 3 + random.nextInt(2));
          }
          if (random.nextDouble() < 0.5) {
            add(ui.Offset(x + between(-3, 3), top + 1), TuftSpot.wallTop, (
              4,
              7,
            ), 2 + random.nextInt(2));
          }
        }
        x += between(11, 22);
      }
    }

    // The moss's edges: along its back, down its sides and over the front
    // rim, where it's nearest and tallest.
    final inside = TerrariumArt.mossInside;
    final backY = inside[0].dy + 4, frontY = inside[2].dy - 4;
    for (var x = inside[0].dx + between(4, 14); x < inside[1].dx - 4;) {
      add(ui.Offset(x, backY), TuftSpot.rim, (3, 6), 3);
      x += between(14, 28);
    }
    for (var x = inside[3].dx + between(6, 14); x < inside[2].dx - 6;) {
      add(ui.Offset(x, frontY), TuftSpot.rim, (6, 10), 3 + random.nextInt(3));
      x += between(10, 20);
    }
    bool byAWall(double y) => map.occluders.any(
      (o) => y > o.bounds.top - 8 && y < o.bounds.bottom + 8,
    );
    for (final (top, bottom, inward) in [
      (inside[0], inside[3], 5.0),
      (inside[1], inside[2], -5.0),
    ]) {
      for (var y = top.dy + between(14, 24); y < bottom.dy - 8;) {
        if (!byAWall(y)) {
          final t = (y - top.dy) / (bottom.dy - top.dy);
          final x = top.dx + (bottom.dx - top.dx) * t + inward;
          add(ui.Offset(x, y), TuftSpot.rim, (4, 8), 2 + random.nextInt(3));
        }
        y += between(16, 30);
      }
    }
    return out;
  }

  /// How far round a plot's foot its soil patch reaches (`SoilPatch`: 52
  /// wide, the foot six rows down), with a pixel or two to spare.
  static const patchReach = ui.Size(28, 9);

  /// The bottom of [wall]'s outline in column [x], or null.
  static double? _bottomAt(Occluder wall, double x) {
    final b = wall.bounds;
    final col = x.floorToDouble() + 0.5;
    for (var y = b.bottom.floorToDouble(); y >= b.top; y--) {
      if (wall.contains(ui.Offset(col, y + 0.5))) return y;
    }
    return null;
  }
}

/// A [Tuft] in the jar, swaying in the breeze: it bends with the steady
/// breath (`Breeze.breathNow`) and harder in a gust, its blades fluttering
/// as one passes, and parts for a bug walking through it, springing back
/// with a wobble. Its blades are drawn on whole art pixels in the moss's
/// greens, stepped up or down its ramp and tinted as the light there steps
/// the moss ([SceneLight.rampShiftAt], [SceneLight.tintAt]: the pools of
/// sun from the window and the haze far off), so it stays on the palette.
/// With Reduce Motion it doesn't sway, only parts.
class GrassTuft extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  GrassTuft(this.tuft) {
    position = Vector2(tuft.foot.dx, tuft.foot.dy);
    updateDepth();
  }

  final Tuft tuft;

  @override
  double get footY => tuft.foot.dy;

  /// How far a full gust bends a blade's tip, art pixels.
  static const gustBend = 3.0;

  /// How far a bug walking through pushes its tips aside at most, art
  /// pixels, and how near it must come (sideways, and rows).
  static const partMost = 3.5;
  static const partReach = 12.0;
  static const partRows = 7.0;

  /// The bend's spring: how stiff, and how damped (so it wobbles back).
  static const stiffness = 70.0;
  static const damping = 6.0;

  /// How often its light is worked out again, seconds: the pools drift
  /// slowly.
  static const relightEvery = 0.5;

  /// How far its tips are bent now, art pixels (right is positive).
  double get bend => _bend;
  double _bend = 0;
  double _bendSpeed = 0;
  double _time = 0;
  double _gust = 0;
  double _sinceLit = double.infinity;
  List<ui.Paint> _paints = const [];

  /// Where the bugs push its tips now: away from any on the ground near it.
  double partingNow() {
    var push = 0.0;
    for (final c in game.critterSprites) {
      if (c.lift > 2) continue;
      final dx = tuft.foot.dx - c.at.dx, dy = tuft.foot.dy - c.at.dy;
      if (dx.abs() >= partReach || dy.abs() >= partRows) continue;
      final near = (1 - dx.abs() / partReach) * (1 - dy.abs() / partRows);
      push += (dx >= 0 ? 1 : -1) * partMost * near;
    }
    return push.clamp(-partMost, partMost);
  }

  @override
  void update(double dt) {
    _sinceLit += dt;
    if (_sinceLit >= relightEvery) _relight();
    final part = partingNow();
    if (game.reduceMotion) {
      _bend = part;
      _bendSpeed = _gust = 0;
      return;
    }
    _time += dt;
    final breeze = game.breeze;
    _gust = breeze.gustAt(tuft.foot);
    final target = gustBend * (_gust + breeze.breathNow(tuft.foot)) + part;
    final n = (dt / (1 / 120)).ceil().clamp(1, 8);
    final h = dt / n;
    for (var i = 0; i < n; i++) {
      final accel = stiffness * (target - _bend) - damping * _bendSpeed;
      _bendSpeed += accel * h;
      _bend += _bendSpeed * h;
    }
  }

  /// How far its blade [blade]'s pixel [k] rows up (0 at its foot) is
  /// drawn aside, whole art pixels.
  int offsetOf(GrassBlade blade, int k) {
    final s = (k + 1) / blade.height;
    final flutter = _gust * 0.9 * math.sin(_time * 13 + blade.phase);
    final tip = blade.splay + (_bend * blade.flex + flutter);
    return (tip * math.pow(s, 1.6)).round();
  }

  void _relight() {
    _sinceLit = 0;
    final light = SceneLight.day;
    final p = tuft.foot;
    final beam = game.isLoaded ? game.beams.intensityAt(p) : 0.0;
    final depth = SceneLight.depthOfRow(p.dy);
    final turf = Palette.ramps['turf']!;
    const up = (0.0, 0.0, 1.0);
    final tint = light.tintAt(p, up, beam: beam, depth: depth);
    ui.Paint paintOf(int step) {
      final painted = turf[step.clamp(0, turf.length - 1)];
      final lum = 0.2126 * painted.r + 0.7152 * painted.g + 0.0722 * painted.b;
      final shift = light.rampShiftAt(
        p,
        up,
        beam: beam,
        depth: depth,
        painted: lum,
      );
      final c = turf[(step + shift).clamp(0, turf.length - 1)];
      return ui.Paint()
        ..isAntiAlias = false
        ..color = ui.Color.from(
          alpha: 1,
          red: (c.r * tint.$1).clamp(0.0, 1.0),
          green: (c.g * tint.$2).clamp(0.0, 1.0),
          blue: (c.b * tint.$3).clamp(0.0, 1.0),
        );
    }

    _paints = [for (var s = 0; s <= 5; s++) paintOf(tuft.base + s)];
  }

  /// Which of its paints (steps up from its base) pixel [k] of [blade]
  /// takes: dark at its foot, lighter toward its tip.
  static int stepOf(GrassBlade blade, int k) {
    if (k == 0) return 0;
    final s = k / math.max(1, blade.height - 1);
    return (s * blade.tipStep).round().clamp(1, blade.tipStep);
  }

  @override
  void render(ui.Canvas canvas) {
    if (_paints.isEmpty) _relight();
    final paths = [for (final _ in _paints) ui.Path()];
    for (final blade in tuft.blades) {
      for (var k = 0; k < blade.height; k++) {
        final x = blade.dx + offsetOf(blade, k);
        paths[stepOf(blade, k)].addRect(
          ui.Rect.fromLTWH(x.toDouble(), -1.0 - k, 1, 1),
        );
      }
    }
    for (var i = 0; i < paths.length; i++) {
      canvas.drawPath(paths[i], _paints[i]);
    }
  }
}
