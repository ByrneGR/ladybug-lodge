import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';
import 'stats.dart';

/// Where a game of hide and seek is ([HideAndSeek]).
enum SeekPhase {
  /// The player's eyes are covered: the bug counts and hides.
  counting,

  /// The bug is hidden; the player looks for it.
  seeking,

  /// Found: it jumps out, and the next round counts after.
  found,

  /// Over: every round found, or given up.
  done,
}

/// What a tap did while seeking ([HideAndSeek.tap]).
enum SeekTap {
  /// On the bug, or on what it hides behind: found!
  found,

  /// Close to it.
  warm,

  /// Not far off.
  cool,

  /// Nowhere near.
  cold,
}

/// A little giveaway from a hiding bug ([HideAndSeek.takeTells]), each
/// plainer than the last, so it's always found.
enum SeekTell {
  /// What it's behind rustles.
  rustle,

  /// Its antennae twitch up over what hides it.
  antennae,

  /// It giggles: a shake, eyes shut tight.
  giggle,

  /// It peeks out round the side and pops back.
  peek,
}

/// A tell being played by the hiding bug ([SeekTell.antennae],
/// [SeekTell.giggle], [SeekTell.peek]; a rustle is the plant's): the pose
/// it shows and how far aside it's drawn as it goes. [side] is the way it
/// peeks (-1 left, 1 right); [still], with Reduce Motion, it holds its
/// tell's pose without moving.
class TellPlay {
  TellPlay(this.tell, {this.side = 1, this.still = false});

  final SeekTell tell;
  final int side;
  final bool still;

  /// Seconds in.
  double get time => _time;
  double _time = 0;

  /// How long each tell plays, seconds.
  static const lasts = {
    SeekTell.rustle: 0.0,
    SeekTell.antennae: 0.9,
    SeekTell.giggle: 0.9,
    SeekTell.peek: 1.4,
  };

  /// The antennae's beat: up half, up, half, up, half, each held this long.
  static const twitchBeat = 0.15;

  /// The giggle's shake: a pixel either way, this often.
  static const giggleShake = 0.07;

  /// The peek: how far out it leans, how long it takes to lean out and
  /// back, and how long it holds out between.
  static const peekOut = 14.0, peekMove = 0.25;

  bool get done => _time >= lasts[tell]!;

  void update(double dt) => _time += dt;

  /// The frame it shows now.
  CritterPose get pose => switch (tell) {
    SeekTell.antennae when !still => switch ((_time / twitchBeat).floor()) {
      0 || 2 || 4 => CritterPose.twitchHalf,
      _ => CritterPose.twitch,
    },
    SeekTell.antennae => CritterPose.twitch,
    SeekTell.giggle when !still =>
      (_time / giggleShake).floor().isEven
          ? CritterPose.giggle0
          : CritterPose.giggle1,
    SeekTell.giggle => CritterPose.giggle0,
    SeekTell.peek => CritterPose.peek,
    SeekTell.rustle => CritterPose.hide,
  };

  /// How far aside it's drawn now, art pixels.
  double get drift {
    switch (tell) {
      case SeekTell.giggle when !still:
        return (_time / giggleShake).floor().isEven ? 1 : -1;
      case SeekTell.peek:
        if (still) return side * peekOut;
        final end = lasts[SeekTell.peek]!;
        final out = math.min(
          1.0,
          math.min(_time, end - _time).clamp(0.0, peekMove) / peekMove,
        );
        // Eased, so it leans out and settles back softly.
        return side * peekOut * (0.5 - 0.5 * math.cos(math.pi * out));
      default:
        return 0;
    }
  }
}

/// Found, the bug jumps out of hiding ([from]) into the open ([to]): a
/// quick hop, surprised, then it cheers (`Wander.jumpOut`).
class JumpOut {
  JumpOut(this.from, this.to);

  final Offset from, to;

  /// How long the hop takes, and how high it goes at most (art pixels),
  /// and the most it hops along the ground.
  static const lasts = 0.42, height = 10.0, reach = 34.0;

  /// Where it jumps to from [from] toward [node], at most [reach] away.
  static Offset toward(Offset from, Offset node) {
    final d = node - from;
    if (d.distance <= reach) return node;
    return from + d / d.distance * reach;
  }

  double _time = 0;
  bool get done => _time >= lasts;
  void update(double dt) => _time = math.min(lasts, _time + dt);

  double get _k => _time / lasts;

  /// Where its feet are on the ground now: easing out, quick off the mark.
  Offset get at => Offset.lerp(from, to, 1 - (1 - _k) * (1 - _k))!;

  /// How high it is now.
  double get lift => height * math.sin(math.pi * _k);

  /// Stretched in the air, surprised at the start.
  CritterPose get pose =>
      _k < 0.3 ? CritterPose.surprised : CritterPose.stretch;
}

/// A game of hide and seek with a bug (the plan:
/// `docs/hide-and-seek-plan.md`): [rounds] rounds, each the bug counting
/// while the player's eyes are covered ([countFor]), hiding ([hid]), being
/// looked for and found ([tap]). Each round hides it deeper ([bandFor]).
/// Finding it every round fills a block of [stat] if the bug's rested
/// since its last game ([rest]). The game keeps time in real seconds
/// ([update]); where the bug hides is the scene's.
class HideAndSeek {
  HideAndSeek({this.rounds = defaultRounds});

  /// Rounds a game.
  static const defaultRounds = 3;
  final int rounds;

  /// The stat a game fills.
  static const stat = Stat.friends;

