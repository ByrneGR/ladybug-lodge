import 'dart:ui';

import 'package:flame/post_process.dart';
import 'package:flame/components.dart';

import 'terrarium_game.dart';

/// A 4 × 5 color matrix (rows r, g, b, a; columns r, g, b, a, offset), as
/// [ColorFilter.matrix] takes it, but with offsets in 0..1.
typedef ColorMatrix = List<double>;

/// Composes color matrices: [b] then [a] (a ∘ b).
ColorMatrix composeColor(ColorMatrix a, ColorMatrix b) {
  final out = List<double>.filled(20, 0);
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 5; c++) {
      var v = c == 4 ? a[r * 5 + 4] : 0.0;
      for (var k = 0; k < 4; k++) {
        v += a[r * 5 + k] * b[k * 5 + c];
      }
      out[r * 5 + c] = v;
    }
  }
  return out;
}

ColorMatrix _scaleOffset(
  double r,
  double g,
  double b, [
  Offset3 o = (0, 0, 0),
]) => [
  r, 0, 0, 0, o.$1, //
  0, g, 0, 0, o.$2,
  0, 0, b, 0, o.$3,
  0, 0, 0, 1, 0,
];

typedef Offset3 = (double, double, double);

/// [ColorFilter.matrix] with its offsets scaled to 0..255.
ColorFilter colorFilterOf(ColorMatrix m) => ColorFilter.matrix([
  for (var i = 0; i < 20; i++) i % 5 == 4 ? m[i] * 255 : m[i],
]);

/// Applies [m] to an rgb color in 0..1 (for tests and tuning), clamped.
Offset3 applyColor(ColorMatrix m, Offset3 c) {
  double row(int r) =>
      (m[r * 5] * c.$1 +
              m[r * 5 + 1] * c.$2 +
              m[r * 5 + 2] * c.$3 +
              m[r * 5 + 3] +
              m[r * 5 + 4])
          .clamp(0.0, 1.0);
  // Alpha is 1 for the colors here; the fourth column multiplies it.
  return (row(0), row(1), row(2));
}

const _lum = (0.2126, 0.7152, 0.0722);

/// The whole frame's color grade, like a film's: one mood per time of day.
///
/// Applied in this order: [exposure], white balance ([warmth], [tint]),
/// [saturation], [contrast] about [pivot], then [lift], which raises the
/// shadows toward a color (a little dusk purple at sunset).
class Grade {
  const Grade({
    this.exposure = 1,
    this.warmth = 0,
    this.tint = 0,
    this.saturation = 1,
    this.contrast = 1,
    this.pivot = 0.42,
    this.lift = (0, 0, 0),
  });

  final double exposure;

  /// Positive warms (more red, less blue), negative cools.
  final double warmth;

  /// Positive is greener, negative more magenta.
  final double tint;
  final double saturation;
  final double contrast;
  final double pivot;
  final Offset3 lift;

  static const neutral = Grade();

  /// The painting's midday: as painted, a little crisper.
  static const day = Grade(saturation: 1.02, contrast: 1.02);

  static const sunset = Grade(
    warmth: 0.015,
    contrast: 1.03,
    lift: (0.02, 0.008, 0.035),
  );

  /// Draft: soft and pink.
  static const sunrise = Grade(
    exposure: 1.04,
    warmth: 0.02,
    tint: -0.02,
    saturation: 0.96,
    contrast: 1.02,
    lift: (0.05, 0.03, 0.05),
  );

  /// Draft: dark and blue, the lit windows still warm.
  static const night = Grade(
    exposure: 0.78,
    warmth: -0.1,
    saturation: 0.8,
    contrast: 1.1,
    lift: (0.01, 0.015, 0.06),
  );

