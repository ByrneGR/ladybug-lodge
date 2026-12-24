import 'dart:math' as math;
import 'dart:ui';

import 'build_story.dart';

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

  /// Over the rim at the ladder's top, as onto a roof: a leg swung up and
  /// over (`over1`), then straddling it, the other pulled after (`over2`),
  /// with a little hop ([BuildVisit.overHop]), at [BuildVisit.overShare]
  /// of its pace. Going back out, the same the other way.
  over,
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

/// One job an ant takes turns at while it builds (its manifest's `jobs`):
/// its [steps], one of them the [beatFrame] (the second step if none is
/// named), done [loops] times in a row before the next job, and the
/// [fidgets] only it has (Chip's saw sticking, his drill stalling), and
/// the frame it blinks with ([blinkFrame], its tool still in hand).
class WorkJob {
  const WorkJob(
    this.steps, {
    this.beatFrame,
    this.loops = 1,
    this.fidgets = const [],
    this.blinkFrame = 'blink',
  });

  final List<WorkStep> steps;
  final String? beatFrame;
  final int loops;
  final List<List<WorkStep>> fidgets;
  final String blinkFrame;

  /// One loop of it, seconds.
  double get time => WorkLoop.timeOf(steps);

  /// The step that's its beat.
  int get beatIndex {
    final named = beatFrame == null
        ? -1
        : steps.indexWhere((s) => s.frame == beatFrame);
    if (named >= 0) return named;
    return steps.length > 1 ? 1 : 0;
  }

  /// How far into a loop its beat comes, seconds.
  double get beat => WorkLoop.timeOf(steps.take(beatIndex).toList());
}

/// What an ant does while it builds, over and over (its manifest's `work`,
/// or its `jobs` in turn: Chip saws a while, then drills a while): each
/// loop one of its job's steps, one of them the beat (Randy's mallet
/// landing, Chip's saw's push); every [blinkEvery] loops its last step
/// shows `blink`; and every [fidgetEvery] loops it plays one of its
/// [fidgets] (or its job's own) instead, in turn, with no beat: a little
/// loop of its own (Randy whacking his thumb, Chip sneezing), as long as it
/// takes. Each 0: never.
class WorkLoop {
  const WorkLoop(
    List<WorkStep> steps, {
    String? beatFrame,
    this.blinkEvery = 0,
    this.fidgets = const [],
    this.fidgetEvery = 0,
  }) : _steps = steps,
       // A named parameter can't be private.
       // ignore: prefer_initializing_formals
       _beatFrame = beatFrame,
       _jobs = null;

  /// Taking turns at [jobs], each its `loops` in a row.
  const WorkLoop.jobs(
    List<WorkJob> jobs, {
    this.blinkEvery = 0,
    this.fidgets = const [],
    this.fidgetEvery = 0,
  }) : _jobs = jobs,
       _steps = const [],
       _beatFrame = null;

  /// Swinging a hammer: up, down on the thing, a beat at rest.
  static const hammer = WorkLoop([
    (frame: 'raise', seconds: 0.24),
    (frame: 'strike', seconds: 0.1),
    (frame: 'rest', seconds: 0.18),
  ]);

  final List<WorkStep> _steps;
  final String? _beatFrame;
  final List<WorkJob>? _jobs;
  final int blinkEvery;
  final List<List<WorkStep>> fidgets;
  final int fidgetEvery;

  /// Its jobs, in the order it takes them (one, if it has only its work).
  List<WorkJob> get jobs => _jobs ?? [WorkJob(_steps, beatFrame: _beatFrame)];

  /// Its first job's steps.
  List<WorkStep> get steps => jobs.isEmpty ? const [] : jobs.first.steps;

  /// Its first job's beat frame.
  String? get beatFrame => jobs.isEmpty ? null : jobs.first.beatFrame;

  /// How long [steps] take, seconds.
  static double timeOf(List<WorkStep> steps) =>
      steps.fold(0.0, (t, s) => t + s.seconds);

  /// One whole loop of its first job, seconds.
  double get time => jobs.isEmpty ? 0 : jobs.first.time;

  /// The step of its first job that's its beat.
  int get beatIndex => jobs.isEmpty ? 0 : jobs.first.beatIndex;

  /// How far into a loop of its first job its beat comes, seconds.
  double get beat => jobs.isEmpty ? 0 : jobs.first.beat;

