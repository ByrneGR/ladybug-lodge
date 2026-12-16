import 'dart:math' as math;
import 'dart:ui';

/// Where a carpenter ant is and what it shows while the [LadderTrip] has
/// it: its feet, its frame (its manifest's), which way it faces and the row
/// it sorts by.
typedef AntPose = ({Offset at, String frame, bool left, double sortY});

/// Where a [LadderTrip] is.
enum TripPhase {
  /// Running in from off-screen, the ladder overhead between them.
  carryIn,

  /// Its foot on the floor, Chip walking it up hand over hand while Randy
  /// holds its foot.
  raise,

  /// Tipping it over onto the rim.
  lean,

  /// Up, leaning on the rim: they climb it, build and come back down.
  up,

  /// Tipping it back off the rim.
  leanBack,

  /// Walking it back down.
  lower,

  /// Running off with it toward us.
  carryOut,

  /// Gone.
  gone,
}

/// The carpenter ants bringing their ladder in and taking it away again:
/// they run in from off-screen below, up the floor beside the planter's
/// side ([foot]'s column), with it overhead between them, Randy (ant 0) at
/// its foot end in front and Chip (ant 1) at its top end behind, their
/// backs to us (`climb1` and `climb2` for running steps, their hands on its
/// rails). With its foot over [foot] Randy lets go and steps up to hold it
/// there, and Chip walks it up hand over hand ([raise]) until it stands,
/// then it's tipped over onto the rim ([lean]) and is [up]: from there
/// their build visits take them (Randy climbing from its foot, Chip from
/// where he raised it, [chipFrom]), each a beat apart ([upIn]). Once
/// they're both back down and it's [takeDown], the same backwards: tipped
/// back, walked down, and they run off down the screen with it, toward us
/// this time, beaming (`carry1`, `carry2`).
///
/// All in art pixels and seconds, beside the left side; beside the right
/// if not [left], mirrored across [width]. [frame] is the ladder's frame
/// (`raise0` to `raise9`, `lean`, `up`: `Ladder.frames`), its foot at
/// [anchor]; [hold] is an ant's [AntPose] while the trip has it.
class LadderTrip {
  LadderTrip({
    required this.foot,
    required this.offRow,
    required this.pace,
    required this.left,
    required this.width,
    bool there = false,
  }) : _phase = there ? TripPhase.up : TripPhase.carryIn;

  /// Where its foot stands on the floor, beside the left side.
  final Offset foot;

  /// The row its foot is carried in from and off to: everything of it and
  /// them is off the screen's bottom there.
  final double offRow;

  /// How fast they run with it, art pixels a second.
  final double pace;

  /// Whether it's beside the planter's left side.
  final bool left;

  /// The art's width, to mirror it across for the right side.
  final double width;

  /// Swinging up: from lying level (degrees: carried flat, so it reaches
  /// well down the screen and they walk far enough apart not to cover
  /// each other) to upright, over this
  /// many frames, `Ladder.raises` (`RAISE_FROM`, `RAISES` in
  /// `draw_ladder.py`); [length] from its foot to its top rung.
  static const raiseFrom = 0.0;
  static const raises = 10;
  static const length = 90.0;

  /// Its top rung, leaning on the rim, from its foot.
  static const topFromFoot = Offset(10, -90);

  /// How high Randy holds its foot end over his feet, and how far along it
  /// Chip holds it, carrying (`CARRY` in `draw_carpenter_ants.py`, and a
  /// grip): Chip's hands are [chipHands] over his feet.
  static const randyHolds = 46.0;
  static const chipHands = 62.0;
  static const chipGrip = 0.9;

  /// How far along it Chip's hands end up as it stands: he walks them
  /// down it as it comes up. And how far he's stepped aside by then,
  /// toward the planter (art pixels), so he ends up a step back and to the
  /// side of Randy at its foot rather than right in front of him.
  static const chipGripUp = 0.15;
  static const chipAside = 14.0;

  /// How long the raise and the lean take, seconds, and how much of the
  /// raise Randy takes to step up to its foot.
  static const raiseTime = 0.75;
  static const leanTime = 0.25;
  static const randySteps = 0.35;

  /// How far a running step goes, art pixels: they swap grips each.
  static const stepEvery = 6.0;

  TripPhase get phase => _phase;
  TripPhase _phase;
  double _clock = 0;
  bool _down = false;

  bool get gone => _phase == TripPhase.gone;

  /// Whether it's up, leaning on the rim.
  bool get isUp => _phase == TripPhase.up;

  /// How long from now until it's up and Randy can climb it (0 if it is).
  double get upIn => switch (_phase) {
    TripPhase.carryIn => _carryTime - _clock + raiseTime + leanTime,
    TripPhase.raise => raiseTime - _clock + leanTime,
    TripPhase.lean => leanTime - _clock,
    _ => 0,
  };

  double get _carryTime => (offRow - foot.dy) / pace;

  /// Where Chip stands once it's up, beside the left side: his build visit
  /// starts (and ends) there.
  Offset get chipFrom => _side(_chipAt(1, row: foot.dy));

  /// Where Randy stands once it's up: at its foot.
  Offset get randyFrom => _side(foot);

  /// They're both back down: it comes down and goes (once it's up).
  void takeDown() => _down = true;

