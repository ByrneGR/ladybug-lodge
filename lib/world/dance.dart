import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';

/// A move in a CD's dance (`CdKind.dance`), played beat by beat.
enum DanceMove {
  /// A crouch on each beat, beaming between: bobbing along.
  bob,

  /// Stepping from side to side, a side a beat.
  sway,

  /// A hop on each beat, stretched rising and squashed landing.
  hop,

  /// A half turn each beat with a little hop, facing straight out
  /// mid-turn.
  spin,

  /// A kick on each beat, turning the other way every two.
  kick,

  /// Wiggling on the spot, a wiggle each half beat.
  wiggle,

  /// Stepping one way two beats and back two, its legs walking.
  shuffle,

  /// Striking a pose: up on tiptoe surprised, then a wink, held.
  pose,
}

/// One step of a dance: a move and how many beats it lasts.
typedef DanceStep = ({DanceMove move, int beats});

/// A bug dancing to the boombox: standing at [from] facing [facing], it
/// plays [steps] round and round, a beat every [beat] seconds, joining at
/// [start] seconds into the song and dancing [lag] seconds behind it (a
/// canon's later dancer: it waits that long first), till the song's
/// [length]. Everything it does
/// is worked out from how far into the song it is, so dancers stay on the
/// beat together. With Reduce Motion ([gentle]) it makes the faces but
/// doesn't hop, step aside or turn.
class Dance {
  Dance({
    required this.from,
    required this.facing,
    required this.steps,
    required this.beat,
    required this.length,
    double start = 0,
    this.lag = 0,
    this.gentle = false,
  }) : _time = start;

  /// Where it stands to dance, and the way it faces (toward the boombox).
  final Offset from;
  final Facing facing;

  final List<DanceStep> steps;

  /// A beat, in seconds, and the song's length.
  final double beat, length;

  final bool gentle;

  /// How far behind the song it dances, in seconds.
  final double lag;

  /// How high a hop goes, a spin's little hop, a sway's and a shuffle's
  /// reach to each side, and a wiggle's, in art pixels.
  static const hopHeight = 7.0,
      spinHop = 3.0,
      swayReach = 3.0,
      shuffleReach = 5.0,
      wiggleReach = 1.0,
      poseLift = 2.0;

  double _time;

  /// How far into the song it is, in seconds.
  double get time => _time;

  /// Whether the song's over for it.
  bool get done => _time >= length;

  /// Whether it's waiting for its turn (a canon's later dancer).
  bool get waiting => _time < lag;

  /// Ends it now.
  void stop() => _time = length;

  void update(double dt) => _time = math.min(length, _time + dt);

  int get _routine => steps.fold(0, (sum, s) => sum + s.beats);

  /// The move it's on, which beat of it (from 0) and how far through that
  /// beat (0 to 1); null while it waits.
  ({DanceMove move, int beat, double share, int beats})? get now {
    if (waiting || done) return null;
    final beats = (_time - lag) / beat;
    var into = beats % _routine;
    for (final s in steps) {
      if (into < s.beats) {
        final whole = into.floor();
        return (move: s.move, beat: whole, share: into - whole, beats: s.beats);
      }
      into -= s.beats;
    }
    return null;
  }

  /// Where its feet are.
  Offset get at {
    final n = now;
    if (n == null || gentle) return from;
    final t = n.beat + n.share;
    final dx = switch (n.move) {
      DanceMove.sway => swayReach * math.sin(math.pi * t),
      DanceMove.shuffle => shuffleReach * _triangle(t / 4),
      DanceMove.wiggle => wiggleReach * ((t * 2).floor().isEven ? 1 : -1),
      _ => 0.0,
    };
    return from + Offset(dx.roundToDouble(), 0);
  }

  /// A wave from -1 to 1 and back over a [cycle] of 1.
  static double _triangle(double cycle) {
    final k = cycle % 1;
    return k < 0.5 ? -1 + 4 * k : 3 - 4 * k;
  }

  /// How high its feet are off the ground.
  double get lift {
    final n = now;
    if (n == null || gentle) return 0;
    final p = n.share;
    return switch (n.move) {
      DanceMove.hop when p > 0.15 && p < 0.85 =>
        hopHeight * math.sin(math.pi * (p - 0.15) / 0.7),
      DanceMove.spin => spinHop * math.sin(math.pi * p),
      DanceMove.pose when n.beat < n.beats ~/ 2 => poseLift,
      _ => 0,
    };
  }

  /// The way it faces now: a kick turns the other way every two beats, a
  /// spin each beat halfway through, a shuffle the way it's stepping.
  Facing get facingNow {
    final n = now;
    if (n == null || gentle) return facing;
    return switch (n.move) {
      DanceMove.kick => (n.beat ~/ 2).isOdd ? _other(facing) : facing,
      DanceMove.spin =>
        (n.beat + (n.share >= 0.5 ? 1 : 0)).isOdd ? _other(facing) : facing,
      DanceMove.shuffle =>
        ((n.beat + n.share) / 4 % 1) < 0.5 ? Facing.right : Facing.left,
      _ => facing,
    };
  }

  static Facing _other(Facing f) =>
      f == Facing.left ? Facing.right : Facing.left;

  /// The frame it shows.
  CritterPose get pose {
    final n = now;
    if (n == null) return CritterPose.rest;
    final p = n.share;
    switch (n.move) {
      case DanceMove.bob:
        return p < 0.3 ? CritterPose.crouch : CritterPose.happy;
      case DanceMove.sway:
        return n.beat.isEven ? CritterPose.happy : CritterPose.wink;
      case DanceMove.hop:
        if (gentle) return p < 0.3 ? CritterPose.crouch : CritterPose.happy;
        if (p < 0.15 || p > 0.9) return CritterPose.squash;
        if (p < 0.35 || p > 0.7) return CritterPose.stretch;
        return CritterPose.happy;
      case DanceMove.spin:
        if (gentle) return CritterPose.happy;
        return p > 0.3 && p < 0.7 ? CritterPose.front : CritterPose.happy;
      case DanceMove.kick:
        if (p < 0.3) return CritterPose.kickWindup;
        if (p < 0.6) return CritterPose.kick;
        return CritterPose.kickFollow;
      case DanceMove.wiggle:
        return (p * 2).floor().isEven ? CritterPose.happy : CritterPose.squash;
      case DanceMove.shuffle:
        if (gentle) return CritterPose.happy;
        final frame = ((n.beat + p) * 4).floor() % CritterPose.walk.length;
        return CritterPose.walk[frame];
      case DanceMove.pose:
        return n.beat < n.beats ~/ 2
            ? CritterPose.surprised
            : n.beat == n.beats - 1 && p > 0.6
            ? CritterPose.happy
            : CritterPose.wink;
    }
  }

  /// Whether it's on a beat just now (its first [share] of one), for the
  /// boombox's speakers to pump.
  static bool onBeat(double time, double beat, {double share = 0.18}) =>
      time >= 0 && (time / beat) % 1 < share;
}
