import 'dart:math' as math;

import 'critters.dart';

/// A critter's happy little reaction to being tapped: it shows its happy
/// face for [happyFor] seconds, hopping once at the start: it crouches
/// ([crouchTime], [CritterPose.crouch]), springs up in an arc [hopHeight]
/// art pixels high over [hopTime] seconds (v1's wake-up hop's timing),
/// squashes as it lands ([squashTime]) and beams, half-blinking out of it
/// at the end ([blinkTime]). With Reduce Motion ([hop] false) it's just the
/// face.
class Cheer {
  Cheer({this.hop = true});

  /// How high the hop goes, in art pixels: like the walk's bounce, but
  /// bigger.
  static const hopHeight = 2.5;

  /// How long it crouches before springing up, in seconds.
  static const crouchTime = 0.1;

  /// How long the hop takes, in seconds.
  static const hopTime = 0.45;

  /// How long it squashes as it lands, in seconds.
  static const squashTime = 0.1;

  /// How long it half-blinks out of its happy face at the end.
  static const blinkTime = 0.06;

  /// How long it beams, hop and all, before it goes back to what it was
  /// doing.
  static const happyFor = 1.5;

  /// Whether it hops (not with Reduce Motion).
  final bool hop;

  double _t = 0;

  /// Seconds since it started.
  double get time => _t;

  bool get done => _t >= happyFor;

  /// Whether it's in the air.
  bool get hopping => hop && _t > crouchTime && _t < crouchTime + hopTime;

  /// How high it is off the ground, in art pixels: a half sine over
  /// [hopTime] after its crouch, then 0.
  double get lift =>
      hopping ? math.sin(math.pi * (_t - crouchTime) / hopTime) * hopHeight : 0;

  /// The frame it shows now.
  CritterPose get pose {
    if (_t >= happyFor - blinkTime) return CritterPose.blinkHalf;
    if (!hop) return CritterPose.happy;
    if (_t < crouchTime) return CritterPose.crouch;
    final landed = _t - crouchTime - hopTime;
    if (landed >= 0 && landed < squashTime) return CritterPose.crouch;
    return CritterPose.happy;
  }

  void update(double dt) => _t += dt;
}
