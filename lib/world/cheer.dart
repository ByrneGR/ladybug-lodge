import 'dart:math' as math;

/// A critter's happy little reaction to being tapped: it shows its happy
/// face for [happyFor] seconds, hopping once at the start, an arc
/// [hopHeight] art pixels high over [hopTime] seconds (v1's wake-up hop's
/// timing). With Reduce Motion ([hop] false) it's just the face.
class Cheer {
  Cheer({this.hop = true});

  /// How high the hop goes, in art pixels: like the walk's bounce, but
  /// bigger.
  static const hopHeight = 2.5;

  /// How long the hop takes, in seconds.
  static const hopTime = 0.45;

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
  bool get hopping => hop && _t > 0 && _t < hopTime;

  /// How high it is off the ground, in art pixels: a half sine over
  /// [hopTime], then 0.
  double get lift => hopping ? math.sin(math.pi * _t / hopTime) * hopHeight : 0;

  void update(double dt) => _t += dt;
}