  /// Every frame it shows at work, fidgets and blinks included.
  Set<String> get frames => {
    for (final j in jobs) ...[
      for (final s in j.steps) s.frame,
      for (final f in j.fidgets)
        for (final s in f) s.frame,
      if (blinkEvery > 0) j.blinkFrame,
    ],
    for (final f in fidgets)
      for (final s in f) s.frame,
  };

  int get _jobLoops => jobs.fold(0, (n, j) => n + j.loops.clamp(1, 1 << 20));

  /// The job loop [n] is in.
  WorkJob _jobOn(int n) {
    final js = jobs;
    if (js.length == 1) return js.first;
    var m = n % _jobLoops;
    for (final j in js) {
      final l = j.loops.clamp(1, 1 << 20);
      if (m < l) return j;
      m -= l;
    }
    return js.last;
  }

  /// The fidget loop [n] plays, if it's one.
  List<WorkStep>? fidgetOn(int n) {
    if (fidgetEvery <= 0 || jobs.isEmpty) return null;
    if (n % fidgetEvery != fidgetEvery - 1) return null;
    final pool = [...fidgets, ..._jobOn(n).fidgets];
    if (pool.isEmpty) return null;
    return pool[(n ~/ fidgetEvery) % pool.length];
  }

  /// Whether loop [n] is a fidget.
  bool fidgetsOn(int n) => fidgetOn(n) != null;

  /// How long loop [n] takes.
  double _timeOf(int n) {
    final f = fidgetOn(n);
    return f == null ? _jobOn(n).time : timeOf(f);
  }

  /// How many loops make up its whole pattern of jobs, blinks and fidgets.
  int get _period {
    int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
    int lcm(int a, int b) => a * b ~/ gcd(a, b);
    var p = _jobLoops.clamp(1, 1 << 20);
    if (blinkEvery > 0) p = lcm(p, blinkEvery);
    if (fidgetEvery > 0) {
      for (final j in jobs) {
        final n = fidgets.length + j.fidgets.length;
        if (n > 0) p = lcm(p, fidgetEvery * n);
      }
    }
    return p;
  }

  double get _periodTime {
    var t = 0.0;
    for (var n = 0; n < _period; n++) {
      t += _timeOf(n);
    }
    return t;
  }

  /// Which loop [t] seconds in is in, when it started and how long it is.
  ({int n, double start}) _loopAt(double t) {
    final whole = _periodTime;
    final cycles = (t / whole).floor();
    var start = cycles * whole;
    var n = cycles * _period;
    while (true) {
      final d = _timeOf(n);
      if (t < start + d || d <= 0) return (n: n, start: start);
      start += d;
      n++;
    }
  }

  /// The frame [t] seconds into its work.
  String frameAt(double t) {
    if (time <= 0 || steps.isEmpty) return 'rest';
    final (:n, :start) = _loopAt(t);
    final fidget = fidgetOn(n);
    var at = t - start;
    final job = _jobOn(n);
    final list = fidget ?? job.steps;
    for (final (i, s) in list.indexed) {
      if (at < s.seconds) {
        final last = i == list.length - 1;
        if (fidget == null &&
            last &&
            blinkEvery > 0 &&
            n % blinkEvery == blinkEvery - 1) {
          return job.blinkFrame;
        }
        return s.frame;
      }
      at -= s.seconds;
    }
    return list.last.frame;
  }

