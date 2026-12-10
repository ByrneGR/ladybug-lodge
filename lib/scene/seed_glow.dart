import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/palette.dart';

/// The soft glow round a seed patted down and waiting for its water: a
/// pool of light breathing over its soil and, every [every] seconds, a
/// ring of light rippling out from it and fading, calling the player to
/// water it. Watered, it gives way to the sprout's own ring
/// (`Sprouting.glowAt`), which spreads out from where it was.
abstract final class SeedGlow {
  /// Seconds it takes to fade in once the seed's packet is in.
  static const fadeIn = 0.8;

  /// Seconds from one ring to the next (and one breath of the pool).
  static const every = 2.4;

  /// Seconds a ring takes to spread out and fade.
  static const ringFor = 1.4;

  /// How wide a ring spreads, in art pixels from the hole, start to end.
  static const ringStart = 4.0, ringReach = 17.0;

  /// The pool's brightness, dimmest to brightest over a breath, and a
  /// ring's at its brightest: soft, so it's an invitation, not a flash.
  static const pool = (low: 0.22, high: 0.5), ringPeak = 0.65;

  /// How wide the pool is, in art pixels from the hole: about the soil
  /// patch's half-width.
  static const poolReach = 10.0;

  /// The pool's brightness [t] seconds after the seed started waiting.
  static double poolAt(double t) {
    final fade = math.min(1.0, math.max(0.0, t) / fadeIn);
    final breath = 0.5 - 0.5 * math.cos(2 * math.pi * t / every);
    return fade * (pool.low + (pool.high - pool.low) * breath);
  }

  /// The ring [t] seconds after the seed started waiting: its radius in art
  /// pixels and brightness (0 to [ringPeak]), or null between rings. Each
  /// starts as the pool is at its brightest, spreads fast then slows, and
  /// fades as it reaches its edge.
  static (double, double)? ringAt(double t) {
    final start = t - every / 2;
    if (start < 0) return null;
    final k = (start % every) / ringFor;
    if (k >= 1) return null;
    final spread = 1 - math.pow(1 - k, 3).toDouble();
    final rise = math.min(1.0, k / 0.12);
    final fade = math.pow(1 - k, 1.25).toDouble();
    return (
      ringStart + (ringReach - ringStart) * spread,
      ringPeak * rise * fade,
    );
  }
}

/// How flat a glow lies on the ground: as tall as wide times this.
const glowFlat = 0.4;

/// The water's glow color: the light's warm [glow] lifted toward cream.
ui.Color waterGlowColor(ui.Color glow) =>
    ui.Color.lerp(glow, Palette.cream3, 0.5)!;

/// A soft pool of light lying flat on the ground at [center], [radius] art
/// pixels across its half-width, screened at [alpha].
void drawGlowPool(
  ui.Canvas canvas,
  ui.Offset center,
  double radius,
  double alpha,
  ui.Color color,
) {
  if (alpha <= 0) return;
  canvas.drawOval(
    ui.Rect.fromCenter(
      center: center,
      width: 2 * radius,
      height: 2 * radius * glowFlat,
    ),
    ui.Paint()
      ..blendMode = ui.BlendMode.screen
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3)
      ..color = color.withValues(alpha: alpha),
  );
}

/// A soft ring of light lying flat on the ground at [center], [radius] art
/// pixels across its half-width, screened at [alpha].
void drawGlowRing(
  ui.Canvas canvas,
  ui.Offset center,
  double radius,
  double alpha,
  ui.Color color,
) {
  if (alpha <= 0) return;
  canvas.drawOval(
    ui.Rect.fromCenter(
      center: center,
      width: 2 * radius,
      height: 2 * radius * glowFlat,
    ),
    ui.Paint()
      ..blendMode = ui.BlendMode.screen
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.2)
      ..color = color.withValues(alpha: alpha),
  );
}
