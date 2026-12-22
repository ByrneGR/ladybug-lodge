import 'dart:math' as math;
import 'dart:ui' as ui;

/// How the bed, its covers and the bug in it are drawn [BedPulse.at] a
/// moment: [grow] bigger (a share, about [about], the bed's foot in the
/// jar) and [dx] art pixels aside.
typedef BedShake = ({double grow, double dx, ui.Offset about});

/// The bed's pulse as a bug's tucked in (`TuckPhase.tucked`): it throbs
/// a few times, each beat softer, buzzing side to side as it swells, the
/// bed, its covers and the bug in it together. Felt too: the screen taps
/// a haptic on each beat ([beats]). Not with Reduce Motion.
abstract final class BedPulse {
  /// The beats: when each starts, seconds after it's tucked in, and how
  /// strong it is (1 the first).
  static const beats = [
    (start: 0.0, strength: 1.0),
    (start: 0.22, strength: 0.6),
    (start: 0.44, strength: 0.35),
  ];

  /// How long a beat's swell takes, seconds.
  static const beatFor = 0.2;

  /// How much bigger it is at a full beat's peak (a share), across; up,
  /// [tall] as much.
  static const swell = 0.06, tall = 0.6;

  /// How far aside it buzzes at a full beat, art pixels, and how often
  /// it flips side, seconds.
  static const buzz = 2.0, buzzEvery = 0.035;

  /// When it's all over.
  static double get length => beats.last.start + beatFor;

  /// How it's drawn [t] seconds after it's tucked in: its swell and
  /// buzz; null between beats and once it's over.
  static ({double grow, double dx})? at(double t) {
    for (final b in beats) {
      final k = (t - b.start) / beatFor;
      if (k < 0 || k >= 1) continue;
      final env = math.sin(math.pi * k);
      final side = (t - b.start) ~/ buzzEvery % 2 == 0 ? 1 : -1;
      final dx = (buzz * b.strength * (1 - k)).roundToDouble() * side;
      return (grow: swell * b.strength * env, dx: dx);
    }
    return null;
  }

  /// Draws what's on [canvas] (a component at [position] in the jar) as
  /// [shake] has it.
  static void apply(ui.Canvas canvas, BedShake shake, ui.Offset position) {
    final f = shake.about - position;
    canvas
      ..translate(f.dx + shake.dx, f.dy)
      ..scale(1 + shake.grow, 1 + shake.grow * tall)
      ..translate(-f.dx, -f.dy);
  }
}
