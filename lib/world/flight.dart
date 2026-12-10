import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';
import 'idle.dart';
import 'terrarium_map.dart';
import 'wander.dart';

/// One flight from one spot on the ground to another, the grown bug's
/// showpiece: it opens its shell and unfolds its wings
/// ([CritterPose.liftoff], each held long enough to see: [takeOff]), rises well up into the jar toward the window, takes a
/// sightseeing tour across it and comes down, and lands like a hero: a
/// little way up it hangs a moment and snaps its wings shut ([fold]), drops
/// the last bit ([dropHeight], falling faster as it goes: [dropTime]), and
/// lands squashed in a crouch, rises out of it and winks ([landing]). It
/// stays on its spot through its takeoff and landing beats.
///
/// Where it is has two parts: [at], the point on the ground under it (what
/// it sorts, hazes and casts its shadow by, like a critter walking), and
/// [lift], how high above that it is, in art pixels.
///
/// **Its route.** The ground point flies a smooth curve ([route]) from
/// [from] through a few [sights] to [to]: each sight is in the other half
/// of the jar from the last, sideways and in depth, so the route sweeps
/// across in wide loops and S-curves, forward and back as well as side to
/// side, within [sightArea]. A route shorter than [minRoute] gets another
/// sight. Now and then a long one ([hopRoute]) is a straight hop instead,
/// no sights ([hopChance]). Now and then ([circleChance]) it ends in a
/// slow circle round where it lands ([circles], [circleSize]), spiralling
/// down as it comes in. The whole route bows a little forward or back
/// ([sway]). It eases up to [speed] and slows to a stop ([easeTime]).
///
/// **Its height.** It rises over [riseTime] toward the window, to fly with
/// its feet at a row of the jar ([cruiseRows], about half the open air
/// above the moss; a row, not a height, so it stays as high on screen as it
/// swings forward and back), drifting up and down a little as it goes
/// ([wave]), and comes down over the last [descentTime], with a flutter on
/// top ([bob]). A crossing is never shorter than [minCrossing], so it
/// cruises a while between. Its wings beat at their own pace ([beatRate]),
/// however fast it's going, and its body moves with them: its feet kick
/// now and then ([kicking]) and stretch down for the ground near it
/// ([reaching]), and it weaves a little from side to side ([drift]).
///
/// **Turning.** It faces the way it's going sideways. Where its way turns
/// plainly the other way ([turnShare]), it turns round in the air in a beat
/// ([turnTime], gliding with its wings out, [CritterPose.glide], facing the
/// new way halfway: [turning]), never sooner than [turnGap] after the last.
///
/// It dawdles: about every [dawdleEvery] seconds of crossing it slows to
/// under half pace for a moment, then speeds up to make up the time
/// ([crossingClock]), so it still lands where and when it would have.
///
/// It clears the hills ([hills]): wherever the ground under it passes a
/// hill's front ([Occluder.baseY]), which is where it starts sorting in
/// front of the hill or behind it, it's drawn above that hill's outline,
/// so it never pops in front of a hill it was behind, or behind one it was
/// in front of. Cruising, it's far above every hill; near the ends, where
/// that's near the start it climbs straight up first ([climb]), and near
/// the end it comes in high and settles straight down ([settle]), so
/// landing behind a hill, it drops down behind it.
class Flight {
  Flight({
    required this.from,
    required this.to,
    required Facing facing,
    math.Random? random,
    this.hills = const [],
    this.reach = 22,
    List<Offset>? sights,
    bool? circles,
    this.happy = false,
  }) {
    final r = random ?? math.Random();
    this.circles = circles ?? r.nextDouble() < circleChance;
    this.sights = sights ?? _pickSights(r);
    route = Wander.smooth(_controlPoints(), passes: 3);
    var length = 0.0;
    for (var i = 1; i < route.length; i++) {
      length += (route[i] - route[i - 1]).distance;
    }
    _length = length;
    duration = math.max(minCrossing, _length / speed + easeTime);
    _ease = math.min(0.5, easeTime / duration);
    // Whole dawdles fit the crossing, so its clock ends where it started
    // (shorter than one, it's a single one, scaled down).
    final dawdles = math.max(1, (duration / dawdleEvery).round());
    _dawdlePeriod = duration / dawdles;
    _dawdleDepth = dawdle * math.min(1.0, duration / dawdleEvery);
    cruiseRow = _between(r, cruiseRows);
    _waves = math.max(1, (duration / waveEvery).round());
    _wavePhase = r.nextDouble() * 2 * math.pi;
    _sway = (r.nextDouble() * 2 - 1) * sway;
    _bobPhase = r.nextDouble() * 2 * math.pi;
    _clearHills();
    climbTime = climb > 0 ? math.max(minClimbTime, climb / climbSpeed) : 0;
    settleTime = settle > 0 ? math.max(minClimbTime, settle / climbSpeed) : 0;
    startFacing = _firstFacing(facing);
    turns = _findTurns();
    _weavePhase = r.nextDouble() * 2 * math.pi;
    kicks = [
      for (
        var t = _between(r, kickEvery);
        t < totalTime;
        t += _between(r, kickEvery)
      )
        t,
    ];
  }

