import 'dart:math' as math;
import 'dart:ui';

/// How a [BuildVisit] goes along one stretch of its way.
enum Gait {
  /// Walking, on the moss.
  walk,

  /// Climbing the ladder beside the planter, its back to us: a rung at
  /// a time, at [BuildVisit.climbShare] of its pace.
  climb,

  /// Walking along the room's floor, to the ladder's foot: scampering
  /// ([BuildVisit.scamper] its pace) on the way out.
  floor,
}

/// What a [BuildVisit] is doing.
enum BuildPhase {
  /// Coming in along its way: up the ladder, over the rim.
  arriving,

  /// At the thing, at work on it (its [WorkLoop]).
  building,

  /// Built: it hops for joy, its tool held up.
  cheering,

  /// Walking back out the way it came.
  leaving,

  /// Gone.
  done,
}

/// One frame of an ant's [WorkLoop] and how long it shows, seconds.
typedef WorkStep = ({String frame, double seconds});

/// What an ant does while it builds, over and over (its manifest's `work`):
/// its [steps], the second of them the [beat] (Burl's mallet landing,
/// Chip's pencil mark); every [blinkEvery] loops its last step shows
/// `blink`, and every [fidgetEvery] loops it shows [fidget] for the whole
/// loop instead (Chip scratching his head), with no beat. Each 0: never.
class WorkLoop {
  const WorkLoop(
    this.steps, {
    this.blinkEvery = 0,
    this.fidget,
    this.fidgetEvery = 0,
  });

  /// Swinging a hammer: up, down on the thing, a beat at rest.
  static const hammer = WorkLoop([
    (frame: 'raise', seconds: 0.24),
    (frame: 'strike', seconds: 0.1),
    (frame: 'rest', seconds: 0.18),
  ]);

  final List<WorkStep> steps;
  final int blinkEvery;
  final String? fidget;
  final int fidgetEvery;

  /// One whole loop, seconds.
  double get time => steps.fold(0.0, (t, s) => t + s.seconds);

  /// How far into a loop its beat comes, seconds.
  double get beat => steps.isEmpty ? 0 : steps.first.seconds;

  /// Whether loop [n] is a fidget.
  bool fidgetsOn(int n) =>
      fidget != null && fidgetEvery > 0 && n % fidgetEvery == fidgetEvery - 1;

  /// The frame [t] seconds into its work.
  String frameAt(double t) {
    final total = time;
    if (total <= 0 || steps.isEmpty) return 'rest';
    final n = (t / total).floor();
    if (fidgetsOn(n)) return fidget!;
    var at = t - n * total;
    for (final (i, s) in steps.indexed) {
      if (at < s.seconds) {
        final last = i == steps.length - 1;
        if (last && blinkEvery > 0 && n % blinkEvery == blinkEvery - 1) {
          return 'blink';
        }
        return s.frame;
      }
      at -= s.seconds;
    }
    return steps.last.frame;
  }

  /// How many beats come between [from] and [to] seconds into its work.
  int beatsBetween(double from, double to) {
    final total = time;
    if (total <= 0 || to <= from) return 0;
    var beats = 0;
    for (var n = (from / total).floor(); n * total + beat < to; n++) {
      final at = n * total + beat;
      if (at >= from && !fidgetsOn(n)) beats++;
    }
    return beats;
  }
}

