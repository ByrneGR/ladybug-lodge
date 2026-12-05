import 'dart:math' as math;

import 'critters.dart';

/// A young critter trying its wings, which are still too soft to fly on
/// (`CritterFlight.flutter`): on its spot, its shell cracks open
/// ([crack], the first liftoff frame), its wings come out ([open]), it
/// buzzes up a little for [buzzTime], beating fast ([beatRate]) and
/// wobbling ([wobble]), then drops back down with a bump: a squash on
/// landing ([bump], the breathe frame), and it folds its wings away again
/// ([tuck], [close]). It never leaves its spot.
class HopFlutter {
  HopFlutter();

  /// Seconds for each beat of it, in order.
  static const crack = 0.25;
  static const open = 0.2;
  static const buzzTime = 0.7;
  static const bump = 0.12;
  static const tuck = 0.2;
  static const close = 0.12;

  /// The whole of it, in seconds.
  static const duration = crack + open + buzzTime + bump + tuck + close;

  /// How high it gets, in art pixels: about the joy hop's height.
  static const height = 3.0;

  /// How much it wobbles up and down while buzzing, in art pixels, and how
  /// many times.
  static const wobble = 0.6;
  static const wobbles = 3;

  /// Wing beats a second: faster than a grown bug's (`Flight.beatRate`),
  /// soft little wings working hard.
  static const beatRate = 8.0;

  double _t = 0;

  /// Seconds since it started.
  double get time => _t;

  bool get done => _t >= duration;

  static const _buzzFrom = crack + open;
  static const _buzzTo = _buzzFrom + buzzTime;

  /// Whether it's off the ground.
  bool get airborne => _t > _buzzFrom && _t < _buzzTo;

  /// How high it is off the ground, in art pixels: up and back down over
  /// [buzzTime] (a half sine), wobbling as it goes.
  double get lift {
    if (!airborne) return 0;
    final k = (_t - _buzzFrom) / buzzTime;
    final arc = math.sin(math.pi * k);
    return math.max(
      0,
      height * arc + wobble * arc * math.sin(2 * math.pi * wobbles * k),
    );
  }

  /// The frame it shows now.
  CritterPose get pose {
    if (_t < crack) return CritterPose.liftoff0;
    if (_t < _buzzFrom) return CritterPose.liftoff1;
    if (_t < _buzzTo) {
      final beat = ((_t - _buzzFrom) * beatRate * CritterPose.buzz.length)
          .floor();
      return CritterPose.buzz[beat % CritterPose.buzz.length];
    }
    if (_t < _buzzTo + bump) return CritterPose.breathe;
    if (_t < _buzzTo + bump + tuck) return CritterPose.liftoff1;
    if (_t < duration) return CritterPose.liftoff0;
    return CritterPose.rest;
  }

  void update(double dt) => _t += dt;
}
