import 'dart:math' as math;

import 'critters.dart';

/// A critter's happy little reaction to being tapped: it shows its happy
/// face for [happyFor] seconds, hopping once at the start: it crouches
/// ([crouchTime], [CritterPose.crouch]), springs up in an arc [hopHeight]
/// art pixels high over [hopTime] seconds (v1's wake-up hop's timing),
/// stretched a row taller in the air ([CritterPose.stretch]), squashes as
/// it lands ([squashTime]) and beams, half-blinking out of it at the end
/// ([blinkTime]). Tapped again soon after ([wink]), it winks instead of
/// beaming ([CritterPose.wink]). With Reduce Motion ([hop] false) it's
/// just the face.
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
  Cheer({this.hop = true, this.wink = false})
    : sipping = false,
      length = happyFor,
      hopAt = crouchTime;

  /// Fed nectar: it eats, then hops for joy (if [hop]).
  Cheer.sip({this.hop = true})
    : sipping = true,
      wink = false,
      length = sipFor,
      hopAt = sipHopAt;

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

  /// Whether it hops (not with Reduce Motion).
  final bool hop;

  /// Whether it winks rather than beams (tapped again soon after a cheer).
  final bool wink;

  /// Whether it's eating nectar rather than just hopping for joy.
  final bool sipping;

  /// How long it lasts, in seconds.
  final double length;

  /// When it springs up (after its crouch).
  final double hopAt;

  double _t = 0;

  /// Seconds since it started.
  double get time => _t;

  bool get done => _t >= length;

  /// Whether it's in the air.
  bool get hopping => hop && _t > hopAt && _t < hopAt + hopTime;

  /// How high it is off the ground, in art pixels: a half sine over
  /// [hopTime] after its crouch, then 0.
  double get lift =>
      hopping ? math.sin(math.pi * (_t - hopAt) / hopTime) * hopHeight : 0;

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
    if (_t >= length - blinkTime) return CritterPose.blinkHalf;
    if (sipping) return _sipPose;
    final face = wink ? CritterPose.wink : CritterPose.happy;
    if (!hop) return face;
    if (_t < crouchTime) return CritterPose.crouch;
    if (hopping) return CritterPose.stretch;
    final landed = _t - crouchTime - hopTime;
    if (landed >= 0 && landed < squashTime) return CritterPose.crouch;
    return face;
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
      final landed = _t - hopAt - hopTime;
      if (landed >= 0 && landed < squashTime) return CritterPose.crouch;
    }
    if (_t < yumUntil) return CritterPose.yum;
    return CritterPose.happy;
  }

  void update(double dt) => _t += dt;
}