/// A carpenter ant's visit to build a thing (two come, one each side): it
/// waits [delay] (the second follows the first in), then goes its way to
/// the thing, each stretch at its [Gait] (`gaits`, the stretch from each
/// point of its way to the next; walking if it has none): from where the
/// ladder's trip leaves it (`LadderTrip`), up the ladder a rung ([rung]) at a time
/// with its back to us (`climb1`, `climb2`), over the rim and along the
/// paths, its legs stepping a walk frame every [stride]. There it faces it
/// ([site]) and works its [work] loop until it's told the thing's built
/// ([finish]); then it hops for joy ([cheerFor], [hopHeight]) and goes back
/// out the way it came: down the ladder, back to where it set off, done
/// (the trip takes it from there). Its work starts [workFrom] of a loop in (a half: the pair take
/// turns). With [still] (Reduce Motion) it walks but doesn't work its
/// tool or hop. In art pixels and seconds; [frame] is the manifest frame
/// it shows.
class BuildVisit {
  BuildVisit({
    required List<Offset> way,
    required this.site,
    required this.speed,
    this.gaits = const [],
    this.rung = 9,
    this.stride = 3,
    this.work = WorkLoop.hammer,
    bool there = false,
    this.still = false,
    double delay = 0,
    double workFrom = 0,
  }) : _way = way.isEmpty ? [site] : way,
       _wait = there ? 0 : delay,
       _workFrom = workFrom * work.time {
    if (there) {
      _along = _length(_way);
      _phase = BuildPhase.building;
      _left = site.dx < _way.last.dx;
    } else {
      _left = _way.length > 1 && _way[1].dx < _way.first.dx;
    }
  }

  final List<Offset> _way;

  /// How it goes along each stretch of its way, from each point to the
  /// next (walking past the last).
  final List<Gait> gaits;

  /// Where the thing it's building stands: it faces it.
  final Offset site;

  /// How fast it walks, art pixels a second.
  final double speed;

  /// Whether it's held still (Reduce Motion): no swinging or hopping.
  final bool still;

  /// How far apart the ladder's rungs are, art pixels: it climbs one at a
  /// time, its feet stopping on each.
  final double rung;

  /// Its pace climbing, of its walking pace, and scampering off along the
  /// floor.
  static const climbShare = 0.8;
  static const scamper = 1.7;

  /// How far it walks a walk frame, art pixels: its legs keep pace.
  final double stride;

  /// What it does while it builds.
  final WorkLoop work;

  /// How long it has still to wait before setting off.
  double _wait;

  /// How far into its work it starts, seconds.
  final double _workFrom;

  /// Its hop for joy once it's built: how long it beams and how high the
  /// hop at its start goes.
  static const cheerFor = 1.4;
  static const hopFor = 0.42;
  static const hopHeight = 6.0;

  BuildPhase get phase => _phase;
  BuildPhase _phase = BuildPhase.arriving;

  /// How far along its way it is, art pixels.
  double _along = 0;
  double _clock = 0;
  bool _left = false;

  /// How many beats of its work it has made (its mallet landing, its
  /// pencil marking).
  int get strikes => _strikes;
  int _strikes = 0;

  /// Whether it faces left: on the ladder, toward the planter (the way
  /// the ladder leans), up or down.
  bool get left {
    if (!climbing) return _left;
    final index = _gaitAt(_along).index;
    final a = _way[index], b = _way[index + 1];
    final top = a.dy < b.dy ? a : b, foot = a.dy < b.dy ? b : a;
    return top.dx < foot.dx;
  }

  /// Where its feet are now.
  Offset get at => _pointAt(_along);

  /// How high it is off the ground (hopping for joy).
  double get lift {
    if (_phase != BuildPhase.cheering || still || _clock >= hopFor) return 0;
    return hopHeight * math.sin(math.pi * _clock / hopFor);
  }

  bool get done => _phase == BuildPhase.done;

  /// Whether it's still waiting to set off (not yet in view).
  bool get waiting => _wait > 0;

  /// How much it shows: none till it sets off, or once it's gone.
  double get opacity => _phase == BuildPhase.done || waiting ? 0 : 1;

  /// Whether it's on the ladder.
  bool get climbing => _gaitAt(_along).gait == Gait.climb && _moving;

  bool get _moving =>
      _phase == BuildPhase.arriving || _phase == BuildPhase.leaving;

  /// The row it sorts by: its feet's, but on the ladder just in front of
  /// the ladder's foot (the lower of two climbing in front).
  double get sortY {
    if (!climbing) return at.dy;
    final index = _gaitAt(_along).index;
    final a = _way[index], b = _way[index + 1];
    final foot = math.max(a.dy, b.dy), top = math.min(a.dy, b.dy);
    final down = foot > top ? (at.dy - top) / (foot - top) : 0.0;
    return foot + 0.5 + down * 0.5;
  }

