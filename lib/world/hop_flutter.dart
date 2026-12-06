import 'dart:math' as math;

import 'critters.dart';
import 'idle.dart';

/// A young critter trying its wings, which are still too soft to fly on
/// (`CritterFlight.flutter`): on its spot, its wings slide out and its
/// shell parts a pixel at a time ([opening], the liftoff frames), it buzzes
/// up a little for [buzzTime], beating fast ([beatRate]) and wobbling
/// ([wobble]), then drops back down with a bump ([closing]: a squash on
/// landing, [CritterPose.flutterLand]) and folds its wings away again. It
/// never leaves its spot.
class HopFlutter {
  HopFlutter();

  /// Opening up on its spot, each frame and how long it's held.
  static const opening = <HeldPose>[
    (CritterPose.liftoff0, 0.15),
    (CritterPose.liftoff1, 0.1),
    (CritterPose.liftoff2, 0.08),
    (CritterPose.liftoff3, 0.08),
  ];

  /// Seconds buzzing in the air.
  static const buzzTime = 0.7;

  /// Landing: the bump down, then its wings folding away and its shell
  /// closing a pixel at a time.
  static const closing = <HeldPose>[
    (CritterPose.flutterLand, 0.12),
    (CritterPose.liftoff1, 0.12),
    (CritterPose.liftoff0, 0.12),
  ];

  static final _openTime = IdleAnimation.timeOf(opening);
  static final _closeTime = IdleAnimation.timeOf(closing);

  /// The whole of it, in seconds.
  static final duration = _openTime + buzzTime + _closeTime;

  /// How high it gets, in art pixels: about the joy hop's height.
  static const height = 3.0;

  /// How much it wobbles up and down while buzzing, in art pixels, and how
  /// many times.
  static const wobble = 0.6;
  static const wobbles = 3;

  /// Wing beats a second: faster than a grown bug's (`Flight.beatRate`),
  /// soft little wings working hard (every other frame of the beat,
  /// [CritterPose.buzz], so 24 frames a second).
  static const beatRate = 8.0;

  double _t = 0;

  /// Seconds since it started.
  double get time => _t;

  bool get done => _t >= duration;

  static final _buzzFrom = _openTime;
  static final _buzzTo = _buzzFrom + buzzTime;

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
    if (_t < _buzzFrom) return IdleAnimation.frameAt(opening, _t);
    if (_t < _buzzTo) {
      final beat = ((_t - _buzzFrom) * beatRate * CritterPose.buzz.length)
          .floor();
      return CritterPose.buzz[beat % CritterPose.buzz.length];
    }
    if (_t < duration) return IdleAnimation.frameAt(closing, _t - _buzzTo);
    return CritterPose.rest;
  }

  void update(double dt) => _t += dt;
}
