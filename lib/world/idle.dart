import 'dart:math' as math;

import 'critters.dart';

/// A critter's idle loop: it mostly rests, and now and then breathes,
/// blinks (sometimes twice), twitches an antenna or smiles to itself (its
/// happy face, [smileEvery]), each at its own unhurried, slightly random
/// pace, so a jar of critters never moves in step. One thing at a time:
/// whatever comes due while another is showing waits for it.
class IdleAnimation {
  IdleAnimation({math.Random? random}) : _random = random ?? math.Random() {
    _untilBreath = _between(breathEvery) * _random.nextDouble();
    _untilBlink = _between(blinkEvery);
    _untilTwitch = _between(twitchEvery);
    _untilSmile = _between(smileEvery);
  }

  final math.Random _random;

  /// Seconds between breaths, between blinks and between twitches (a
  /// random time in each range), and how long each is held.
  static const breathEvery = (2.2, 3.4);
  static const breathHold = 0.5;
  static const blinkEvery = (2.5, 6.0);
  static const blinkHold = 0.12;
  static const twitchEvery = (4.0, 9.0);
  static const twitchHold = 0.3;

  /// Seconds between smiles (its happy face, all to itself), and how long
  /// each is held: rarer than the rest, so it's a small treat to catch.
  static const smileEvery = (18.0, 45.0);
  static const smileHold = (1.0, 1.6);

  /// How often a blink comes twice, and the pause between the two.
  static const doubleBlinkChance = 0.25;
  static const doubleBlinkGap = 0.16;

  CritterPose get pose => _pose;
  CritterPose _pose = CritterPose.rest;
  double _left = 0;
  late double _untilBreath, _untilBlink, _untilTwitch, _untilSmile;

  double _between((double, double) range) =>
      range.$1 + (range.$2 - range.$1) * _random.nextDouble();

  /// Moves the loop on by [dt] seconds. Without [smiles] (while it's
  /// making another face, or sleepy at night) a smile that comes due waits.
  void update(double dt, {bool smiles = true}) {
    _untilBreath -= dt;
    _untilBlink -= dt;
    _untilTwitch -= dt;
    _untilSmile -= dt;
    if (_pose != CritterPose.rest) {
      _left -= dt;
      if (_left > 0) return;
      _pose = CritterPose.rest;
      return;
    }
    if (_untilBreath <= 0) {
      _show(CritterPose.breathe, breathHold);
      _untilBreath = _between(breathEvery);
    } else if (_untilBlink <= 0) {
      _show(CritterPose.blink, blinkHold);
      _untilBlink = _random.nextDouble() < doubleBlinkChance
          ? blinkHold + doubleBlinkGap
          : _between(blinkEvery);
    } else if (_untilTwitch <= 0) {
      _show(CritterPose.twitch, twitchHold);
      _untilTwitch = _between(twitchEvery);
    } else if (_untilSmile <= 0 && smiles) {
      _show(CritterPose.happy, _between(smileHold));
      _untilSmile = _between(smileEvery);
    }
  }

  /// Puts its next smile off a whole [smileEvery] (it just beamed at
  /// something else, so one now would look like a repeat), and stops one
  /// that's showing.
  void putOffSmile() {
    _untilSmile = _between(smileEvery);
    if (_pose == CritterPose.happy) _pose = CritterPose.rest;
  }

  void _show(CritterPose pose, double hold) {
    _pose = pose;
    _left = hold;
  }
}