  /// How many beats come between [from] and [to] seconds into its work.
  int beatsBetween(double from, double to) {
    if (time <= 0 || to <= from) return 0;
    var (:n, :start) = _loopAt(from);
    var beats = 0;
    while (start + _jobOn(n).beat < to) {
      final at = start + _jobOn(n).beat;
      if (at >= from && !fidgetsOn(n)) beats++;
      start += _timeOf(n);
      n++;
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
/// ([finish]), or, if the thing has a story, does whatever the story has
/// it doing ([acting], set each frame by the game: `BuildStory`); then it
/// cheers where it stands ([cheerFor], its [cheer], hopping [hopHeight]
/// if it [hop]s) and goes back out the way it came: back to its way's end
/// if the story took it elsewhere (round the thing's [water], if it has some), down the ladder, back to where it set
/// off, done (the trip takes it from there). Its work starts [workFrom] of a loop in (a half: the pair take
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
    this.cheer = defaultCheer,
    this.hop = true,
    this.water,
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

  /// Its pace climbing, of its walking pace, stepping over the rim, and
  /// scampering off along the floor.
  static const climbShare = 1.0;
  static const overShare = 0.6;
  static const scamper = 1.5;

  /// How high it hops stepping over the rim, art pixels.
  static const overHop = 3.0;

  /// How high it skips with each step walking the moss, art pixels: a
  /// jaunty, grinning walk to the job and back.
  static const skipHeight = 2.0;

  /// How far it walks a walk frame, art pixels: its legs keep pace.
  final double stride;

  /// What it does while it builds.
  final WorkLoop work;

  /// What it does once it's built, frame by frame over [cheerFor] (it
  /// holds the last): its manifest's `cheer`.
  final List<WorkStep> cheer;
  static const defaultCheer = [(frame: 'happy', seconds: cheerFor)];

  /// Whether it hops for joy as it cheers.
  final bool hop;

  /// The water in the thing once it's built (a waterfall's pool), if any:
  /// it goes round the front of it leaving.
  final Rect? water;

  /// What the thing's story has it doing now, from the thing's foot
  /// ([site]), used while it's building (the game sets it each frame,
  /// on its way too, so it's in it the frame it gets there); none, it
  /// works its [work] loop at its way's end.
  StoryPose? acting;

  /// Where it stands cheering, and walks back from to its way's end
  /// leaving, when the story left it somewhere else; null once it's
  /// back on its way.
  Offset? _off;

  /// The points it walks by, from there, to where it's back on its way.
  final List<Offset> _back = [];

  /// How far it's walked back to its way, for its legs.
  double _offWalked = 0;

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
    if (_acting case final a?) return a.left;
    if (!climbing) return _left;
    final index = _gaitAt(_along).index;
    final a = _way[index], b = _way[index + 1];
    final top = a.dy < b.dy ? a : b, foot = a.dy < b.dy ? b : a;
    return top.dx < foot.dx;
  }

  /// Where its feet are now.
  Offset get at {
    if (_acting case final a?) return site + a.at;
    return _off ?? _pointAt(_along);
  }

  /// What the story has it doing, if it's building by one.
  StoryPose? get _acting => _phase == BuildPhase.building ? acting : null;

  /// How long it takes to get from the start of its way to its end, not
  /// counting its wait, seconds.
  double get travelTime {
    var t = 0.0;
    for (var i = 1; i < _way.length; i++) {
      final pace = switch (_gait(i - 1)) {
        Gait.walk || Gait.floor => speed,
        Gait.climb => speed * climbShare,
        Gait.over => speed * overShare,
      };
      t += (_way[i] - _way[i - 1]).distance / pace;
    }
    return t;
  }

  /// How high it is off the ground (hopping for joy, or over the rim).
  double get lift {
    if (_acting case final a?) return still ? 0 : a.lift;
    final over = _overAt;
    if (over != null) return still ? 0 : overHop * math.sin(math.pi * over);
    if (_skipping) {
      return skipHeight * math.sin(math.pi * _along / (stride * 2)).abs();
    }
    if (_phase != BuildPhase.cheering || still || !hop || _clock >= hopFor) {
      return 0;
    }
    return hopHeight * math.sin(math.pi * _clock / hopFor);
  }

  /// Whether it's skipping along the moss, coming or going.
  bool get _skipping =>
      !still && _moving && _gaitAt(_along).gait == Gait.walk && !overRim;

  bool get done => _phase == BuildPhase.done;

  /// Whether it's at the thing, building.
  bool get building => _phase == BuildPhase.building;

  /// Whether it's still waiting to set off (not yet in view).
  bool get waiting => _wait > 0;

  /// How much it shows: none till it sets off, or once it's gone.
  double get opacity => _phase == BuildPhase.done || waiting ? 0 : 1;

  /// Whether it's on the ladder.
  bool get climbing => _gaitAt(_along).gait == Gait.climb && _moving;

  /// Whether it's stepping over the rim.
  bool get overRim => _overAt != null;

  /// How far over the rim it is, 0 to 1, stepping over it; null if not.
  double? get _overAt {
    if (!_moving) return null;
    final (:gait, :index, :into) = _gaitAt(_along);
    if (gait != Gait.over) return null;
    final d = (_way[index + 1] - _way[index]).distance;
    return d > 0 ? into / d : 0;
  }

  bool get _moving =>
      (_phase == BuildPhase.arriving || _phase == BuildPhase.leaving) &&
      _off == null;

  /// The row it sorts by: its feet's, but on the ladder just in front of
  /// the ladder's foot (the lower of two climbing in front).
  double get sortY {
    if (_acting != null) return at.dy + 0.5;
    if (overRim) return at.dy + 0.5;
    if (!climbing) return at.dy;
    final index = _gaitAt(_along).index;
    final a = _way[index], b = _way[index + 1];
    final foot = math.max(a.dy, b.dy), top = math.min(a.dy, b.dy);
    final down = foot > top ? (at.dy - top) / (foot - top) : 0.0;
    return foot + 0.5 + down * 0.5;
  }

  /// The frame it shows now (its manifest's).
  String get frame => switch (_phase) {
    BuildPhase.leaving when _off != null => _walkFrameAt(_offWalked),
    BuildPhase.building when _acting != null => _acting!.frame,
    BuildPhase.arriving || BuildPhase.leaving =>
      climbing
          ? 'climb${_climbFrame + 1}'
          : overRim
          ? _overFrame
          : _walkFrameAt(_along),
    BuildPhase.building => still ? 'rest' : work.frameAt(_clock + _workFrom),
    BuildPhase.cheering => still ? 'happy' : _cheerFrame,
    BuildPhase.done => 'rest',
  };

  String get _cheerFrame {
    var at = _clock;
    for (final s in cheer) {
      if (at < s.seconds) return s.frame;
      at -= s.seconds;
    }
    return cheer.isEmpty ? 'happy' : cheer.last.frame;
  }

  /// Over the rim: the leg up and over, then straddling it; going back
  /// out, the same from the moss's side (it faces the other way).
  String get _overFrame {
    final t = _overAt ?? 0;
    final from = _phase == BuildPhase.leaving ? 1 - t : t;
    return from < 0.5 ? 'over1' : 'over2';
  }

  /// Its walk [walked] along: a step every [stride], the passing step
  /// (`walk1b`) halfway to the next.
  String _walkFrameAt(double walked) {
    final half = (walked * 2 / stride).floor();
    return 'walk${half ~/ 2 % 4 + 1}${half.isOdd ? 'b' : ''}';
  }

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
    Gait.over => speed * overShare,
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
    // Cheering where the story left it, then back to its way from there.
    final here = at;
    if (_acting case final a?) _left = a.left;
    final joins = _joinsAt;
    if ((here - _way[joins]).distance > 0.5) {
      _off = here;
      _offWalked = 0;
      _back
        ..clear()
        ..addAll(_roundWater(here, _way[joins]));
      _along = _length(_way.sublist(0, joins + 1));
    }
    _phase = BuildPhase.cheering;
    _clock = 0;
  }