  /// How long between games for one to fill a block (a game sooner is
  /// still played, for fun).
  static const rest = Duration(minutes: 30);

  /// How long the player's eyes stay covered while it counts, in seconds.
  static const countFor = 3.0;

  /// How long a find plays before the next round counts, in seconds.
  static const foundFor = 1.6;

  /// The share of the bug to hide each round: low, high. The last band
  /// serves rounds past it.
  static const bands = [(0.60, 0.75), (0.72, 0.86), (0.85, 0.95)];

  /// The band for [round] (from 0).
  static (double, double) bandFor(int round) =>
      bands[round.clamp(0, bands.length - 1)];

  /// How far a tap may land from the bug's middle, in art pixels, to be
  /// [SeekTap.warm], then [SeekTap.cool]; further is [SeekTap.cold].
  static const warmWithin = 40.0, coolWithin = 100.0;

  SeekPhase get phase => _phase;
  SeekPhase _phase = SeekPhase.counting;

  /// The round under way, from 0.
  int get round => _round;
  int _round = 0;

  /// Rounds found so far.
  int get finds => _finds;
  int _finds = 0;

  /// Seconds into the phase.
  double get time => _time;
  double _time = 0;

  /// Whether the bug has hidden this round ([hid]).
  bool get hidden => _hidden;
  bool _hidden = false;

  /// Seconds it's been looked for this round.
  double get seekingFor => _phase == SeekPhase.seeking ? _time : 0;

  /// Whether the player's eyes are covered.
  bool get eyesCovered => _phase == SeekPhase.counting;

  /// The number it's counting, from 3 down to 1, while [eyesCovered].
  int get counting => (countFor - _time).ceil().clamp(1, countFor.ceil());

  /// Whether every round was found.
  bool get won => _phase == SeekPhase.done && _finds >= rounds;

  /// Whether the next [update] starts a new round: it needs hiding.
  bool get wantsHiding => _phase == SeekPhase.counting && !_hidden;

  /// The band of coverage this round wants ([bandFor]).
  (double, double) get band => bandFor(_round);

  /// While your eyes are covered it scurries off to hide: you feel it, a
  /// tick every [scurryEvery] for the first [scurryFor] seconds.
  static const scurryEvery = 0.16, scurryFor = 1.6;

  /// Whether it scurried a step since [before] seconds into the count.
  bool scurriedSince(double before) {
    if (_phase != SeekPhase.counting) return false;
    int steps(double t) => (math.min(t, scurryFor) / scurryEvery).floor();
    return steps(_time) > steps(before);
  }

  /// Seconds into this phase.
  double get phaseTime => _time;

  /// When each tell first comes while it's looked for and how often after,
  /// seconds: a rustle from the start, its antennae after a while, then a
  /// giggle, then a peek. Each later one is plainer.
  static const tells = {
    SeekTell.rustle: (from: 2.0, every: 4.0),
    SeekTell.antennae: (from: 8.0, every: 3.5),
    SeekTell.giggle: (from: 15.0, every: 4.5),
    SeekTell.peek: (from: 25.0, every: 5.0),
  };

  /// The tells due since they were last taken, plainest first ([update]).
  List<SeekTell> takeTells() {
    final out = [..._due]..sort((a, b) => b.index.compareTo(a.index));
    _due.clear();
    return out;
  }

  final _due = <SeekTell>{};

  /// The plainest tell it's giving by now, [seekingFor] in, or null.
  SeekTell? get hint {
    SeekTell? best;
    for (final MapEntry(key: tell, value: t) in tells.entries) {
      if (seekingFor >= t.from) best = tell;
    }
    return best;
  }

  /// Moves on [dt] seconds: once it's counted and hidden, seeking starts;
  /// a find plays, then the next round counts (or the game's [won]).
  /// While it's looked for, each tell comes due as its time passes.
  void update(double dt) {
    if (_phase == SeekPhase.done) return;
    final before = _time;
    _time += dt;
    if (_phase == SeekPhase.seeking) {
      for (final MapEntry(key: tell, value: t) in tells.entries) {
        int count(double s) =>
            s < t.from ? 0 : ((s - t.from) / t.every).floor() + 1;
        if (count(_time) > count(before)) _due.add(tell);
      }
    }
    switch (_phase) {
      case SeekPhase.counting when _time >= countFor && _hidden:
        _set(SeekPhase.seeking);
      case SeekPhase.found when _time >= foundFor:
        if (_finds >= rounds) {
          _set(SeekPhase.done);
        } else {
          _round++;
          _hidden = false;
          _set(SeekPhase.counting);
        }
      default:
    }
  }

  /// The bug has hidden for this round.
  void hid() => _hidden = true;

  /// A tap while seeking: [onIt] if it's on the bug or what it hides
  /// behind, else [distance] art pixels from its middle. Found, the round
  /// ends. Any other phase, null.
  SeekTap? tap({required bool onIt, required double distance}) {
    if (_phase != SeekPhase.seeking) return null;
    if (onIt) {
      _finds++;
      _set(SeekPhase.found);
      return SeekTap.found;
    }
    return distance <= warmWithin
        ? SeekTap.warm
        : distance <= coolWithin
        ? SeekTap.cool
        : SeekTap.cold;
  }

  /// Ends it early (the jar's closed, a tool's taken out).
  void stop() => _set(SeekPhase.done);

  void _set(SeekPhase to) {
    _phase = to;
    _time = 0;
    _due.clear();
  }
}