  final Offset from, to;

  /// The hills and rocks it must clear (`TerrariumMap.occluders`).
  final List<Occluder> hills;

  /// How far it reaches either side of its feet, in art pixels: the
  /// columns it must be clear of a hill's outline over.
  final double reach;

  /// The ground points its route passes through between [from] and [to]
  /// (none: a straight hop).
  late final List<Offset> sights;

  /// Whether it ends in a slow circle round where it lands.
  late final bool circles;

  /// The ground point's route, from [from] to [to], smoothed.
  late final List<Offset> route;

  /// The row of the jar its feet cruise at (before its [wave]).
  late final double cruiseRow;

  /// Each takeoff frame and how long it's shown, on its spot, before it
  /// lifts off: its wings sliding out from under its shell (held longest,
  /// so it's seen getting ready), then its shell parting a pixel at a time
  /// as they rise ([CritterPose.liftoff]), then a crouch to push off
  /// ([CritterPose.pushOff]) and up.
  static const takeOff = <HeldPose>[
    (CritterPose.liftoff0, 0.2),
    (CritterPose.liftoff1, 0.14),
    (CritterPose.liftoff2, 0.12),
    (CritterPose.liftoff3, 0.08),
    (CritterPose.pushOff, 0.1),
  ];

  /// Coming in to land, [dropHeight] up, it hangs there and snaps its wings
  /// shut, quicker than it opened them (its shell closing over them), then
  /// stretches its legs down for the ground: a beat with its wings shut
  /// before it falls. Its body pops up a touch as they shut ([foldPop]).
  static const fold = <HeldPose>[
    (CritterPose.liftoff3, 0.06),
    (CritterPose.liftoff2, 0.05),
    (CritterPose.liftoff1, 0.05),
    (CritterPose.liftoff0, 0.05),
    (CritterPose.stretch, 0.12),
  ];

  /// Landing from the drop: sinking into a crouch, then squashed, held
  /// (the hero's pose), rising out of it, and a wink.
  static const landing = <HeldPose>[
    (CritterPose.crouch, 0.08),
    (CritterPose.squash, 0.26),
    (CritterPose.crouch, 0.14),
    (CritterPose.wink, 0.5),
  ];

  /// Seconds opening up before lifting off, hanging to fold its wings
  /// before dropping, and landing.
  static final takeOffTime = IdleAnimation.timeOf(takeOff);
  static final foldTime = IdleAnimation.timeOf(fold);
  static final landingTime = IdleAnimation.timeOf(landing);

  /// How far up it hangs to fold its wings, in art pixels (its feet
  /// reaching for the ground below: under [reachLift]), and how far it pops
  /// up as they shut.
  static const dropHeight = 12.0;
  static const foldPop = 1.5;

  /// Seconds falling from [dropHeight] to the ground (its legs stretched
  /// down, [CritterPose.stretch]): faster and faster, then easing off the
  /// last bit so it touches down softly, at half the pace a plain fall
  /// would ([dropAt]).
  static const dropTime = 0.34;

  /// How far it's dropped, 0 to 1, [s] of the way through [dropTime]:
  /// speeding up from the hang, fastest two thirds of the way, then easing
  /// onto its feet.
  static double dropAt(double s) => s * s * (2 - s);

  /// About how often it dawdles crossing, in seconds, and how much: its
  /// pace dips to (1 - [dawdle]) of what it was, then rises as far above.
  static const dawdleEvery = 7.0;
  static const dawdle = 0.6;

