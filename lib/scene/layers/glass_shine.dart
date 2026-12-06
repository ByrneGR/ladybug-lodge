import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// The jar's glass catching the light: pixel highlights just inside its
/// outline (bright on the left, where the light comes from, faint on the
/// right), soft banded streaks beside them, and now and then a glint that
/// slides down the left edge.
class GlassShine extends Component with HasGameReference<TerrariumGame> {
  GlassShine() : super(priority: Depth.glass);

  static const shine = Color(0xFFFFF2DE);

  /// Seconds between glints, and how long one takes to slide down.
  static const glintEvery = 12.0;
  static const glintTime = 3.2;
  static const glintTop = 68.0;
  static const glintBottom = 430.0;

  double _t = 7;

  @override
  void update(double dt) {
    if (!game.reduceMotion) _t += dt;
  }

  /// The glint's row right now, or null between glints.
  double? get glintY {
    if (game.reduceMotion) return null;
    final into = _t % glintEvery;
    if (into > glintTime) return null;
    final eased = 0.5 - 0.5 * math.cos(math.pi * into / glintTime);
    return glintTop + (glintBottom - glintTop) * eased;
  }

  /// x on the glass's top-left curve at row [y], [inset] pixels inside.
  static double _topLeftCurveX(double y, double inset) {
    final g = TerrariumArt.glass;
    final rx = g.tlRadiusX - inset, ry = g.tlRadiusY - inset;
    final cx = g.left + g.tlRadiusX, cy = g.top + g.tlRadiusY;
    final k = ((y - cy) / ry).clamp(-1.0, 1.0);
    return cx - rx * math.sqrt(1 - k * k);
  }

  static double _bottomRightCurveX(double y, double inset) {
    final g = TerrariumArt.glass;
    final rx = g.brRadiusX - inset, ry = g.brRadiusY - inset;
    final cx = g.right - g.brRadiusX, cy = g.bottom - g.brRadiusY;
    final k = ((y - cy) / ry).clamp(-1.0, 1.0);
    return cx + rx * math.sqrt(1 - k * k);
  }

  /// A coarse pixel ([TerrariumArt.coarse], as the shine was drawn before
  /// the art went fine) at ([x], [y]), snapped to the coarse grid, [w]
  /// pixels wide.
  void _px(Canvas canvas, double x, double y, Paint paint, [double w = c]) =>
      canvas.drawRect(
        Rect.fromLTWH(
          (x / c).floorToDouble() * c,
          (y / c).floorToDouble() * c,
          w,
          c,
        ),
        paint,
      );

  static const double c = TerrariumArt.coarse * 1.0;

  @override
  void render(Canvas canvas) {
    final s = game.lighting.glassStrength;
    if (s <= 0) return;
    final paint = Paint()..isAntiAlias = false;
    final glint = glintY;

    double boost(double y, double amount) {
      if (glint == null) return 0;
      final d = (y - glint).abs();
      return d > 20 ? 0 : amount * (1 - d / 20);
    }

    // Banded streaks down the left side: brighter near the glass, fading
    // inward and toward the bottom, one coarse row at a time.
    const bands = [(8.0, 2.0, 0.12), (10.0, 4.0, 0.06), (14.0, 6.0, 0.025)];
    for (var y = 64.0; y < 444; y += c) {
      final fall = 1 - ((y - 64) / 380).clamp(0.0, 1.0);
      for (final (x, w, a) in bands) {
        final alpha = (a * (0.35 + 0.65 * fall) + boost(y, a * 1.6)) * s;
        if (alpha < 0.01) continue;
        paint.color = shine.withValues(alpha: alpha.clamp(0.0, 1.0));
        _px(canvas, x, y, paint, w);
      }
    }

    // A crisp highlight line, broken like a painted glint.
    const segments = [(72.0, 184.0), (192.0, 208.0), (216.0, 222.0)];
    for (final (from, to) in segments) {
      for (var y = from; y < to; y += c) {
        paint.color = shine.withValues(
          alpha: ((0.42 + boost(y, 0.5)) * s).clamp(0.0, 1.0),
        );
        _px(canvas, 8, y, paint);
      }
    }

    // Following the top-left curve.
    for (var y = 6.0; y < 66; y += c) {
      paint.color = shine.withValues(alpha: 0.36 * s);
      _px(canvas, _topLeftCurveX(y, 6), y, paint);
    }

    // The right side, facing away from the light: faint.
    for (var y = 92.0; y < 392; y += c) {
      final fall = 1 - ((y - 92) / 300).clamp(0.0, 1.0);
      paint.color = shine.withValues(alpha: (0.05 + 0.12 * fall) * s);
      _px(canvas, 342, y, paint);
      paint.color = shine.withValues(alpha: 0.03 * s);
      _px(canvas, 336, y, paint, 4);
    }

    // A small catch-light on the bottom-right curve.
    for (var y = 476.0; y < 502; y += c) {
      paint.color = shine.withValues(alpha: 0.22 * s);
      _px(canvas, _bottomRightCurveX(y, 6), y, paint);
    }
  }
}
