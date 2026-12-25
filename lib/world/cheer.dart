import 'dart:math' as math;

import 'ball_moves.dart';
import 'critters.dart';

/// A critter's happy little reaction to being tapped: it shows its happy
/// face for [happyFor] seconds, hopping once at the start: it crouches
/// ([crouchTime], [CritterPose.crouch]), springs up in an arc [hopHeight]
/// art pixels high over [hopTime] seconds (v1's wake-up hop's timing),
/// stretched a row taller on the way up and down
/// ([CritterPose.stretch], its own shape at the top, [stretchShare]),
/// squashes as it lands ([CritterPose.squash], [squashTime]), rises out of
/// it through a crouch ([recoverTime]) and beams, half-blinking out of it at the end
/// ([blinkTime]). Tapped again soon after ([wink]), it winks instead of
/// beaming ([CritterPose.wink]). With Reduce Motion ([hop] false) it's
/// just the face.
///
/// A shy one ([shy]) doesn't hop the first time: startled, it ducks into
/// its shell ([CritterPose.hide], till [shyHideUntil]), peeks out
/// ([CritterPose.peek], till [shyPeekUntil]), then smiles, over [shyFor].
/// Tapped again soon after ([wink]) it's warmed to you, and hops like any
/// other.
///
/// Fed nectar ([Cheer.sip]), it eats first: it looks out at you
/// ([CritterPose.front]), opens wide as the drop falls in
/// ([CritterPose.gulp], [dropFrom] to [dropIn]), chews, bobbing
/// ([CritterPose.munch] and [CritterPose.munchDown], [chewFrame] each),
/// then crouches and hops for joy licking its lips ([CritterPose.yum]),
/// with hearts popping up ([heartsAt]), and beams for the rest of
/// [sipFor]. With Reduce Motion there's no hop, falling drop or hearts:
/// just the faces.
class Cheer {
  Cheer({
    this.hop = true,
    this.wink = false,
    this.height = hopHeight,
    bool shy = false,
  }) : sipping = false,
       shy = shy && !wink,
       move = null,
       length = shy && !wink ? shyFor : happyFor,
       hopAt = crouchTime;

  /// Playing the ball back with [move] ([BallMove]): its frames, timed so
  /// it meets the ball on its strike frame at [BallMove.contactAt]; a hop
  /// move hops [BallMove.hopHeight] (not with Reduce Motion, [hop] false,
  /// though a move of frames still plays them: they're its limbs, not a
  /// leap).
  Cheer.strike(BallMove this.move, {this.hop = true})
    : sipping = false,
      shy = false,
      wink = false,
      height = move.hopHeight,
      length = move.steps.isEmpty ? happyFor : move.length,
      hopAt = crouchTime;

  /// Fed nectar: it eats, then hops for joy (if [hop]).
  Cheer.sip({this.hop = true})
    : sipping = true,
      shy = false,
      wink = false,
      height = hopHeight,
      length = sipFor,
      move = null,
      hopAt = sipHopAt;

  /// How high the hop goes, in art pixels: like the walk's bounce, but
  /// bigger.
  static const hopHeight = 5.0;

  /// How long it crouches before springing up, in seconds.
  static const crouchTime = 0.1;

  /// How long the hop takes, in seconds.
  static const hopTime = 0.45;

  /// How long it squashes as it lands, in seconds, then how long it
  /// rises out of it, crouched.
  static const squashTime = 0.08;
  static const recoverTime = 0.07;

  /// The share of the hop it's stretched at each end, rising and falling:
  /// in between, at the top, it's its own shape.
  static const stretchShare = 0.35;

  /// How long it half-blinks out of its happy face at the end.
  static const blinkTime = 0.06;

  /// How long it beams, hop and all, before it goes back to what it was
  /// doing.
  static const happyFor = 1.5;

  /// A shy one's: how long it takes, and until when it's startled, hidden
  /// in its shell and peeking out of it, before it smiles.
  static const shyFor = 2.3;
  static const shyStartUntil = 0.12, shyHideUntil = 0.9, shyPeekUntil = 1.4;

  /// How long eating and its joy last, in seconds.
  static const sipFor = 2.8;

  /// Eating's steps, each until its time (seconds from the start): it
  /// looks out at you, then opens wide for the drop, then chews.
  static const lookFor = 0.2;
  static const gulpUntil = 0.6;
  static const chewUntil = 1.38;

  /// How long each chewing frame shows, munch then munch bobbed down.
  static const chewFrame = 0.13;

  /// When the drop starts falling toward its open mouth, and when it's in.
  static const dropFrom = 0.22, dropIn = 0.55;

  /// When it springs up for joy after eating (a [crouchTime] crouch
  /// first), and when it stops licking its lips after landing.
  static const sipHopAt = 1.48;
  static const yumUntil = 2.4;