  /// Its speed along its route, in art pixels a second (walking is 18),
  /// and the seconds it takes to get up to it, and to slow to a stop.
  static const speed = 44.0;
  static const easeTime = 1.2;

  /// Seconds rising up toward the window at the start of its crossing, and
  /// coming down at the end.
  static const riseTime = 6.0;
  static const descentTime = 6.0;

  /// The shortest crossing, in seconds: rising, a while up high, and
  /// coming down.
  static const minCrossing = riseTime + 3.0 + descentTime;

  /// The rows of the planter its feet cruise at (random each flight): up in
  /// front of the window's sill, above every prop's top (the waterfall's,
  /// the tallest, is at row 146), so it clears them all crossing. Even with
  /// its [wave] and [bob], a 64-pixel-tall bug stays below [ceiling].
  static const cruiseRows = (110.0, 140.0);

  /// The highest row any part of a flier may be drawn: under the glass's
  /// rounded shoulders (`TerrariumArt.glass`), where the jar's air ends.
  static const ceiling = 24.0;

  /// The highest row its feet go, climbing or settling over a tall prop as
  /// well as cruising: its highest cruising row less its [wave] and [bob],
  /// so it stays under [ceiling].
  static const highestRow = 110.0 - wave - bob;

  /// How far its cruising row drifts up and down, in art pixels, and about
  /// how often, in seconds per rise and fall.
  static const wave = 10.0;
  static const waveEvery = 6.0;

  /// Where its sights are picked from: ground points far enough inside the
  /// jar's sides that a flier there, wings and all, stays inside the core
  /// (`TerrariumArt.core`), from the back hills' feet to the front ones'.
  static const sightArea = Rect.fromLTRB(44, 236, 308, 640);

  /// How far each sight is from the last at least, sideways and in depth,
  /// in art pixels, so its route sweeps across the jar.
  static const sweep = 100.0;
  static const depthSweep = 80.0;

  /// The shortest route it flies, in art pixels: shorter, it adds a sight.
  static const minRoute = 300.0;

  /// The share of flights at least [hopRoute] art pixels long that are a
  /// straight hop, high over the jar with no sights.
  static const hopChance = 0.3;
  static const hopRoute = 180.0;

  /// The share of flights with two sights rather than one (when not a hop).
  static const twoSightChance = 0.45;

  /// The share of flights that end in a slow circle round where it lands.
  static const circleChance = 0.35;

  /// The circle round where it lands: its half width and half depth, in art
  /// pixels (squashed to stay inside [sightArea]), and how many times round.
  static const circleSize = Size(36, 14);
  static const circleLaps = 1.0;

  /// How fast it climbs straight up before crossing, or settles straight
  /// down after, to clear a hill, in art pixels a second, and the shortest
  /// time either takes.
  static const climbSpeed = 36.0;
  static const minClimbTime = 0.4;

  /// How far above a hill's outline it stays where it crosses the hill's
  /// front, in art pixels (more than its flutter).
  static const clearance = 4.0;

  /// How far the ground under it may bow forward or back in the jar
  /// between its ends, in art pixels at most (random each flight).
  static const sway = 16.0;

  /// The flutter on its height: how far, in art pixels, and how fast, in
  /// rises a second.
  static const bob = 3.0;
  static const bobRate = 1.7;

  /// Wing beats a second: fast, a ladybug's buzz, as many as it takes to
  /// hold up a bug its size. Too fast to show all six of the beat's frames
  /// (no frame shows for less than `IdleAnimation.minHold`), so each beat
  /// shows three of them ([beatFrames]), 30 frames a second.
  static const beatRate = 10.0;

  /// The beat's frames shown in flight, as indices into [CritterPose.fly]
  /// (and its kick, reach and happy beats): wings up, the end of the
  /// downstroke, then the folded upstroke, so each beat still pushes down
  /// and recovers.
  static const beatFrames = [0, 3, 5];

  /// Its feet in the air: now and then (every [kickEvery] seconds, at
  /// random) they kick for [kickFor] ([CritterPose.flyKick]), and under
  /// [reachLift] art pixels up, just off the ground and coming in to land,
  /// they stretch down for it ([CritterPose.flyReach]).
  static const kickEvery = (0.6, 1.8);
  static const kickFor = 0.3;
  static const reachLift = 18.0;