  /// The frame it shows now (its manifest's).
  String get frame => switch (_phase) {
    BuildPhase.arriving || BuildPhase.leaving =>
      climbing ? 'climb${_climbFrame + 1}' : 'walk${_walkFrame + 1}',
    BuildPhase.building => still ? 'rest' : work.frameAt(_clock + _workFrom),
    BuildPhase.cheering => 'happy',
    BuildPhase.done => 'rest',
  };

  int get _walkFrame => (_along / stride).floor() % 4;

  /// Which hand's up: it swaps halfway up each rung.
  int get _climbFrame => (_gaitAt(_along).into / rung).round() % 2;

  /// The stretch of its way [along] is on: its gait, the index of its
  /// first point and how far into it.
  ({Gait gait, int index, double into}) _gaitAt(double along) {
    var left = along;
    for (var i = 1; i < _way.length; i++) {
      final d = (_way[i] - _way[i - 1]).distance;
      if (left < d || i == _way.length - 1) {
        return (gait: _gait(i - 1), index: i - 1, into: left.clamp(0.0, d));
      }
      left -= d;
    }
    return (gait: Gait.walk, index: 0, into: 0);
  }

  Gait _gait(int i) => i < gaits.length ? gaits[i] : Gait.walk;

  /// How fast it goes along [gait], arriving or leaving.
  double _speedOf(Gait gait) => switch (gait) {
    Gait.walk => speed,
    Gait.climb => speed * climbShare,
    Gait.floor => _phase == BuildPhase.leaving ? speed * scamper : speed,
  };

  /// The thing's built: it cheers, then goes.
  void finish() {
    if (_phase == BuildPhase.done || _phase == BuildPhase.leaving) return;
    if (_phase == BuildPhase.cheering) return;
    // Built before it got there: it goes straight back (or never comes).
    if (_phase == BuildPhase.arriving) {
      if (waiting) {
        _phase = BuildPhase.done;
        return;
      }
      _phase = BuildPhase.leaving;
      return;
    }
    _phase = BuildPhase.cheering;
    _clock = 0;
  }

  void update(double dt) {
    switch (_phase) {
      case BuildPhase.arriving:
        if (_wait > 0) {
          _wait -= dt;
          if (_wait > 0) return;
          dt = -_wait;
          _wait = 0;
        }
        _walk(dt, forward: true);
        if (_along >= _length(_way)) {
          _phase = BuildPhase.building;
          _clock = 0;
          _left = site.dx < at.dx;
        }
      case BuildPhase.building:
        final before = _clock + _workFrom;
        _clock += dt;
        if (!still) _strikes += work.beatsBetween(before, _clock + _workFrom);
      case BuildPhase.cheering:
        _clock += dt;
        if (_clock >= cheerFor) _phase = BuildPhase.leaving;
      case BuildPhase.leaving:
        _walk(dt, forward: false);
        if (_along <= 0) _phase = BuildPhase.done;
      case BuildPhase.done:
        break;
    }
  }

  void _walk(double dt, {required bool forward}) {
    final before = at;
    final total = _length(_way);
    final pace = _speedOf(_gaitAt(_along).gait);
    _along = (_along + (forward ? pace : -pace) * dt).clamp(0.0, total);
    final dx = at.dx - before.dx;
    if (dx.abs() > 0.01) _left = dx < 0;
  }

  Offset _pointAt(double along) {
    var left = along;
    for (var i = 1; i < _way.length; i++) {
      final a = _way[i - 1], b = _way[i];
      final d = (b - a).distance;
      if (left <= d && d > 0) {
        // On the ladder it stops on each rung: a pull up, a pause.
        if (_gait(i - 1) == Gait.climb && rung > 0) {
          final n = (left / rung).floor(), f = left / rung - n;
          left = math.min(d, rung * (n + f * f * (3 - 2 * f)));
        }
        return Offset.lerp(a, b, left / d)!;
      }
      left -= d;
    }
    return _way.last;
  }

  static double _length(List<Offset> way) {
    var total = 0.0;
    for (var i = 1; i < way.length; i++) {
      total += (way[i] - way[i - 1]).distance;
    }
    return total;
  }
}
