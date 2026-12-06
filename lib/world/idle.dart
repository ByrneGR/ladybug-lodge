import 'dart:math' as math;

import 'critters.dart';

/// One frame of a little move and how long it's held, in seconds.
typedef HeldPose = (CritterPose, double);

/// A critter's idle loop: it mostly rests, and now and then breathes,
/// blinks (sometimes twice), twitches an antenna or smiles to itself (its
/// happy face, [smileEvery]), each at its own unhurried, slightly random
/// pace, so a jar of critters never moves in step. Each is a few frames
/// eased in and out ([breath], [blink], [twitch]; a smile half-blinks into
/// its happy face and out again), every one held at least [minHold] so
/// none is dropped. One thing at a time: whatever comes due while another
/// is showing waits for it.
class IdleAnimation {
  IdleAnimation({math.Random? random}) : _random = random ?? math.Random() {
    _untilBreath = _between(breathEvery) * _random.nextDouble();
    _untilBlink = _between(blinkEvery);
    _untilTwitch = _between(twitchEvery);
    _untilSmile = _between(smileEvery);
  }

  final math.Random _random;

  /// No frame is held shorter than this, in seconds: two frames at 60 Hz,
  /// so nothing runs faster than 30 fps (faster drops frames unevenly).
  static const minHold = 1 / 30;

  /// Seconds between breaths, between blinks and between twitches (a
  /// random time in each range).
  static const breathEvery = (2.2, 3.4);
  static const blinkEvery = (2.5, 6.0);
  static const twitchEvery = (4.0, 9.0);

  /// A breath out: its shell sags, it settles, and back up.
  static const breath = <HeldPose>[
    (CritterPose.breatheHalf, 0.12),
    (CritterPose.breathe, 0.36),
    (CritterPose.breatheHalf, 0.15),
  ];

  /// A blink: half shut, shut, half shut.
  static const blink = <HeldPose>[
    (CritterPose.blinkHalf, 0.05),
    (CritterPose.blink, 0.08),
    (CritterPose.blinkHalf, 0.05),
  ];

  /// A twitch: an antenna flicks out and back.
  static const twitch = <HeldPose>[
    (CritterPose.twitchHalf, 0.06),
    (CritterPose.twitch, 0.18),
    (CritterPose.twitchHalf, 0.08),
  ];

  /// Seconds between smiles (its happy face, all to itself), and how long
  /// each is held: rarer than the rest, so it's a small treat to catch. It
  /// half-blinks into it and out of it for [smileBlink].
  static const smileEvery = (18.0, 45.0);
  static const smileHold = (1.0, 1.6);
  static const smileBlink = 0.06;

  /// How often a blink comes twice, and the pause between the two.
  static const doubleBlinkChance = 0.25;
  static const doubleBlinkGap = 0.16;

  /// How long each move takes, frames and all.
  static double timeOf(List<HeldPose> frames) =>
      frames.fold(0.0, (sum, f) => sum + f.$2);

  /// The frame of [frames] showing [t] seconds in (the last one after).
  static CritterPose frameAt(List<HeldPose> frames, double t) {
    for (final (pose, hold) in frames) {
      if (t < hold) return pose;
      t -= hold;
    }
    return frames.last.$1;
  }

  CritterPose get pose => _pose;
  CritterPose _pose = CritterPose.rest;
  List<HeldPose> _frames = const [];
  int _at = 0;
  double _left = 0;
  late double _untilBreath, _untilBlink, _untilTwitch, _untilSmile;

  double _between((double, double) range) =>
      range.$1 + (range.$2 - range.$1) * _random.nextDouble();

  /// Smiling to itself (the half-blinks into and out of it too).
  bool get smiling => _frames.any((f) => f.$1 == CritterPose.happy);

  /// Moves the loop on by [dt] seconds. Without [smiles] (while it's
  /// making another face, or sleepy at night) a smile that comes due waits.
  void update(double dt, {bool smiles = true}) {
    _untilBreath -= dt;
    _untilBlink -= dt;
    _untilTwitch -= dt;
    _untilSmile -= dt;
    if (_pose != CritterPose.rest) {
      _left -= dt;
      while (_left <= 0) {
        _at++;
        if (_at >= _frames.length) {
          _stop();
          return;
        }
        _left += _frames[_at].$2;
      }
      _pose = _frames[_at].$1;
      return;
    }
    if (_untilBreath <= 0) {
      _play(breath);
      _untilBreath = _between(breathEvery);
    } else if (_untilBlink <= 0) {
      _play(blink);
      _untilBlink = _random.nextDouble() < doubleBlinkChance
          ? timeOf(blink) + doubleBlinkGap
          : _between(blinkEvery);
    } else if (_untilTwitch <= 0) {
      _play(twitch);
      _untilTwitch = _between(twitchEvery);
    } else if (_untilSmile <= 0 && smiles) {
      _play([
        (CritterPose.blinkHalf, smileBlink),
        (CritterPose.happy, _between(smileHold)),
        (CritterPose.blinkHalf, smileBlink),
      ]);
      _untilSmile = _between(smileEvery);
    }
  }

  /// Puts its next smile off a whole [smileEvery] (it just beamed at
  /// something else, so one now would look like a repeat), and stops one
  /// that's showing.
  void putOffSmile() {
    _untilSmile = _between(smileEvery);
    if (smiling) _stop();
  }

  void _play(List<HeldPose> frames) {
    _frames = frames;
    _at = 0;
    _pose = frames.first.$1;
    _left = frames.first.$2;
  }

  void _stop() {
    _pose = CritterPose.rest;
    _frames = const [];
  }
}
