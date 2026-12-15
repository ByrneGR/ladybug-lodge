import 'dart:math' as math;

import 'critters.dart';
import 'idle.dart';

/// A young critter trying its wings, which are still too soft to fly on
/// (`CritterFlight.flutter`): on its spot, its wings slide out and its
/// shell parts a pixel at a time ([opening], the liftoff frames), it buzzes
/// up a little for [buzzTime], beating fast ([beatRate]), wobbling
/// ([wobble]) and teetering side to side ([teeter]), then drops back down
/// with a bump ([CritterPose.flutterLand]) and stumbles ([closing]):
/// pitched forward over its front foot, it skids a little way on
/// ([skid], [drift]), then catches itself, leaning back with a sheepish
/// wink as it steps back onto its spot. It never leaves its spot.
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

  /// Landing: the bump down, the stumble forward, then catching itself.
  static const closing = <HeldPose>[
    (CritterPose.flutterLand, 0.1),
    (CritterPose.stumble, stumbleTime),
    (CritterPose.steady, steadyTime),
  ];

  /// Seconds pitched forward, skidding on, and catching itself.
  static const stumbleTime = 0.4;
  static const steadyTime = 0.5;

  /// How far it skids on past its spot as it stumbles, in art pixels (it
  /// steps back as it catches itself).
  static const skid = 3.0;

  /// How far it teeters side to side while buzzing, in art pixels.
  static const teeter = 1.5;

  static final _openTime = IdleAnimation.timeOf(opening);
  static final _closeTime = IdleAnimation.timeOf(closing);

  /// The whole of it, in seconds.
  static final duration = _openTime + buzzTime + _closeTime;

  /// How high it gets, in art pixels: about the joy hop's height.
  static const height = 6.0;

  /// How much it wobbles up and down while buzzing, in art pixels, and how
  /// many times.
  static const wobble = 1.2;
  static const wobbles = 3;

  /// Wing beats a second: a quick buzz of soft little wings working hard (every other frame of the beat,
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

  /// How far it's drawn ahead of its spot, in art pixels, facing [way]
  /// (1 right, -1 left): teetering in the air, skidding on as it
  /// stumbles, easing back as it catches itself. Drawn only: its spot
  /// stays.
  double drift(int way) {
    if (airborne) {
      final k = (_t - _buzzFrom) / buzzTime;
      return way * teeter * math.sin(math.pi * k) * math.sin(5 * math.pi * k);
    }
    final from = _buzzTo + IdleAnimation.timeOf(closing.take(1).toList());
    final t = _t - from;
    if (t <= 0 || done) return 0;
    if (t < stumbleTime) {
      final k = t / stumbleTime;
      return way * skid * (1 - (1 - k) * (1 - k));
    }
    final k = math.min(1.0, (t - stumbleTime) / steadyTime);
    return way * skid * (1 - k * k * (3 - 2 * k));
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
