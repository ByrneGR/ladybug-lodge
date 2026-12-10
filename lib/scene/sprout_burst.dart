import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';

/// The timing of a seed sprouting at its first watering, in seconds from
/// the tap: the water soaks in ([soak]), the patted soil swells into a
/// hump and starts to shake ([swell]), cracks open ([crack], green peeking
/// through at the last), then the sprout bursts up at [burstAt] ([rise]:
/// short and squat to tall and thin, settling) while crumbs fly off to
/// both sides and sparkles twinkle round its top ([SproutBurst]).
abstract final class Sprouting {
  /// Seconds for the water to land and soak in before the soil stirs.
  static const soak = 0.6;

  /// Seconds the soil swells (the crack is its last [crack]).
  static const swell = 1.1;

  /// Seconds the hump is cracked open before it bursts.
  static const crack = 0.35;

  /// When the sprout bursts up.
  static const burstAt = soak + swell;

  /// The sprout's rise once it bursts: its width and height as shares of
  /// its canvas, about its foot, [riseFrame] seconds apart, eased smoothly
  /// from one to the next (`PlantSprite.squashAt`).
  static const rise = [
    (0.6, 0.3),
    (0.85, 0.8),
    (0.92, 1.2),
    (1.14, 0.88),
    (0.96, 1.06),
    (1.02, 0.98),
  ];
  static const riseFrame = 0.11;

  /// When the rise is over and the plant stands as it is.
  static const risen = burstAt + riseFrame * 6;

  /// How long the burst's crumbs and sparkles last after [burstAt].
  static const after = 1.8;

  /// When it's all over.
  static const end = burstAt + after;

  /// How swollen the hump is at [t], 0 (flat) to 1.
  static double swellAt(double t) {
    final k = ((t - soak) / swell).clamp(0.0, 1.0);
    return 1 - math.pow(1 - k, 2).toDouble();
  }

  /// How far the hump is shaken sideways at [t], in coarse pixels: still
  /// at first, then side to side, quicker and quicker as it's about to go.
  static int shakeAt(double t) {
    if (t >= burstAt) return 0;
    final k = (t - soak) / swell;
    if (k < 0.4) return 0;
    final phase = 18 * k * k;
    return math.sin(phase * math.pi) >= 0 ? 1 : -1;
  }

  /// Whether the hump is cracked open at [t].
  static bool crackedAt(double t) => t >= burstAt - crack && t < burstAt;

  /// Whether green peeks through the crack at [t] (its last half).
  static bool peeksAt(double t) => t >= burstAt - crack / 2 && t < burstAt;

  /// The sprout's rise frame at [t]: null before it bursts (it isn't
  /// drawn) and once it's risen (it's drawn as it is).
  static (double, double)? riseAt(double t) {
    if (t < burstAt || t >= risen) return null;
    return PlantSprite.squashAt(rise, t - burstAt, riseFrame);
  }

  /// Whether the sprout is hidden at [t], still under the soil.
  static bool hiddenAt(double t) => t < burstAt;

  /// When the water's glow starts, as the drops land, and when it's gone,
  /// early in the swell.
  static const glowFrom = 0.1, glowTo = 1.3;

  /// How wide the glow's ring spreads, in art pixels from the hole, start
  /// to end (it lies flat on the ground: [glowFlat] as tall as wide).
  static const glowStart = 2.0, glowReach = 18.0, glowFlat = 0.4;

  /// How bright the ring is at its brightest, screened over the soil: a
  /// soft gleam, not a flash.
  static const glowPeak = 0.6;

  /// A second, fainter ring of light follows the first [echoDelay] behind,
  /// [echo] as bright, like a ripple's second ring.
  static const echoDelay = 0.22, echo = 0.5;