  /// When the hearts pop up, and how long they last.
  static const heartsAt = 1.5, heartsFor = 1.1;

  /// How high it hops ([hopHeight], unless it's springing for a ball).
  final double height;

  /// Whether it hops (not with Reduce Motion).
  final bool hop;

  /// Whether it winks rather than beams (tapped again soon after a cheer).
  final bool wink;

  /// Whether it's being shy about it: no hop, hiding in its shell first.
  final bool shy;

  /// Whether it's eating nectar rather than just hopping for joy.
  final bool sipping;

  /// The ball move it's playing, if it's playing the ball back
  /// ([Cheer.strike]).
  final BallMove? move;

  /// Whether it's playing a move of its own frames (not a hop).
  bool get _frames => move?.steps.isNotEmpty ?? false;

  /// How long it lasts, in seconds.
  final double length;

  /// When it springs up (after its crouch).
  final double hopAt;

  double _t = 0;

  /// Seconds since it started.
  double get time => _t;

  bool get done => _t >= length;

  /// Whether it's in the air.
  bool get hopping =>
      hop && !shy && !_frames && _t > hopAt && _t < hopAt + hopTime;

  /// How high it is off the ground, in art pixels: a half sine over
  /// [hopTime] after its crouch, then 0.
  double get lift {
    final m = move;
    if (m != null && m.airborne) return hop ? m.liftAt(_t) : 0;
    return hopping ? math.sin(math.pi * (_t - hopAt) / hopTime) * height : 0;
  }

  /// How far the nectar drop has fallen toward its mouth, 0 (just let go,
  /// above it) to 1 (in), or null when there's no drop (before, after, or
  /// not [sipping]; none with Reduce Motion).
  double? get drop {
    if (!sipping || !hop || _t < dropFrom || _t >= dropIn) return null;
    final k = (_t - dropFrom) / (dropIn - dropFrom);
    return k * k; // falling faster as it goes
  }

  /// How far through the hearts are, 0 to 1, or null when there are none
  /// (not [sipping], before or after them; none with Reduce Motion).
  double? get hearts {
    if (!sipping || !hop) return null;
    final k = (_t - heartsAt) / heartsFor;
    return k < 0 || k >= 1 ? null : k;
  }

  /// The frame it shows now.
  CritterPose get pose {
    if (_frames) return move!.poseAt(_t) ?? CritterPose.happy;
    if (_t >= length - blinkTime) return CritterPose.blinkHalf;
    if (sipping) return _sipPose;
    if (shy) {
      if (_t < shyStartUntil) return CritterPose.surprised;
      if (_t < shyHideUntil) return CritterPose.hide;
      if (_t < shyPeekUntil) return CritterPose.peek;
      return CritterPose.happy;
    }
    final face = wink ? CritterPose.wink : CritterPose.happy;
    if (!hop) return face;
    if (_t < crouchTime) return CritterPose.crouch;
    return _hopPose(_t - crouchTime, top: face) ?? face;
  }

  CritterPose get _sipPose {
    if (_t < lookFor) return CritterPose.front;
    if (_t < gulpUntil) return CritterPose.gulp;
    if (_t < chewUntil) {
      final i = ((_t - gulpUntil) / chewFrame).floor();
      return i.isEven ? CritterPose.munch : CritterPose.munchDown;
    }
    if (hop) {
      if (_t < hopAt) return CritterPose.crouch;
      if (_hopPose(_t - hopAt, top: CritterPose.yum) case final p?) return p;
    }
    if (_t < yumUntil) return CritterPose.yum;
    return CritterPose.happy;
  }

  /// The hop's frame [t] seconds after it springs up: stretched rising and
  /// falling, its face [top] at the top, squashed landing, then crouched
  /// rising out of it; null once it has.
  CritterPose? _hopPose(double t, {required CritterPose top}) {
    if (t < 0) return null;
    if (t < hopTime) {
      final k = t / hopTime;
      return k < stretchShare || k > 1 - stretchShare
          ? CritterPose.stretch
          : top;
    }
    final landed = t - hopTime;
    if (landed < squashTime) return CritterPose.squash;
    if (landed < squashTime + recoverTime) return CritterPose.crouch;
    return null;
  }

  /// Seconds till it's back on the ground, if it's playing a move that
  /// leaves it ([BallMove.airborne]); 0 if it's on the ground or never
  /// leaves it.
  double get landsIn {
    final m = move;
    if (m == null || !m.airborne || !hop) return 0;
    final down = m.lift.last.$1;
    return _t >= down ? 0 : down - _t;
  }

  void update(double dt) => _t += dt;

  /// The ball's there: a move of frames ([Cheer.strike]) shows its strike
  /// frame now, wherever it was (a frame or two of windup skipped, or of
  /// its strike held back), so its foot or tail is out as the ball leaves.
  void strikeNow() {
    final m = move;
    if (m != null && _frames) _t = m.contactAt;
  }
}
