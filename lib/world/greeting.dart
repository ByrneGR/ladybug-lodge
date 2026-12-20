import 'dart:math' as math;

import 'cheer.dart';
import 'critters.dart';

/// How big a bug's hello is when the player comes back to the jar
/// ([Greeting.sizeFor]): the longer they were away, the bigger.
enum GreetSize {
  /// Back after a little while: it looks up, surprised, and hops once
  /// where it is.
  small,

  /// Back after a good while: it hurries to the front of the moss and hops
  /// for joy twice, hearts floating up.
  big,

  /// Back after hours: it races to the front (a grown bug flies there,
  /// circling in), hops three times higher and higher, spinning round on
  /// the last, and winks.
  huge,
}

/// The bugs greeting the player as they come back to the jar: opened
/// after time away, or back from the background (`TerrariumGame.
/// greetAfter`). It's only ever joy: a bug never sulks, however long it's
/// been. Every bug out of its egg that's free says hello in turn
/// ([stagger]); an egg rocks.
abstract final class Greeting {
  /// Off in tests (`test/flutter_test_config.dart`), which turn it on to
  /// check it.
  static bool enabled = true;

  /// The least time away worth a hello, and from when it's [GreetSize.big]
  /// and [GreetSize.huge].
  static const least = Duration(minutes: 2);
  static const bigFrom = Duration(minutes: 30);
  static const hugeFrom = Duration(hours: 4);

  /// How big a hello [away] is worth, or null for none.
  static GreetSize? sizeFor(Duration away) {
    if (away < least) return null;
    if (away < bigFrom) return GreetSize.small;
    if (away < hugeFrom) return GreetSize.big;
    return GreetSize.huge;
  }

  /// Where it comes to say hello, best first: the front of the moss, just
  /// clear of the tool bar, near the middle (the first free one that's on
  /// screen).
  static const spots = [
    'frontLane',
    'frontLaneWest',
    'frontLaneEast',
    'lowLane',
    'lowLaneWest',
    'lowLaneEast',
  ];

  /// How far up from the screen's bottom its feet must be at a spot, in
  /// logical pixels: clear of the tool bar and the note over it.
  static const bottomKeep = 170.0;

  /// How much quicker than its walk it hurries over.
  static const hurry = 1.8;

  /// How long after the jar shows (or comes back) the first bug notices,
  /// and how long after each other the rest do, in seconds.
  static const startAfter = 0.6, stagger = 0.45;

  /// How long a bug that's busy (eating, bouncing) may take to be free to
  /// say hello before it doesn't, in seconds.
  static const waitMost = 12.0;

  /// What the screen says as the bugs say hello ([names], the first
  /// first), for a hello as big as [size]: nothing for a small one.
  static String? noteFor(List<String> names, GreetSize size) {
    if (size == GreetSize.small || names.isEmpty) return null;
    final who = switch (names.length) {
      1 => names.first,
      2 => '${names[0]} and ${names[1]}',
      _ => 'Everyone',
    };
    final they = names.length == 2 ? 'are' : 'is';
    return size == GreetSize.huge
        ? '$who missed you!'
        : '$who $they happy to see you!';
  }

  /// How long it looks up at you, surprised then curious, before it
  /// hurries over, in seconds; and how long of that it's surprised.
  static const lookFor = 0.7, surprisedFor = 0.3;
}

/// Something a [GreetJoy] did just now, for the scene's haptics and
/// hearts.
enum GreetBeat {
  /// It sprang up off the moss.
  sprang,

  /// It landed a hop.
  landed,

  /// It landed its last hop: the big moment.
  landedLast,
}