  /// The water's glow at [t]: its ring's radius in art pixels and its
  /// brightness (0 to 1, times [glowPeak]), or null when there's none. It
  /// spreads fast then slows (eased out), brightening quickly as the water
  /// lands and fading as it reaches its edge, so the soil seems to drink it
  /// in just before it swells.
  static (double, double)? glowAt(double t) {
    if (t < glowFrom || t >= glowTo) return null;
    final k = (t - glowFrom) / (glowTo - glowFrom);
    final spread = 1 - math.pow(1 - k, 3).toDouble();
    final radius = glowStart + (glowReach - glowStart) * spread;
    final rise = math.min(1.0, k / 0.12);
    final fade = math.pow(1 - k, 1.25).toDouble();
    return (radius, rise * fade);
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

/// A little hash for spreading crumbs and sparkles evenly but not in rows.
double _jitter(int i, int salt) {
  final v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

/// A crumb of soil flung off the hump as the sprout bursts: from the hole
/// to [to] (coarse pixels) along an arc [arc] high over [time] seconds,
/// then lying there a moment.
class SproutCrumb {
  const SproutCrumb({
    required this.to,
    required this.arc,
    required this.time,
    required this.color,
  });

  final ui.Offset to;
  final double arc, time;
  final ui.Color color;

  /// Seconds it lies where it lands before it's gone.
  static const lies = 0.6;

  /// Where it is [t] seconds after the burst, from the hole, or null once
  /// it's gone.
  ui.Offset? at(double t) {
    if (t >= time + lies) return null;
    final k = (t / time).clamp(0.0, 1.0);
    return ui.Offset(to.dx * k, to.dy * k - arc * 4 * k * (1 - k));
  }
}

/// A sparkle round the sprout's top as it bursts: at [at] (coarse pixels
/// from the top), from [delay] seconds after the burst, a little cross
/// for its first half, then a single pixel drifting up, then gone.
class SproutSparkle {
  const SproutSparkle({required this.at, required this.delay});

  final ui.Offset at;
  final double delay;

  /// How long one lasts.
  static const life = 0.8;

  /// Its size [t] seconds after the burst: 2 a cross, 1 a pixel, 0 none.
  int sizeAt(double t) {
    final k = (t - delay) / life;
    if (k < 0 || k >= 1) return 0;
    return k < 0.45 ? 2 : 1;
  }

  /// How far it's drifted up [t] seconds after the burst, in coarse pixels.
  int riseAt(double t) => ((t - delay) / life * 2).floor().clamp(0, 2);
}

/// A seed sprouting at its first watering ([Sprouting]): the soil over it
/// swelling into a hump, shaking, cracking with green peeking through;
/// then, as the sprout bursts up ([PlantSprite.sprout]), crumbs flung to
/// both sides and sparkles round its top. On whole coarse pixels in the
/// soil's browns, sorted just in front of the plant, so the crumbs fly
/// past its stem. Tells the game as it bursts
/// ([TerrariumGame.sproutBurst]: its shadow falls, the screen's haptic). Not with Reduce Motion: the sprout just shows.
class SproutBurst extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  SproutBurst(this.plant, {required ui.Offset top}) {
    final patch = plant.type.patch;
    final topLeft = plant.foot - patch.foot;
    position = Vector2(
      TerrariumArt.snapCoarse(topLeft.dx),
      TerrariumArt.snapCoarse(topLeft.dy),
    );
    const c = TerrariumArt.coarse;
    final f = plant.foot - ui.Offset(position.x, position.y);
    hole = ui.Offset((f.dx / c).roundToDouble(), (f.dy / c).roundToDouble());
    final t = top - ui.Offset(position.x, position.y);
    this.top = ui.Offset(
      (t.dx / c).roundToDouble(),
      (t.dy / c).roundToDouble(),
    );
    updateDepth();
  }

  final PlantSprite plant;

  /// Where the hole was and the sprout's top will be, in coarse pixels
  /// from its top left.
  late final ui.Offset hole, top;

  /// Seconds since the tap that watered it.
  double get time => _time;
  double _time = 0;

  /// Whether it has burst yet.
  bool get burst => _time >= Sprouting.burstAt;

  /// The crumbs flung off as it bursts.
  static final crumbs = [
    for (var i = 0; i < 10; i++)
      SproutCrumb(
        to: ui.Offset(
          (i.isEven ? 1 : -1) * (3 + 6 * _jitter(i, 1)),
          1 + 2 * _jitter(i, 2),
        ),
        arc: 3 + 5 * _jitter(i, 3),
        time: 0.45 + 0.3 * _jitter(i, 4),
        color: const [
          Palette.wood9,
          Palette.wood7,
          Palette.wood12,
          Palette.wood5,
        ][i % 4],
      ),
  ];

  /// The sparkles round its top.
  static final sparkles = [
    for (var i = 0; i < 6; i++)
      SproutSparkle(
        at: ui.Offset(
          ((i.isEven ? 1 : -1) * (2 + 5 * _jitter(i, 5))).roundToDouble(),
          (-1 + 5 * _jitter(i, 6)).roundToDouble(),
        ),
        delay: 0.1 * i + 0.12 * _jitter(i, 7),
      ),
  ];

  @override
  double get footY => plant.footY + PlantSprite.step;

  @override
  void update(double dt) {
    final was = burst;
    _time += dt;
    if (!was && burst) game.sproutBurst(plant);
    if (_time >= Sprouting.end || !plant.isMounted) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    _glow(canvas);
    if (!burst) return _hump(canvas);
    final t = _time - Sprouting.burstAt;
    for (final c in crumbs) {
      final at = c.at(t);
      if (at == null) continue;
      _pixel(
        canvas,
        (hole.dx + at.dx).round(),
        (hole.dy - 1 + at.dy).round(),
        c.color,
      );
    }
    for (final s in sparkles) {
      final size = s.sizeAt(t);
      if (size == 0) continue;
      final x = top.dx + s.at.dx, y = top.dy + s.at.dy - s.riseAt(t);
      _pixel(canvas, x, y, Palette.cream3);
      if (size < 2) continue;
      for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        _pixel(canvas, x + dx, y + dy, Palette.glow3);
      }
    }
  }

  /// The water's glow ([Sprouting.glowAt]): a soft ring of light spreading
  /// out flat over the ground from the hole, and a gentle pool inside it,
  /// in the light's warm glow lifted toward cream. Soft light, so it's
  /// smooth rather than on the pixel grid.
  void _glow(ui.Canvas canvas) {
    _ring(canvas, Sprouting.glowAt(_time), 1, pool: true);
    _ring(
      canvas,
      Sprouting.glowAt(_time - Sprouting.echoDelay),
      Sprouting.echo,
      pool: false,
    );
  }

  /// One ring of the water's glow ([glow], from [Sprouting.glowAt]) at
  /// [strength], with its soft [pool] of light inside it.
  void _ring(
    ui.Canvas canvas,
    (double, double)? glow,
    double strength, {
    required bool pool,
  }) {
    if (glow == null) return;
    final (radius, k) = glow;
    final a = Sprouting.glowPeak * k * strength;
    if (a <= 0) return;
    final center =
        (hole + const ui.Offset(0.5, 0.5)) * TerrariumArt.coarse.toDouble();
    final color = ui.Color.lerp(game.lighting.glow, Palette.cream3, 0.5)!;
    ui.Rect oval(double r) => ui.Rect.fromCenter(
      center: center,
      width: 2 * r,
      height: 2 * r * Sprouting.glowFlat,
    );
    if (pool) {
      canvas.drawOval(
        oval(radius * 0.7),
        ui.Paint()
          ..blendMode = ui.BlendMode.screen
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3)
          ..color = color.withValues(alpha: a * 0.45),
      );
    }
    canvas.drawOval(
      oval(radius),
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.2)
        ..color = color.withValues(alpha: a),
    );
  }

  /// The hump of patted soil swelling over the seed, shaken, cracked.
  void _hump(ui.Canvas canvas) {
    final swell = Sprouting.swellAt(_time);
    if (swell <= 0) return;
    final rows = 1 + (3 * swell).round();
    final wide = 2 + 4 * swell;
    final base = hole + ui.Offset(Sprouting.shakeAt(_time).toDouble(), 0);
    int halfAt(int k) {
      final share = (k + 0.5) / rows;
      return (wide * math.sqrt(1 - share * share)).round();
    }

    // Its shadow on the soil, down and to the right of it.
    final foot = halfAt(0);
    for (var x = -foot; x <= foot + 2; x++) {
      _pixel(canvas, base.dx + x, base.dy + 1, Palette.wood0);
    }
    // A dark rim round it, so it stands up off the wet soil.
    for (var k = 0; k < rows; k++) {
      final half = halfAt(k) + 1;
      for (var x = -half; x <= half; x++) {
        _pixel(canvas, base.dx + x, base.dy - k, Palette.wood1);
      }
    }
    for (var x = -halfAt(rows - 1); x <= halfAt(rows - 1); x++) {
      _pixel(canvas, base.dx + x, base.dy - rows, Palette.wood1);
    }
    // Dry, fresh soil pushing up: lit on its top left (the sun's side),
    // shaded on its right, a few pale lumps.
    for (var k = 0; k < rows; k++) {
      final half = halfAt(k);
      for (var x = -half; x <= half; x++) {
        final topEdge = k == rows - 1 || halfAt(k + 1) < x.abs();
        final color = (x * 5 + k * 3) % 7 == 0
            ? Palette.wood14
            : topEdge && x <= 0
            ? Palette.wood14
            : topEdge
            ? Palette.wood12
            : x >= half - 1 && half > 1
            ? Palette.wood7
            : x > half / 3
            ? Palette.wood9
            : Palette.wood10;
        _pixel(canvas, base.dx + x, base.dy - k, color);
      }
    }
    if (!Sprouting.crackedAt(_time)) return;
    // The crack, zigzagging down from the top, and green peeking out of it.
    final crest = base.dy - (rows - 1);
    for (final (dx, dy) in const [(0, 0), (1, 1), (0, 2), (-1, 1), (-2, 0)]) {
      if (dy < rows) _pixel(canvas, base.dx + dx, crest + dy, Palette.bark1);
    }
    if (Sprouting.peeksAt(_time)) {
      _pixel(canvas, base.dx, crest, Palette.moss7);
      _pixel(canvas, base.dx, crest - 1, Palette.moss9);
    }
  }
}
