import 'dart:math' as math;

import 'critters.dart';
import 'egg_warmth.dart';

/// What an egg does while it waits to hatch, and its hatching. It rests,
/// and now and then rocks on its spot (left, upright, right, upright:
/// [rock]), more often and twice over once it's [ready]. Tapped before
/// then, it rocks once ([nudge]); tapped when it's ready, it hatches
/// ([hatch]): it shakes ([shake]), cracks ([crackFor]) and bursts
/// ([burstFor]), and then it's [broken]: the critter comes out. While it
/// wants warming ([EggWarmth.wantsWarming]) it [hops] about now and then
/// instead: a few happy little hops on its spot, tipping one way then the
/// other as it goes up ([lift]), as if it's eager to be held.
///
/// With Reduce Motion it doesn't rock or shake; hatching, it still cracks
/// and bursts (still frames).
class EggRock {
  EggRock({math.Random? random}) : _random = random ?? math.Random() {
    _untilRock = _between(restEvery) * _random.nextDouble();
  }

  final math.Random _random;

  /// Its warming by the player's finger ([EggWarmth]): held, it fills a
  /// ring of warmth; enough warmings hatch it.
  final warmth = EggWarmth();

  /// Whether it's ready to hatch: it rocks more often, and a tap hatches
  /// it.
  bool ready = false;

  bool reduceMotion = false;

  /// One rock, a frame each.
  static const rock = [
    CritterPose.wobbleLeft,
    CritterPose.rest,
    CritterPose.wobbleRight,
    CritterPose.rest,
  ];

  /// How long each frame of a [rock] shows, in seconds.
  static const rockFrame = 0.12;

  /// How long it rests between rocks, in seconds (a random time between),
  /// and once it's [ready].
  static const restEvery = (6.0, 14.0);
  static const readyEvery = (1.2, 2.6);

  /// Wanting warming, it hops: [hops] little hops on its spot, each
  /// [hopTime] seconds (a [hopCrouch] share settled on the moss, then up
  /// [hopHeight] art pixels and down, tipped [wobbleLeft] on the first,
  /// [wobbleRight] the next), every [hopEvery] seconds (a random time
  /// between).
  static const hops = 3;
  static const hopTime = 0.36;
  static const hopCrouch = 0.25;
  static const hopHeight = 4.0;
  static const hopEvery = (2.5, 4.5);

  /// Hatching: a quick shake, a frame each [shakeFrame] seconds.
  static const shake = [
    CritterPose.wobbleLeft,
    CritterPose.wobbleRight,
    CritterPose.wobbleLeft,
    CritterPose.wobbleRight,
    CritterPose.wobbleLeft,
    CritterPose.wobbleRight,
  ];
  static const shakeFrame = 0.07;

  /// Then how long it shows its crack, and its cap knocked off, in seconds.
  static const crackFor = 0.6;
  static const burstFor = 0.4;

  List<CritterPose> _frames = const [];
  double _frameTime = 0;
  double _t = 0;
  late double _untilRock;

  /// How far into hatching it is, in seconds; null if it isn't hatching.
  double? _hatch;

  /// Whether it's hatching ([hatch]).
  bool get hatching => _hatch != null;

  /// Whether its hatching has played out: time for the critter to come
  /// out.
  bool get broken {
    final h = _hatch;
    return h != null && h >= _hatchLength;
  }

  double get _shakeLength => reduceMotion ? 0 : shake.length * shakeFrame;
  double get _hatchLength => _shakeLength + crackFor + burstFor;

  /// What it's showing now.
  CritterPose get pose {
    final h = _hatch;
    if (h != null) {
      if (h < _shakeLength) return shake[(h / shakeFrame).floor()];
      return h < _shakeLength + crackFor
          ? CritterPose.crack
          : CritterPose.burst;
    }
    if (_hopPhase case (final i, final p)) {
      if (p < hopCrouch) return CritterPose.rest;
      return i.isEven ? CritterPose.wobbleLeft : CritterPose.wobbleRight;
    }
    if (_frames.isEmpty) return CritterPose.rest;
    final i = (_t / _frameTime).floor();
    return i < _frames.length ? _frames[i] : CritterPose.rest;
  }

  /// How high it is off the moss, in art pixels: up in a hop, else 0.
  double get lift {
    final phase = _hopPhase;
    if (phase == null) return 0;
    final air = (phase.$2 - hopCrouch) / (1 - hopCrouch);
    return air <= 0 ? 0 : hopHeight * math.sin(math.pi * air);
  }

  /// Which hop it's on and how far through it (0 to 1); null if it isn't
  /// hopping.
  (int, double)? get _hopPhase {
    final h = _hop;
    if (h == null || hatching) return null;
    final i = (h / hopTime).floor();
    if (i >= hops) return null;
    return (i, h / hopTime - i);
  }

  /// How far into its hops it is, in seconds; null if it isn't hopping.
  double? _hop;

  /// Tapped before it's ready: it rocks once (unless it's rocking or
  /// hopping, or with Reduce Motion).
  void nudge() {
    if (hatching || reduceMotion || _frames.isNotEmpty || _hop != null) {
      return;
    }
    _play(rock);
  }

  /// Starts hatching. Returns false if it's already hatching.
  bool hatch() {
    if (hatching) return false;
    _frames = const [];
    _hop = null;
    _hatch = 0;
    return true;
  }

  void update(double dt) {
    warmth.update(dt);
    if (_hatch case final h?) {
      _hatch = h + dt;
      return;
    }
    if (_hop case final h?) {
      final next = h + dt;
      _hop = next >= hops * hopTime ? null : next;
      return;
    }
    if (_frames.isNotEmpty) {
      _t += dt;
      if (_t >= _frames.length * _frameTime) _frames = const [];
      return;
    }
    // Held, it doesn't rock by itself: it nestles into the finger.
    if (reduceMotion || warmth.holding) return;
    final chilly = !ready && warmth.wantsWarming;
    // Just come to want warming, it hops soon, not after a long rest.
    if (chilly && !_chilly) {
      _untilRock = math.min(_untilRock, _between(hopEvery) / 2);
    }
    _chilly = chilly;
    _untilRock -= dt;
    if (_untilRock > 0) return;
    if (chilly) {
      _untilRock = _between(hopEvery);
      _hop = 0;
      return;
    }
    _untilRock = _between(ready ? readyEvery : restEvery);
    _play(ready ? [...rock, ...rock] : rock);
  }

  bool _chilly = false;

  /// Whether it's hopping about now ([hops]).
  bool get hopping => _hopPhase != null;

  void _play(List<CritterPose> frames, {double frameTime = rockFrame}) {
    _frames = frames;
    _frameTime = frameTime;
    _t = 0;
  }

  double _between((double, double) range) =>
      range.$1 + (range.$2 - range.$1) * _random.nextDouble();
}