/// The joy of a hello, once the bug is where it says it (`Wander.greet`):
/// [hops] hops for joy, each a crouch, a spring stretched taller rising
/// and falling (arms up at the top, its happy face), a squash and a beat
/// beaming between ([gap]); a huge one's last hop spins it round, facing
/// straight out at the top ([spins]); then it beams ([beamFor]), a huge
/// one winking, and half-blinks out of it. With Reduce Motion ([hop]
/// false) it's just its happy face for as long, no lift.
class GreetJoy {
  GreetJoy(this.size, {this.hop = true})
    : heights = switch (size) {
        GreetSize.small => const [6.0],
        GreetSize.big => const [7.0, 9.0],
        GreetSize.huge => const [7.0, 9.0, 12.0],
      };

  final GreetSize size;
  final bool hop;

  /// How high each hop goes, art pixels.
  final List<double> heights;

  int get hops => heights.length;

  /// How long each hop's crouch, air and landing take, then the beat
  /// between hops, in seconds.
  static const crouchTime = 0.12, airTime = 0.5;
  static const squashTime = Cheer.squashTime, recoverTime = Cheer.recoverTime;
  static const gap = 0.12;

  /// How long it beams after its last hop.
  static const beamFor = 0.9;

  /// Whether the last hop spins it round (a huge hello).
  bool get spins => size == GreetSize.huge;

  static const _hopLength = crouchTime + airTime + squashTime + recoverTime;

  /// When hop [i] starts (its crouch).
  double _hopAt(int i) => i * (_hopLength + gap);

  double get _hopsEnd => _hopAt(hops) - gap;

  /// How long it all lasts.
  double get length => _hopsEnd + beamFor;

  double _t = 0;
  double get time => _t;
  bool get done => _t >= length;

  final _beats = <GreetBeat>[];
  int _spun = 0;

  /// What it did since this was last asked (each once).
  List<GreetBeat> takeBeats() {
    final out = [..._beats];
    _beats.clear();
    return out;
  }

  /// How many half turns its spin has turned it since this was last
  /// asked: the bug swaps its facing for each.
  int takeSpins() {
    final out = _spun;
    _spun = 0;
    return out;
  }

  void update(double dt) {
    final before = _t;
    _t += dt;
    for (var i = 0; i < hops; i++) {
      final up = _hopAt(i) + crouchTime, down = up + airTime;
      if (before < up && _t >= up) _beats.add(GreetBeat.sprang);
      if (before < down && _t >= down) {
        _beats.add(i == hops - 1 ? GreetBeat.landedLast : GreetBeat.landed);
      }
      if (hop && spins && i == hops - 1) {
        final half = up + airTime / 2;
        if (before < half && _t >= half) _spun++;
      }
    }
  }

  /// The hop it's in now and how far into it, or null between and after.
  (int, double)? get _inHop {
    for (var i = 0; i < hops; i++) {
      final k = _t - _hopAt(i);
      if (k >= 0 && k < _hopLength) return (i, k);
    }
    return null;
  }

  /// How high it is off the moss, art pixels.
  double get lift {
    if (!hop) return 0;
    final (i, k) = _inHop ?? (-1, 0.0);
    if (i < 0) return 0;
    final air = k - crouchTime;
    if (air < 0 || air >= airTime) return 0;
    return math.sin(math.pi * air / airTime) * heights[i];
  }

  /// The frame it shows now.
  CritterPose get pose {
    if (_t >= length - Cheer.blinkTime) return CritterPose.blinkHalf;
    if (!hop) return CritterPose.happy;
    final face = size == GreetSize.huge && _t >= _hopsEnd
        ? CritterPose.wink
        : CritterPose.happy;
    final (i, k) = _inHop ?? (-1, 0.0);
    if (i < 0) return face;
    if (k < crouchTime) return CritterPose.crouch;
    final air = k - crouchTime;
    if (air < airTime) {
      final s = air / airTime;
      if (spins && i == hops - 1 && s > 0.35 && s < 0.65) {
        return CritterPose.front;
      }
      return s < Cheer.stretchShare || s > 1 - Cheer.stretchShare
          ? CritterPose.stretch
          : CritterPose.happy;
    }
    final landed = air - airTime;
    if (landed < squashTime) return CritterPose.squash;
    return CritterPose.crouch;
  }
}