  /// Its body weaves a little from side to side in the air, drawn only (the
  /// ground under it doesn't): this far either way at most, in art pixels,
  /// and this many times a second, easing in over its first [weaveLift] art
  /// pixels up so it leaves and lands on its spot.
  static const weave = 1.2;
  static const weaveRate = 0.55;
  static const weaveLift = 40.0;

  /// Turning round in the air: it turns once its way sideways is at least
  /// this share of its way (looking [turnAhead] seconds ahead), takes
  /// [turnTime] seconds over it, facing the new way halfway, and never
  /// turns again within [turnGap] seconds of the last.
  static const turnShare = 0.3;
  static const turnAhead = 0.3;
  static const turnTime = 0.3;
  static const turnGap = 1.2;

  /// Seconds crossing (the ground under it moving from [from] to [to]).
  late final double duration;

  /// How high it climbs straight up from [from] before setting off, and
  /// how high over [to] it settles straight down from, in art pixels: 0
  /// unless a hill near that end needs it.
  double climb = 0, settle = 0;

  /// Seconds climbing and settling.
  late final double climbTime, settleTime;

  /// The way it faces as it sets off: the way it's first going sideways,
  /// or the way it already faced if it sets off going up or down the jar.
  late final Facing startFacing;

  /// Where it turns round in the air: each turn's start, in seconds of
  /// crossing, and the way it turns to.
  late final List<(double, Facing)> turns;

  /// When its feet kick, in seconds from setting off ([kickFor] each).
  late final List<double> kicks;

  late final double _weavePhase;
  late final double _length;
  late final double _ease;
  late final int _waves;
  late final double _wavePhase;
  late final double _sway;
  late final double _bobPhase;

  /// The dawdles' period (whole ones fit the crossing) and depth (less on
  /// a crossing shorter than [dawdleEvery]).
  late final double _dawdlePeriod, _dawdleDepth;

  double _t = 0;

  static double _between(math.Random r, (double, double) range) =>
      range.$1 + (range.$2 - range.$1) * r.nextDouble();

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static Offset _inside(Offset p) => Offset(
    p.dx.clamp(sightArea.left, sightArea.right),
    p.dy.clamp(sightArea.top, sightArea.bottom),
  );

  /// Sights for a flight: none (a hop) if it's [hopRoute] long and it
  /// rolls one, else one or two, and more while the route is under
  /// [minRoute].
  List<Offset> _pickSights(math.Random r) {
    final direct = (to - from).distance;
    final out = <Offset>[];
    if (direct >= hopRoute && r.nextDouble() < hopChance) return out;
    final count = r.nextDouble() < twoSightChance ? 2 : 1;
    var last = from;
    for (var i = 0; i < count || _roughLength(out) < minRoute; i++) {
      if (i >= 4) break;
      out.add(_sightFrom(last, r));
      last = out.last;
    }
    return out;
  }

  /// A sight in the other half of [sightArea] from [last], sideways and in
  /// depth, at least [sweep] away sideways and [depthSweep] in depth (as far
  /// as the area allows).
  static Offset _sightFrom(Offset last, math.Random r) {
    const a = sightArea;
    return Offset(
      _across(last.dx, a.left, a.right, sweep, r.nextDouble()),
      _across(last.dy, a.top, a.bottom, depthSweep, r.nextDouble()),
    );
  }

  /// [t] of the way through the other half of [lo] to [hi] from [last], at
  /// least [least] from it.
  static double _across(
    double last,
    double lo,
    double hi,
    double least,
    double t,
  ) {
    final mid = (lo + hi) / 2;
    if (last < mid) {
      return _lerp(math.min(hi, math.max(mid, last + least)), hi, t);
    }
    return _lerp(lo, math.max(lo, math.min(mid, last - least)), t);
  }

  /// The route's length through [sights], before smoothing.
  double _roughLength(List<Offset> sights) {
    final points = [from, ...sights, ...(circles ? _circle(sights) : []), to];
    var d = 0.0;
    for (var i = 1; i < points.length; i++) {
      d += (points[i] - points[i - 1]).distance;
    }
    return d;
  }