  ColorMatrix get matrix {
    final e = _scaleOffset(exposure, exposure, exposure);
    final wb = _scaleOffset(1 + warmth, 1 + tint, 1 - warmth);
    final s = saturation;
    final (lr, lg, lb) = _lum;
    final sat = <double>[
      lr * (1 - s) + s, lg * (1 - s), lb * (1 - s), 0, 0, //
      lr * (1 - s), lg * (1 - s) + s, lb * (1 - s), 0, 0,
      lr * (1 - s), lg * (1 - s), lb * (1 - s) + s, 0, 0,
      0, 0, 0, 1, 0,
    ];
    final k = pivot * (1 - contrast);
    final con = _scaleOffset(contrast, contrast, contrast, (k, k, k));
    final up = _scaleOffset(1 - lift.$1, 1 - lift.$2, 1 - lift.$3, lift);
    return [e, wb, sat, con, up].reduce((m, next) => composeColor(next, m));
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  static Grade lerp(Grade a, Grade b, double t) => Grade(
    exposure: _mix(a.exposure, b.exposure, t),
    warmth: _mix(a.warmth, b.warmth, t),
    tint: _mix(a.tint, b.tint, t),
    saturation: _mix(a.saturation, b.saturation, t),
    contrast: _mix(a.contrast, b.contrast, t),
    pivot: _mix(a.pivot, b.pivot, t),
    lift: (
      _mix(a.lift.$1, b.lift.$1, t),
      _mix(a.lift.$2, b.lift.$2, t),
      _mix(a.lift.$3, b.lift.$3, t),
    ),
  );
}

/// The soft glow that spills past bright things: the sky near the horizon,
/// the town's windows, sunlit moss crests, the glass's glint.
///
/// What's brighter than [threshold] (per channel, 0..1) is kept, times
/// [gain], blurred by [radius] art pixels and screened over the frame at
/// [strength]. The pixels underneath stay crisp.
class Bloom {
  const Bloom({
    required this.threshold,
    required this.gain,
    required this.radius,
    required this.strength,
    this.color = 0.35,
  });

  /// How bright (luminance, 0..1) something must be to glow.
  final double threshold;
  final double gain;
  final double radius;
  final double strength;

  /// How much of a glowing thing's own color the glow keeps (0: white by
  /// its brightness; 1: each channel on its own, which makes saturated
  /// colors glow even when they aren't bright).
  final double color;

  static const none = Bloom(threshold: 1, gain: 0, radius: 0, strength: 0);

  /// Midday: only the brightest things (the water, the clouds) glow a
  /// little.
  static const day = Bloom(
    threshold: 0.8,
    gain: 2.4,
    radius: 4,
    strength: 0.35,
  );

  static const sunset = Bloom(
    threshold: 0.62,
    gain: 2.6,
    radius: 4,
    strength: 0.75,
  );

  /// Draft.
  static const sunrise = Bloom(
    threshold: 0.78,
    gain: 2.5,
    radius: 6,
    strength: 0.45,
  );

  /// Draft: the lit windows glow most.
  static const night = Bloom(
    threshold: 0.6,
    gain: 3,
    radius: 4,
    strength: 0.7,
    color: 0.6,
  );

  /// Keeps only what's brighter than [threshold], times [gain]: each channel
  /// is mostly the luminance, with [color] of the channel itself.
  ColorMatrix get brightPass {
    final (lr, lg, lb) = _lum;
    final k = 1 - color;
    final o = -gain * threshold;
    List<double> row(int channel) => [
      gain * (k * lr + (channel == 0 ? color : 0)),
      gain * (k * lg + (channel == 1 ? color : 0)),
      gain * (k * lb + (channel == 2 ? color : 0)),
      0,
      o,
    ];
    return [...row(0), ...row(1), ...row(2), 0, 0, 0, 1, 0];
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  static Bloom lerp(Bloom a, Bloom b, double t) => Bloom(
    threshold: _mix(a.threshold, b.threshold, t),
    gain: _mix(a.gain, b.gain, t),
    radius: _mix(a.radius, b.radius, t),
    strength: _mix(a.strength, b.strength, t),
    color: _mix(a.color, b.color, t),
  );
}

/// The camera's post process: the frame's [Grade] around everything, with
/// the [Bloom] drawn inside it so the glow is graded too. Both come from
/// `game.lighting`. No image is made: the grade is a color filter on a
/// layer, and the bloom draws the world a second time through a bright pass
/// and a blur.
class GlowAndGrade extends PostProcess {
  GlowAndGrade(this.game);

  final TerrariumGame game;

  @override
  void postProcess(Vector2 size, Canvas canvas) {
    final l = game.lighting;
    canvas.saveLayer(
      null,
      Paint()..colorFilter = colorFilterOf(l.grade.matrix),
    );
    renderSubtree(canvas);
    final bloom = l.bloom;
    if (bloom.strength > 0 && bloom.radius > 0) {
      final sigma = bloom.radius * (game.fit?.zoom ?? 1);
      canvas.saveLayer(
        null,
        Paint()
          ..blendMode = BlendMode.screen
          ..color = Color.fromRGBO(
            255,
            255,
            255,
            bloom.strength.clamp(0.0, 1.0),
          )
          ..imageFilter = ImageFilter.compose(
            outer: ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.decal,
            ),
            inner: colorFilterOf(bloom.brightPass),
          ),
      );
      renderSubtree(canvas);
      canvas.restore();
    }
    canvas.restore();
  }
}