  void update(double dt) {
    _clock += dt;
    double? over(double time, TripPhase next) {
      if (_clock < time) return null;
      _clock -= time;
      _phase = next;
      return _clock;
    }

    switch (_phase) {
      case TripPhase.carryIn:
        over(_carryTime, TripPhase.raise);
      case TripPhase.raise:
        over(raiseTime, TripPhase.lean);
      case TripPhase.lean:
        over(leanTime, TripPhase.up);
      case TripPhase.up:
        if (_down) {
          _phase = TripPhase.leanBack;
          _clock = 0;
        }
      case TripPhase.leanBack:
        over(leanTime, TripPhase.lower);
      case TripPhase.lower:
        over(raiseTime, TripPhase.carryOut);
      case TripPhase.carryOut:
        over(_carryTime, TripPhase.gone);
      case TripPhase.gone:
        break;
    }
  }

  /// How far up it's swung, 0 (lying) to 1 (upright), raising or lowering.
  double get _raised => switch (_phase) {
    TripPhase.carryIn || TripPhase.carryOut || TripPhase.gone => 0,
    TripPhase.raise => _ease(_clock / raiseTime),
    TripPhase.lower => _ease(1 - _clock / raiseTime),
    _ => 1,
  };

  static double _ease(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  /// Where its foot is, carried or standing.
  Offset get anchor => _side(Offset(foot.dx, _anchorRow));

  double get _anchorRow => switch (_phase) {
    TripPhase.carryIn =>
      offRow + (foot.dy - offRow) * (_clock / _carryTime).clamp(0.0, 1.0),
    TripPhase.carryOut =>
      foot.dy + (offRow - foot.dy) * (_clock / _carryTime).clamp(0.0, 1.0),
    TripPhase.gone => offRow,
    _ => foot.dy,
  };

  /// The ladder's frame now.
  String get frame {
    final lean = _clock / leanTime;
    return switch (_phase) {
      TripPhase.lean => lean < 0.5 ? 'lean' : 'up',
      TripPhase.up => 'up',
      TripPhase.leanBack => lean < 0.5 ? 'up' : 'lean',
      _ => 'raise${(_raised * (raises - 1)).round()}',
    };
  }

  /// The row it sorts by: carried in and swung up, just in front of
  /// Randy and behind Chip, so it shows over Randy's shoulders and rests on
  /// Chip's (Chip is always the nearer); carried off toward us, just
  /// behind them both, so it doesn't cover their faces; leaning on the
  /// rim, by its top, so an ant stepping off it onto the moss is in front
  /// of it.
  double get sortRow => switch (_phase) {
    TripPhase.carryIn || TripPhase.raise => _randyAt.dy + 0.5,
    TripPhase.carryOut || TripPhase.gone => _anchorRow + randyHolds - 1,
    TripPhase.lean ||
    TripPhase.up ||
    TripPhase.leanBack => foot.dy + topFromFoot.dy - 1,
    _ => foot.dy - 1,
  };

  /// How far down the screen its top rung shows from its foot, swung up
  /// [raised] of the way.
  static double topRow(double raised) {
    final a = (raiseFrom + (90 - raiseFrom) * raised) * math.pi / 180;
    return length * (math.cos(a) - math.sin(a));
  }

  /// Chip's feet, beside the left side, with it swung up [raised] of the
  /// way: under his hands, which go down it as it comes up.
  Offset _chipAt(double raised, {double? row}) {
    final grip = chipGrip + (chipGripUp - chipGrip) * raised;
    return Offset(
      foot.dx + chipAside * _ease(raised),
      (row ?? _anchorRow) + grip * topRow(raised) + chipHands,
    );
  }

  /// Randy's feet, beside the left side.
  Offset get _randyAt => switch (_phase) {
    TripPhase.carryIn ||
    TripPhase.carryOut ||
    TripPhase.gone => Offset(foot.dx, _anchorRow + randyHolds),
    TripPhase.raise => _randyStep(_clock / raiseTime / randySteps),
    TripPhase.lower => _randyStep(
      (raiseTime - _clock) / raiseTime / randySteps,
    ),
    _ => foot,
  };

  Offset _randyStep(double t) =>
      Offset(foot.dx, foot.dy + randyHolds * (1 - _ease(t)));

  /// Ant [i]'s pose while the trip has it: always but while it's up and
  /// the ant's on its build visit (not [waiting] to set off, nor [done]).
  AntPose? hold(int i, {required bool waiting, required bool done}) {
    if (_phase == TripPhase.up && !waiting && !done) return null;
    final at = i == 0 ? _randyAt : _chipAt(_raised);
    final out = _phase == TripPhase.carryOut || _phase == TripPhase.gone;
    final moving = switch (_phase) {
      TripPhase.carryIn || TripPhase.carryOut => true,
      TripPhase.raise || TripPhase.lower => i == 1 || at != foot,
      _ => false,
    };
    final step = moving ? (at.dy / stepEvery).floor() % 2 : 0;
    // Up, Chip lets go and waits his turn, turned to the ladder, rather
    // than holding his hands up on nothing.
    if (i == 1 && _phase == TripPhase.up) {
      return (at: _side(at), frame: 'rest', left: left, sortY: at.dy);
    }
    return (
      at: _side(at),
      frame: out ? 'carry${step + 1}' : 'climb${step + 1}',
      left: false,
      sortY: at.dy,
    );
  }

  Offset _side(Offset p) => left ? p : Offset(width - p.dx, p.dy);
}