  /// Which point of its way it goes back to leaving: its end, or, with
  /// water lying across it now, the last before that.
  int get _joinsAt {
    final first = math.min(gaits.length, _way.length - 1);
    for (var i = first; i < _way.length - 1; i++) {
      if (_wet(_way[i], _way[i + 1])) return i;
    }
    return _way.length - 1;
  }

  /// Whether going straight from [a] to [b] crosses the [water].
  bool _wet(Offset a, Offset b) {
    final water = this.water;
    if (water == null) return false;
    final steps = math.max(1, (b - a).distance.ceil());
    return [for (var i = 0; i <= steps; i++) Offset.lerp(a, b, i / steps)!]
        .any(water.contains);
  }

  /// The points to walk by from [from] to [to]: straight there, or round
  /// the front of the [water] if that's in between.
  List<Offset> _roundWater(Offset from, Offset to) {
    if (!_wet(from, to)) return [to];
    final water = this.water!;
    Offset corner(Offset near) => Offset(
      near.dx < water.center.dx
          ? math.min(near.dx, water.left)
          : math.max(near.dx, water.right),
      water.bottom,
    );
    final first = corner(from), second = Offset(to.dx, water.bottom);
    if (to.dy >= water.bottom) return [first, to];
    return [first, if (!_wet(second, to)) second else corner(to), to];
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
        if (_off case final from?) {
          // Back to its way first, a walk.
          final to = _back.first;
          final d = (to - from).distance;
          final step = speed * dt;
          _offWalked += math.min(step, d);
          if (d > 0.01) _left = to.dx < from.dx;
          if (step >= d) {
            _back.removeAt(0);
            _off = _back.isEmpty ? null : to;
            if (_off == null) _walk(dt - d / speed, forward: false);
          } else {
            _off = from + (to - from) * (step / d);
          }
          return;
        }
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
