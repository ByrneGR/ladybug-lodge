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
  static const rest = Duration(minutes: 2);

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

  /// Moves on [dt] seconds: once it's counted and hidden, seeking starts;
  /// a find plays, then the next round counts (or the game's [won]).
  void update(double dt) {
    if (_phase == SeekPhase.done) return;
    _time += dt;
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
  }
}
