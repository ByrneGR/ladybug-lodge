import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'seed_glow.dart';
import 'terrarium_game.dart';

/// The timing of a plant growing all the way up, in seconds from when it's
/// drawn reaching the end of its last-but-one stage: it gathers itself
/// ([gather]: it trembles, quicker and quicker, light pooling under it and
/// motes drawn in to its top), then at [burstAt] bursts into its grown look
/// with a big pop ([pop]), a pillar of light, rings rushing out over the
/// ground, confetti flung up and fluttering down and stars twinkling round
/// its crown, and the view thumps; it's over at [end], when its kind is
/// crossed off the field book (the book's moment follows). Played by
/// [PlantSprite] (`finaleTime`) and drawn by [GrownFinale].
abstract final class Finale {
  /// Seconds it gathers itself before it bursts.
  static const gather = 1.1;

  /// When it bursts into its grown look.
  static const burstAt = gather;

  /// How long the celebration lasts after it bursts.
  static const after = 2.8;

  /// When it's all over.
  static const end = burstAt + after;

  /// Its pop as it bursts: bigger than a stage's (`PlantSprite.pop`),
  /// squashed right down, flung up tall, then wobbling to rest.
  static const pop = [
    (1.3, 0.62),
    (0.78, 1.38),
    (1.14, 0.88),
    (0.93, 1.07),
    (1.03, 0.98),
  ];
  static const popFrame = 0.11;

  /// How far it's shaken sideways at [t] while it gathers itself, in art
  /// pixels: still at first, then side to side, quicker and quicker.
  static int trembleAt(double t) {
    if (t >= burstAt) return 0;
    final k = t / gather;
    if (k < 0.2) return 0;
    final phase = 22 * k * k;
    return math.sin(phase * math.pi) >= 0 ? 1 : -1;
  }

  /// How bright the light pooling under it is at [t] while it gathers
  /// itself, 0 to 1.
  static double gatherGlowAt(double t) {
    if (t >= burstAt) return 0;
    final k = (t / gather).clamp(0.0, 1.0);
    return k * k;
  }

  /// The pillar of light at [t], 0 to 1: it flashes up as it bursts and
  /// fades slowly.
  static double pillarAt(double t) {
    final s = t - burstAt;
    if (s < 0 || s >= pillarFor) return 0;
    if (s < 0.08) return s / 0.08;
    return math.pow(1 - (s - 0.08) / (pillarFor - 0.08), 1.6).toDouble();
  }

  static const pillarFor = 1.8;

  /// The sunburst behind it at [t], 0 to 1: rays of light fanning out
  /// from its middle as it bursts, turning slowly ([raysTurn] turns a
  /// second), fading over [raysFor].
  static double raysAt(double t) {
    final s = t - burstAt;
    if (s < 0 || s >= raysFor) return 0;
    if (s < 0.12) return s / 0.12;
    return math.pow(1 - (s - 0.12) / (raysFor - 0.12), 1.3).toDouble();
  }

  static const raysFor = 2.2, raysTurn = 0.06, rays = 12;

  /// How many of the nearest critters cheer as it bursts.
  static const cheerers = 3;
}