  /// The circle round where it lands, coming in from the last sight (or
  /// [from]): round the landing spot (moved inside [sightArea]), starting
  /// on the side it comes from, [circleLaps] times.
  List<Offset> _circle(List<Offset> sights) {
    final c = _inside(to);
    final last = sights.isEmpty ? from : sights.last;
    final d = last - c;
    final start = math.atan2(d.dy / circleSize.height, d.dx / circleSize.width);
    // Round the way that carries on its way sideways.
    final turn = d.dy >= 0 == d.dx >= 0 ? -1 : 1;
    const steps = 12;
    final n = (steps * circleLaps).round();
    return [
      for (var k = 0; k <= n; k++)
        _inside(
          c +
              Offset(
                circleSize.width *
                    math.cos(start + turn * 2 * math.pi * k / steps),
                circleSize.height *
                    math.sin(start + turn * 2 * math.pi * k / steps),
              ),
        ),
    ];
  }

  /// The route's corners before smoothing: it heads inside [sightArea]
  /// first, so it's soon clear of the jar's sides, then through its sights
  /// and circle.
  List<Offset> _controlPoints() {
    final points = <Offset>[from];
    void add(Offset p) {
      if ((p - points.last).distance > 1) points.add(p);
    }

    if (sights.isNotEmpty || circles) add(_inside(from));
    sights.forEach(add);
    if (circles) _circle(sights).forEach(add);
    if (points.last != to) points.add(to);
    return points;
  }

  /// Seconds in the air: climbing, crossing and settling.
  double get airTime => climbTime + duration + settleTime;

  /// Seconds from setting off to having landed.
  double get totalTime =>
      takeOffTime + airTime + foldTime + dropTime + landingTime;

  bool get done => _t >= totalTime;

  double get _air => _t - takeOffTime;

  /// Seconds into the crossing (0 while it climbs, [duration] as it
  /// settles).
  double get _crossing => (_air - climbTime).clamp(0.0, duration);

  /// In the air on its wings (not opening up on the ground, folding them
  /// to drop, or landing).
  bool get airborne => _air > 0 && _air < airTime;

  /// Seconds since it came in to hang [dropHeight] up, before it folds its
  /// wings (negative till then).
  double get _down => _air - airTime;

  /// Hanging to fold its wings, then dropping: in the air, wings shut.
  bool get dropping => _down >= 0 && _down < foldTime + dropTime;

  /// Whether it's on its way down to hang [dropHeight] up, 0 to 1: it
  /// turns on in the middle of the crossing, high up, where the cushion
  /// it adds is far under a pixel.
  double get _late =>
      _smooth((((_air - climbTime) / duration - 0.4) / 0.2).clamp(0.0, 1.0));

  /// [height] on its wings, cushioned to come in to a hang [dropHeight]
  /// up: never lower, about the same high up, and only ever coming down
  /// as [height] comes down, slower and slower as it nears the hang.
  static double _cushioned(double height) =>
      height + dropHeight * math.exp(-height / dropHeight);

  /// Up at its cruising height: crossing, risen and not yet coming down.
  bool get cruising =>
      airborne &&
      _air > climbTime &&
      _air < climbTime + duration &&
      envelope(_crossing / duration) >= 1;

  /// The crossing's clock, warped so it dawdles: [u] seconds into the
  /// crossing, how far along it is in steady seconds. It runs slowest
  /// (1 - depth of the pace) where one dawdle meets the next (and as it
  /// sets off and comes in) and fastest between, always forward, and ends
  /// at [duration] as it started at 0, so the flight lands where and when
  /// it would have.
  double crossingClock(double u) {
    final turn = 2 * math.pi / _dawdlePeriod;
    return u - _dawdleDepth * math.sin(u * turn) / turn;
  }

  /// How far it's crossed, 0 to 1, [u] seconds into the crossing.
  double progressAt(double u) =>
      (crossingClock(u.clamp(0.0, duration)) / duration).clamp(0.0, 1.0);

