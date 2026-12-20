import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';

/// A go on the trampoline: a critter standing beside it ([from]) hops up
/// onto its leaf ([onto], its plot's foot, with the leaf [surface] art
/// pixels above it), bounces [bounces] times, then hops back down where it
/// came from.
///
/// Each bounce is a crouch on the leaf ([contactTime], the leaf sagging,
/// [sag]) and an arc up [height] art pixels over [airTime], stretched
/// rising and falling and beaming at the top. A tap ([tap]) while it's
/// coming down or on the leaf ([goodTap]) sends the next bounce higher
/// ([boostHeight]); [streakForFlip] good taps in a row send it higher still
/// with a spin in the air ([flipHeight], [spinning]). Taps make it more
/// fun, not more of anything: a go fills the same block however it's
/// tapped. With Reduce Motion ([gentle]) it bounces low, taps don't send
/// it higher and there's no spin.
class Bounce {
  Bounce({
    required this.from,
    required this.onto,
    required this.surface,
    this.gentle = false,
    this.bounces = defaultBounces,
  });

  /// Where it stands beside the trampoline, and its plot's foot.
  final Offset from, onto;

  /// How high the leaf is over [onto], in art pixels.
  final double surface;

  /// With Reduce Motion: low bounces, no boost or spin.
  final bool gentle;

  /// How many times it bounces before hopping off.
  final int bounces;

  static const defaultBounces = 12;

  /// How long hopping on (and off) takes, and how high over the leaf the
  /// hop arcs.
  static const hopTime = 0.5, hopArc = 6.0;

  /// A bounce: how long its feet are on the leaf, and in the air.
  static const contactTime = 0.16, airTime = 0.7;

  /// How high a bounce goes: plain, gentle (Reduce Motion), after a good
  /// tap, and after [streakForFlip] in a row.
  static const height = 10.0,
      gentleHeight = 3.0,
      boostHeight = 20.0,
      flipHeight = 28.0;

  /// How much longer a boosted bounce stays up, for its height.
  static const boostAir = 1.35, flipAir = 1.6;

  /// Good taps in a row for a flip.
  static const streakForFlip = 3;

  /// A tap is good from this share of the way down a bounce, or on the
  /// leaf.
  static const goodFrom = 0.5;

  /// How many half turns a flip spins.
  static const spinHalves = 4;

  /// Where it sorts: just in front of the trampoline, so it's drawn over
  /// its leaf.
  static const inFront = Offset(0, 1);

  double _time = 0;
  int _bounce = 0;
  _Phase _phase = _Phase.hopOn;

  /// The next bounce's kind, and the one in the air now.
  _Kind _next = _Kind.plain, _now = _Kind.plain;
  int _streak = 0;
  bool _tappedThis = false;

  /// Good taps in a row ([streakForFlip] makes a flip).
  int get streak => _streak;

  /// Whether it's done and back beside the trampoline.
  bool get done => _phase == _Phase.done;

  /// Whether it's on the trampoline (not hopping on or off).
  bool get onIt => _phase == _Phase.contact || _phase == _Phase.air;

  /// Whether the leaf is pressed down: its feet are on it.
  bool get sag => _phase == _Phase.contact && _bounce > 0;

  /// How many bounces it has landed.
  int get landed => _bounce;

  double get _airTime => switch (_now) {
    _Kind.plain => airTime,
    _Kind.boost => airTime * boostAir,
    _Kind.flip => airTime * flipAir,
  };

  double get _height => gentle
      ? gentleHeight
      : switch (_now) {
          _Kind.plain => height,
          _Kind.boost => boostHeight,
          _Kind.flip => flipHeight,
        };

  /// How far through the phase it's in, 0 to 1.
  double get _share => switch (_phase) {
    _Phase.hopOn || _Phase.hopOff => _time / hopTime,
    _Phase.contact => _time / contactTime,
    _Phase.air => _time / _airTime,
    _Phase.done => 1.0,
  }.clamp(0.0, 1.0);