/// A hash for spreading things evenly but not in rows.
double _jitter(int i, int salt) {
  final v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

/// A bit of confetti flung up off the plant's top as it bursts, in coarse
/// pixels: up and out at [speed] ([vx], [vy]), slowed by the air
/// ([drag]), then fluttering down side to side, till [life] is up.
class Confetti {
  const Confetti({
    required this.vx,
    required this.vy,
    required this.color,
    required this.life,
    required this.phase,
    required this.delay,
  });

  final double vx, vy, life, phase, delay;
  final ui.Color color;

  /// How quickly the air slows it, and how hard it falls.
  static const drag = 2.4, gravity = 26.0;

  /// How far it flutters side to side as it falls, coarse pixels, and how
  /// fast.
  static const flutter = 1.4, flutterRate = 7.0;

  /// Where it is [t] seconds after the burst, from the top, in coarse
  /// pixels, or null when it's not there (not yet, or gone).
  ui.Offset? at(double t) {
    final s = t - delay;
    if (s < 0 || s >= life) return null;
    final e = 1 - math.exp(-drag * s);
    const fall = gravity / drag;
    final x = vx / drag * e;
    final y = (vy - fall) / drag * e + fall * s;
    final sway = flutter * math.sin(flutterRate * s + phase) * math.min(1, s);
    return ui.Offset(x + sway, y);
  }

  /// Whether it shows its wide side at [t] (it turns as it falls).
  bool wideAt(double t) => math.sin(flutterRate * 1.5 * t + phase) >= 0;
}

/// A star twinkling round the plant's crown after it bursts, at [at]
/// (coarse pixels from the top), from [delay] seconds after the burst.
class FinaleStar {
  const FinaleStar({required this.at, required this.delay});

  final ui.Offset at;
  final double delay;

  /// How long one twinkles.
  static const life = 0.7;

  /// Its arms' length at [t] seconds after the burst: 0 none, then 1, 2,
  /// 3, 2, 1 and gone.
  int sizeAt(double t) {
    final k = (t - delay) / life;
    if (k < 0 || k >= 1) return 0;
    if (k < 0.15 || k >= 0.85) return 1;
    if (k < 0.3 || k >= 0.7) return 2;
    return 3;
  }
}

/// A mote of light drawn in to the plant's top as it gathers itself, from
/// [from] (coarse pixels from the top), arriving at [arrive] seconds.
class FinaleMote {
  const FinaleMote({required this.from, required this.start});

  final ui.Offset from;
  final double start;

  /// Where it is at [t] (seconds from the start of the gather), from the
  /// top, or null when it isn't there.
  ui.Offset? at(double t) {
    if (t < start || t >= Finale.burstAt) return null;
    final k = ((t - start) / (Finale.burstAt - start)).clamp(0.0, 1.0);
    final e = k * k * k;
    return from * (1 - e);
  }
}

/// Draws one coarse pixel at ([x], [y]) coarse pixels.
void _pixel(ui.Canvas canvas, num x, num y, ui.Color color) {
  const c = TerrariumArt.coarse * 1.0;
  canvas.drawRect(
    ui.Rect.fromLTWH(x * c, y * c, c, c),
    ui.Paint()
      ..isAntiAlias = false
      ..color = color,
  );
}

/// A plant's grown-up finale ([Finale]), drawn over the ground band: light
/// pooling under it and motes drawn in as it gathers itself; then a pillar
/// of soft light, rings rushing out over the ground, confetti and stars on
/// whole coarse pixels in palette colors. It follows its plant's
/// `finaleTime` and goes when that's over. Not with Reduce Motion (the
/// plant just grows).
class GrownFinale extends Component with HasGameReference<TerrariumGame> {
  GrownFinale(this.plant, {required ui.Offset top})
    : super(priority: Depth.guide - 2) {
    const c = TerrariumArt.coarse;
    this.top = ui.Offset(
      (top.dx / c).roundToDouble(),
      (top.dy / c).roundToDouble(),
    );
  }

  final PlantSprite plant;

  /// The plant's grown top, in coarse pixels from the art's top left.
  late final ui.Offset top;

  /// Confetti colors: the warm and pale sprite ramps.
  static const colors = [
    Palette.cream3,
    Palette.blush2,
    Palette.blush1,
    Palette.coral1,
    Palette.glow3,
    Palette.glow2,
    Palette.rose7,
    Palette.cream2,
  ];

  /// The confetti flung up as it bursts.
  static final confetti = [
    for (var i = 0; i < 64; i++)
      Confetti(
        vx: (i.isEven ? 1 : -1) * (8 + 70 * _jitter(i, 1)),
        vy: -(55 + 70 * _jitter(i, 2)),
        color: colors[i % colors.length],
        life: 2.0 + 0.8 * _jitter(i, 3),
        phase: 2 * math.pi * _jitter(i, 4),
        delay: 0.12 * _jitter(i, 5),
      ),
  ];

  /// The stars twinkling round its crown.
  static final stars = [
    for (var i = 0; i < 16; i++)
      FinaleStar(
        at: ui.Offset(
          ((i.isEven ? 1 : -1) * (3 + 18 * _jitter(i, 6))).roundToDouble(),
          (-12 + 26 * _jitter(i, 7)).roundToDouble(),
        ),
        delay: 0.05 + 0.13 * i + 0.1 * _jitter(i, 8),
      ),
  ];

  /// The motes drawn in as it gathers itself.
  static final motes = [
    for (var i = 0; i < 10; i++)
      FinaleMote(
        from: ui.Offset.fromDirection(
          2 * math.pi * i / 10 + _jitter(i, 9),
          12 + 8 * _jitter(i, 10),
        ),
        start: 0.55 * Finale.gather * _jitter(i, 11),
      ),
  ];

  @override
  void update(double dt) {
    if (plant.finaleTime == null || !plant.isMounted) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final t = plant.finaleTime;
    if (t == null) return;
    final foot = plant.foot;
    final color = waterGlowColor(game.lighting.glow);
    // Light pooling under it as it gathers itself.
    final g = Finale.gatherGlowAt(t);
    if (g > 0) {
      drawGlowPool(canvas, foot, 10 + 14 * g, 0.75 * g, color);
    }
    _rays(canvas, t);
    _pillar(canvas, Finale.pillarAt(t));
    if (t < Finale.burstAt) {
      for (final m in motes) {
        final at = m.at(t);
        if (at == null) continue;
        _pixel(
          canvas,
          (top.dx + at.dx).round(),
          (top.dy + at.dy).round(),
          Palette.cream3,
        );
      }
      return;
    }
    final s = t - Finale.burstAt;
    // The flash, and two rings rushing out over the ground.
    if (s < 0.9) {
      final k = s / 0.9;
      final out = 1 - math.pow(1 - k, 3).toDouble();
      drawGlowPool(canvas, foot, 18 + 30 * out, 1 - k, Palette.cream3);
      drawGlowRing(canvas, foot, 10 + 90 * out, 1 - k, Palette.cream3);
      drawGlowRing(canvas, foot, 8 + 60 * out, 0.9 * (1 - k), color);
    }
    for (final st in stars) {
      final size = st.sizeAt(s);
      if (size == 0) continue;
      final x = top.dx + st.at.dx, y = top.dy + st.at.dy;
      _pixel(canvas, x, y, Palette.cream3);
      for (var r = 1; r <= size; r++) {
        final arm = r == size ? Palette.glow2 : Palette.glow3;
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          _pixel(canvas, x + dx * r, y + dy * r, arm);
        }
      }
    }
    for (final c in confetti) {
      final at = c.at(s);
      if (at == null) continue;
      final x = (top.dx + at.dx).round(), y = (top.dy + at.dy).round();
      _pixel(canvas, x, y, c.color);
      if (c.wideAt(s)) _pixel(canvas, x + 1, y, c.color);
    }
  }

  /// The sunburst ([Finale.raysAt]): soft rays of warm light fanning out
  /// from its middle, turning slowly, screened. Soft light, so it's
  /// smooth.
  void _rays(ui.Canvas canvas, double t) {
    final k = Finale.raysAt(t);
    if (k <= 0) return;
    const c = TerrariumArt.coarse;
    final mid = ui.Offset(plant.foot.dx, (plant.foot.dy + top.dy * c) / 2);
    final turn = 2 * math.pi * Finale.raysTurn * (t - Finale.burstAt);
    final reach =
        40 + 50 * math.min(1.0, (t - Finale.burstAt) / 0.3).toDouble();
    final paint = ui.Paint()
      ..blendMode = ui.BlendMode.screen
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4)
      ..shader = ui.Gradient.radial(
        mid,
        reach,
        [
          Palette.cream3.withValues(alpha: 0.7 * k),
          game.lighting.glow.withValues(alpha: 0.35 * k),
          Palette.glow3.withValues(alpha: 0),
        ],
        const [0, 0.5, 1],
      );
    const half = math.pi / Finale.rays * 0.38;
    final path = ui.Path();
    for (var i = 0; i < Finale.rays; i++) {
      final a = turn + 2 * math.pi * i / Finale.rays;
      final long = reach * (i.isEven ? 1 : 0.7);
      path
        ..moveTo(mid.dx, mid.dy)
        ..lineTo(
          mid.dx + long * math.cos(a - half),
          mid.dy + long * math.sin(a - half),
        )
        ..lineTo(
          mid.dx + long * math.cos(a + half),
          mid.dy + long * math.sin(a + half),
        )
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  /// A soft pillar of light rising from its foot past its top, at
  /// [strength] (0 to 1), screened. Soft light, so it's smooth.
  void _pillar(ui.Canvas canvas, double strength) {
    if (strength <= 0) return;
    const c = TerrariumArt.coarse;
    final foot = plant.foot;
    final topY = top.dy * c;
    final height = (foot.dy - topY) * 3 + 40;
    final width = plant.type.size.width * 0.9;
    final rect = ui.Rect.fromLTRB(
      foot.dx - width / 2,
      foot.dy - height,
      foot.dx + width / 2,
      foot.dy + 4,
    );
    final glow = Palette.cream3;
    canvas.drawRect(
      rect,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6)
        ..shader = ui.Gradient.linear(
          rect.bottomCenter,
          rect.topCenter,
          [
            glow.withValues(alpha: strength),
            glow.withValues(alpha: 0.6 * strength),
            glow.withValues(alpha: 0),
          ],
          const [0, 0.5, 1],
        ),
    );
  }
}