  /// Seconds into the crossing when it's [s] of the way across (the
  /// inverse of [progressAt]).
  double secondsAt(double s) {
    var lo = 0.0, hi = duration;
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      if (progressAt(mid) < s) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  /// How far it's crossed, 0 to 1 (0 while it climbs, 1 as it settles).
  double get progress => progressAt(_crossing);

  /// Moves on by [dt] seconds.
  void update(double dt) => _t = math.min(totalTime, _t + dt);

  /// The turn it's in the middle of, if any.
  (double, Facing)? get _turn {
    if (!airborne) return null;
    final u = _air - climbTime;
    for (final t in turns) {
      if (u >= t.$1 && u < t.$1 + turnTime) return t;
    }
    return null;
  }

  /// Turning round in the air ([turnTime]).
  bool get turning => _turn != null;

  /// The way it faces now: [startFacing], then the way of each turn it's
  /// past the middle of.
  Facing get facing {
    var f = startFacing;
    final u = _air - climbTime;
    for (final t in turns) {
      if (u < t.$1 + turnTime / 2) break;
      f = t.$2;
    }
    return f;
  }

  /// Whether it's a happy flight: it beats its wings with its happy face
  /// ([CritterPose.flyHappy]) all the way, unless its feet are kicking or
  /// reaching.
  final bool happy;

  /// The frame it shows now.
  CritterPose get pose {
    if (_t < takeOffTime) return IdleAnimation.frameAt(takeOff, _t);
    final down = _down;
    if (down >= 0) {
      if (down < foldTime) return IdleAnimation.frameAt(fold, down);
      if (down < foldTime + dropTime) return CritterPose.stretch;
      return IdleAnimation.frameAt(landing, down - foldTime - dropTime);
    }
    final feet = reaching
        ? CritterPose.flyReach
        : kicking
        ? CritterPose.flyKick
        : happy
        ? CritterPose.flyHappy
        : CritterPose.fly;
    if (turning) return feet[CritterPose.fly.indexOf(CritterPose.glide)];
    final beat = (_air * beatRate * beatFrames.length).floor();
    return feet[beatFrames[beat % beatFrames.length]];
  }

  /// Its feet kicking ([kicks], [kickFor]), unless it's [reaching].
  bool get kicking {
    if (!airborne || reaching) return false;
    final t = _t;
    for (final k in kicks) {
      if (t < k) return false;
      if (t < k + kickFor) return true;
    }
    return false;
  }

  /// Its feet stretched down for the ground: in the air, under
  /// [reachLift].
  bool get reaching => airborne && lift < reachLift;

  /// How far its body is drawn to the side of [at], in art pixels: its
  /// [weave], none on the ground.
  double get drift {
    if (!airborne) return 0;
    final up = (_wingLift / weaveLift).clamp(0.0, 1.0);
    return weave * up * math.sin(2 * math.pi * weaveRate * _air + _weavePhase);
  }

  static double _smooth(double s) => s * s * (3 - 2 * s);

  /// The share of the route covered [s] of the way through the crossing:
  /// easing up to speed over the first [easeTime], steady, then slowing to
  /// a stop over the last.
  double _covered(double s) {
    final a = _ease;
    final double d;
    if (s < a) {
      d = s * s / (2 * a);
    } else if (s <= 1 - a) {
      d = s - a / 2;
    } else {
      d = 1 - a - (1 - s) * (1 - s) / (2 * a);
    }
    return (d / (1 - a)).clamp(0.0, 1.0);
  }

  /// The point on the ground under it, [s] of the way through the crossing.
  Offset groundAt(double s) {
    final e = _covered(s);
    // Bowed forward or back in the jar, most in the middle.
    return Wander.pointAlong(route, _length * e) +
        Offset(0, _sway * 4 * e * (1 - e));
  }

  /// How far up toward its cruising row it is, 0 to 1, [s] of the
  /// crossing's seconds in (steady time: a dawdle slows it along its route,
  /// not up and down): rising over [riseTime], coming down over
  /// [descentTime].
  double envelope(double s) {
    final rise = math.min(0.4, riseTime / duration);
    final fall = math.min(0.45, descentTime / duration);
    if (s < rise) return _smooth(s / rise);
    if (s > 1 - fall) return _smooth((1 - s) / fall);
    return 1;
  }

  /// The row its feet cruise at, [s] of the way through the crossing.
  double cruiseRowAt(double s) =>
      cruiseRow + wave * math.sin(2 * math.pi * _waves * s + _wavePhase);

  /// Its height crossing, [s] of the way, without the flutter: from the
  /// line from [climb] to [settle] up to its cruising row, and back.
  double heightAt(double s) => _heightAt(s, envelope(secondsAt(s) / duration));

  /// [heightAt] where its [envelope] is [e].
  double _heightAt(double s, double e) {
    final base = climb * (1 - s) + settle * s;
    final ground = groundAt(s).dy;
    final cruise = ground - cruiseRowAt(s);
    return math.min(base * (1 - e) + cruise * e, ground - highestRow);
  }

  /// The point on the ground under it, in art pixels.
  Offset get at => groundAt(progress);

  /// How high it is over [at], in art pixels: 0 on the ground, climbing
  /// to [climb], up to its cruising row with a flutter, and settling from
  /// [settle] to hang [dropHeight] up; then a pop as its wings shut, and
  /// the drop.
  double get lift {
    if (dropping) {
      final down = _down;
      if (down < foldTime) {
        // Up and back, coming to a stop: the hang before it falls.
        final pop = math.sin(math.pi * down / foldTime);
        return dropHeight + foldPop * pop * pop;
      }
      return dropHeight * (1 - dropAt((down - foldTime) / dropTime));
    }
    if (!airborne) return 0;
    final late = _late, wing = _wingLift;
    return late == 1
        ? _cushioned(wing)
        : wing + (_cushioned(wing) - wing) * late;
  }

  /// [lift] on its wings, as if it came all the way down on them.
  double get _wingLift {
    final air = _air;
    if (air < climbTime) return climb * _smooth(air / climbTime);
    final settling = air - climbTime - duration;
    if (settling > 0) return settle * (1 - _smooth(settling / settleTime));
    final s = progress;
    final e = envelope(_crossing / duration);
    final flutter = bob * math.sin(2 * math.pi * bobRate * air + _bobPhase) * e;
    return math.max(0, _heightAt(s, e) + flutter);
  }

  /// The way the crossing first goes plainly sideways, or [facing].
  Facing _firstFacing(Facing facing) {
    for (var u = 0.0; u < duration; u += 1 / 30) {
      final want = _wayAt(u);
      if (want != null) return want;
    }
    return facing;
  }

  /// The way it's going sideways [u] seconds into the crossing, or null if
  /// it's going mostly up or down the jar (or barely moving).
  Facing? _wayAt(double u) {
    final here = groundAt(progressAt(u));
    final ahead = groundAt(progressAt(u + turnAhead)) - here;
    if (ahead.distance < 1 || ahead.dx.abs() < turnShare * ahead.distance) {
      return null;
    }
    return ahead.dx > 0 ? Facing.right : Facing.left;
  }

  /// Where along the crossing it turns round: wherever its way ahead is
  /// plainly the other way sideways, centered on that moment, at least
  /// [turnGap] after the last turn ends.
  List<(double, Facing)> _findTurns() {
    final out = <(double, Facing)>[];
    var f = startFacing;
    var free = 0.0;
    for (var u = 0.0; u < duration; u += 1 / 60) {
      final want = _wayAt(u);
      if (want == null || want == f) continue;
      final start = math.max(0.0, u - turnTime / 2);
      if (start < free) continue;
      out.add((start, want));
      f = want;
      free = start + turnTime + turnGap;
    }
    return out;
  }

  /// Raises [climb] and [settle] just enough that wherever the ground under
  /// it crosses a hill's front, it's drawn [clearance] above the hill's
  /// outline in every column it reaches over. A crossing in the first half
  /// is cleared by climbing first, one in the second by settling.
  void _clearHills() {
    const samples = 600;
    final needs = <(double, double)>[];
    var last = groundAt(0);
    for (var i = 1; i <= samples; i++) {
      final s = i / samples;
      final p = groundAt(s);
      for (final h in hills) {
        if ((last.dy < h.baseY) == (p.dy < h.baseY)) continue;
        double? top;
        for (var x = p.dx - reach; x <= p.dx + reach; x++) {
          final t = h.topAt(x);
          if (t != null && (top == null || t < top)) top = t;
        }
        if (top == null) continue;
        // Drawn at p.dy - lift: it must be above the top, by clearance
        // and its flutter.
        final need = p.dy - top + clearance + bob;
        if (need > 0) needs.add((s, need));
      }
      last = p;
    }
    for (var pass = 0; pass < 6; pass++) {
      for (final (s, need) in needs) {
        final short = need - heightAt(s);
        if (short <= 0) continue;
        // How much of the climb (or settle) reaches its height at s.
        final open = 1 - envelope(secondsAt(s) / duration);
        if (s < 0.5) {
          climb += short / math.max(0.05, (1 - s) * open);
        } else {
          settle += short / math.max(0.05, s * open);
        }
      }
    }
    climb = math.min(climb, groundAt(0).dy - highestRow);
    settle = math.min(settle, groundAt(1).dy - highestRow);
  }
}