  /// The point on the ground it's over (it sorts by this).
  Offset get at {
    final on = onto + inFront;
    return switch (_phase) {
      _Phase.hopOn => Offset.lerp(from, on, _share)!,
      _Phase.hopOff => Offset.lerp(on, from, _share)!,
      _Phase.done => from,
      _ => on,
    };
  }

  /// How high its feet are over [at].
  double get lift {
    final k = _share;
    return switch (_phase) {
      _Phase.hopOn => surface * k + hopArc * math.sin(math.pi * k),
      _Phase.hopOff => surface * (1 - k) + hopArc * math.sin(math.pi * k),
      _Phase.contact => surface - inFront.dy - (sag ? 1 : 0),
      _Phase.air => surface - inFront.dy + _height * math.sin(math.pi * k),
      _Phase.done => 0,
    };
  }

  /// Whether it's mid-flip, and how many half turns it has spun.
  bool get spinning => _phase == _Phase.air && _now == _Kind.flip && !gentle;
  int get spun => spinning ? (_share * spinHalves).floor() : 0;

  /// The frame it shows.
  CritterPose get pose {
    final k = _share;
    switch (_phase) {
      case _Phase.hopOn || _Phase.hopOff:
        return k < 0.15 || k > 0.85 ? CritterPose.crouch : CritterPose.stretch;
      case _Phase.contact:
        return _bounce == 0 ? CritterPose.crouch : CritterPose.squash;
      case _Phase.air:
        if (spinning) {
          // Facing straight out on each half turn's middle.
          final half = (k * spinHalves) % 1;
          return half > 0.25 && half < 0.75
              ? CritterPose.front
              : CritterPose.happy;
        }
        if (k < 0.3 || k > 0.75) return CritterPose.stretch;
        return _now == _Kind.plain ? CritterPose.happy : CritterPose.surprised;
      case _Phase.done:
        return CritterPose.rest;
    }
  }

  /// A tap on it: good ([goodFrom] of the way down, or on the leaf) sends
  /// the next bounce higher, a flip after [streakForFlip] in a row; early
  /// (going up) ends the streak. One counts a bounce. Returns whether it
  /// was good.
  bool tap() {
    if (!onIt || _tappedThis || gentle) return false;
    _tappedThis = true;
    final good =
        _phase == _Phase.contact ||
        (_phase == _Phase.air && _share >= goodFrom);
    if (!good) {
      _streak = 0;
      _next = _Kind.plain;
      return false;
    }
    _streak++;
    _next = _streak >= streakForFlip ? _Kind.flip : _Kind.boost;
    if (_next == _Kind.flip) _streak = 0;
    return true;
  }

  /// Whether its next bounce is a flip: the last good tap made a streak.
  bool get flipsNext => _next == _Kind.flip;

  /// Moves on by [dt] seconds.
  void update(double dt) {
    _time += dt;
    while (true) {
      switch (_phase) {
        case _Phase.hopOn when _time >= hopTime:
          _time -= hopTime;
          _phase = _Phase.contact;
        case _Phase.contact when _time >= contactTime:
          _time -= contactTime;
          if (_bounce >= bounces) {
            _phase = _Phase.hopOff;
          } else {
            // A bounce with no tap on its way down or landing ends the
            // streak.
            if (!_tappedThis && _bounce > 0) _streak = 0;
            _tappedThis = false;
            _phase = _Phase.air;
            _now = _next;
            _next = _Kind.plain;
          }
        case _Phase.air when _time >= _airTime:
          _time -= _airTime;
          _bounce++;
          _phase = _Phase.contact;
        case _Phase.hopOff when _time >= hopTime:
          _time = 0;
          _phase = _Phase.done;
          return;
        default:
          return;
      }
    }
  }
}

enum _Phase { hopOn, contact, air, hopOff, done }

enum _Kind { plain, boost, flip }
