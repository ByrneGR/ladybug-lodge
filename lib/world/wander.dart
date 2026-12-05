import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';
import 'flight.dart';
import 'idle.dart';
import 'terrarium_map.dart';

/// A critter's life on the paths: it rests on a node a while (playing its
/// [IdleAnimation]), then walks to another node along the paths
/// ([TerrariumMap.route]), and rests again.
///
/// It walks like something alive rather than a machine: it speeds up as it
/// sets off and slows to a stop ([accel], up to [speed]); it takes the
/// paths' corners in curves ([smooth]); now and then it stops at a node on
/// the way for a moment ([pauseChance]); it only turns round when it's
/// plainly heading the other way ([turnShare]), and then it slows to a
/// stop first and turns in a beat ([turnTime]) before easing off again;
/// and resting or paused, it now and then glances the other way and back
/// ([glanceEvery]). Sometimes, rather than walk, it flies there
/// ([flyChanceFor], a [Flight]): more often the further the paths would
/// take it. Its legs step one walk frame per [stride] it covers,
/// so they slow down and speed up with it and its planted feet stay put on
/// the ground. [at] is where it is, in
/// fractions of an art pixel: it's drawn there to the nearest physical
/// pixel, so it glides.
class Wander {
  Wander({
    required this.map,
    required String node,
    math.Random? random,
    this.reduceMotion = false,
  }) : _random = random ?? math.Random(),
       _node = node,
       _at = map.node(node).at {
    idle = IdleAnimation(random: _random);
    _restLeft = _between(restFor) * _random.nextDouble();
  }

  final TerrariumMap map;
  final math.Random _random;

  /// With Reduce Motion it doesn't fidget while resting or fly; it still
  /// walks.
  bool reduceMotion;

  late final IdleAnimation idle;

  /// How often it flies rather than walks: [flyChance], plus
  /// [flyChancePerPixel] for every art pixel the paths would take it, up
  /// to [maxFlyChance] (see [flyChanceFor]).
  static const flyChance = 0.1;
  static const flyChancePerPixel = 0.004;
  static const maxFlyChance = 0.6;

  /// The chance it flies to a node rather than walking [routeLength] art
  /// pixels along the paths there.
  static double flyChanceFor(double routeLength) =>
      math.min(maxFlyChance, flyChance + flyChancePerPixel * routeLength);

  /// How long it rests on a node between walks (a random time between).
  static const restFor = (6.0, 16.0);

  /// Its walking speed, in art pixels a second, and how quickly it gets
  /// up to it and slows down again, in art pixels a second, a second.
  static const speed = 9.0;
  static const accel = 16.0;

  /// It never creeps slower than this into a stop, so it gets there.
  static const minSpeed = 1.5;

  /// Art pixels covered per walk frame: one, so the feet stay put.
  static const stride = 1.0;

  /// How often it stops at a node on the way, and for how long.
  static const pauseChance = 0.35;
  static const pauseFor = (0.5, 1.4);

  /// It turns round once its way sideways is at least this share of its
  /// way (so a path running mostly up or down the jar doesn't flip it).
  static const turnShare = 0.3;

  /// How long a turn takes, stopped: it faces the new way halfway.
  static const turnTime = 0.24;

  /// How often it glances the other way while resting or paused, and for
  /// how long.
  static const glanceEvery = (3.0, 8.0);
  static const glanceFor = (0.6, 1.4);

  /// Where its feet are, in art pixels (fractions as it walks); flying,
  /// the point on the ground under it.
  Offset get at => _at;
  Offset _at;

  /// How high it is over [at], in art pixels: 0 unless it's flying.
  double get lift => _flight?.lift ?? 0;

  /// Its flight, from taking off to having landed (null on foot).
  Flight? get flight => _flight;
  Flight? _flight;

  bool get flying => _flight != null;

  Facing get facing => _facing;
  Facing _facing = Facing.right;

  /// The node it's resting on, or last left.
  String get node => _node;
  String _node;

  /// Where it's walking or flying to (null at rest).
  String? get goal => _goal;
  String? _goal;

  /// On its way somewhere on foot.
  bool get walking => _goal != null && !flying;

  /// On its way somewhere, walking or flying.
  bool get travelling => _goal != null;

  /// Stopped for a moment on the way.
  bool get pausing => walking && _pauseLeft > 0;

  /// Stopped to turn round.
  bool get turning => _turnLeft > 0;

  /// Looking the other way for a moment.
  bool get glancing => _glancing;

  /// How fast it's going now, in art pixels a second.
  double get velocity => _v;

  /// The frame it shows now.
  CritterPose get pose {
    if (turning) return CritterPose.rest;
    if (_flight case final f?) return f.pose;
    if (walking && !pausing) return CritterPose.walk[_frame];
    return reduceMotion ? CritterPose.rest : idle.pose;
  }

  double _restLeft = 0;
  double _pauseLeft = 0;
  double _turnLeft = 0;
  Facing _turnTo = Facing.right;
  double _glanceLeft = 0;
  bool _glancing = false;
  late double _untilGlance = _between(glanceEvery);

  /// Where along this leg it turns round, and which way, worked out when it
  /// sets off along it (null until then).
  List<(double, Facing)>? _turns;

  /// The stretches of this walk, stop to stop, each a smoothed polyline.
  List<List<Offset>> _legs = const [];
  List<String> _legEnds = const [];
  int _leg = 0;
  double _along = 0;
  double _length = 0;
  double _v = 0;
  double _sinceStep = 0;
  int _frame = 0;

  double _between((double, double) range) =>
      range.$1 + (range.$2 - range.$1) * _random.nextDouble();

  /// Moves on by [dt] seconds.
  void update(double dt) {
    if (_turnLeft > 0) {
      _turnLeft -= dt;
      if (_turnLeft <= turnTime / 2) _facing = _turnTo;
      return;
    }
    if (_flight != null) {
      _fly(dt);
      return;
    }
    if (!walking) {
      _still(dt);
      _restLeft -= dt;
      // Set off only from a still pose, never mid-blink or mid-glance.
      if (_restLeft <= 0 && idle.pose == CritterPose.rest && !glancing) {
        _setOff();
      }
      return;
    }
    if (_pauseLeft > 0) {
      _still(dt);
      _pauseLeft -= dt;
      if (_pauseLeft <= 0) _endGlance();
      return;
    }
    _walk(dt);
  }

  /// Resting or paused: its idle loop, and now and then a glance.
  void _still(double dt) {
    if (reduceMotion) return;
    idle.update(dt);
    if (_glancing) {
      _glanceLeft -= dt;
      if (_glanceLeft <= 0) _endGlance();
      return;
    }
    _untilGlance -= dt;
    if (_untilGlance <= 0) {
      _untilGlance = _between(glanceEvery);
      _glanceLeft = _between(glanceFor);
      _glancing = true;
      _facing = _other(_facing);
    }
  }

  /// Looks back the way it was facing, if it's glancing.
  void _endGlance() {
    if (!_glancing) return;
    _glancing = false;
    _glanceLeft = 0;
    _facing = _other(_facing);
  }

  static Facing _other(Facing f) =>
      f == Facing.right ? Facing.left : Facing.right;

  void _turn(Facing to) {
    _turnTo = to;
    _turnLeft = turnTime;
    _v = 0;
  }

  void _setOff() {
    final others = [
      for (final n in map.nodes)
        if (n.id != _node && map.route(_node, n.id) != null) n.id,
    ];
    if (others.isEmpty) {
      _restLeft = _between(restFor);
      return;
    }
    final goal = others[_random.nextInt(others.length)];
    final route = map.route(_node, goal)!;
    final length = _lengthOf([for (final id in route) map.node(id).at]);
    if (!reduceMotion && _random.nextDouble() < flyChanceFor(length)) {
      flyTo(goal);
    } else {
      walkTo(goal);
    }
  }

  /// Takes off and flies straight to node [goal] (from where it rests),
  /// turning round first if it faces the other way.
  void flyTo(String goal) {
    if (goal == _node) return;
    _endGlance();
    _goal = goal;
    final flight = Flight(
      from: _at,
      to: map.node(goal).at,
      facing: _facing,
      random: _random,
      hills: map.occluders,
    );
    _flight = flight;
    if (flight.facing != _facing) _turn(flight.facing);
  }

  void _fly(double dt) {
    final flight = _flight!;
    flight.update(dt);
    _at = flight.at;
    if (!flight.done) return;
    _flight = null;
    _node = _goal!;
    _goal = null;
    _restLeft = _between(restFor);
  }

  /// Starts walking to node [goal] along the paths (from where it rests).
  void walkTo(String goal, {bool pauses = true}) {
    final route = map.route(_node, goal);
    if (route == null || route.length < 2) return;
    _endGlance();
    // Split the route where it'll stop on the way.
    final legs = <List<String>>[
      [route.first],
    ];
    for (var i = 1; i < route.length; i++) {
      legs.last.add(route[i]);
      final last = i == route.length - 1;
      if (!last && pauses && _random.nextDouble() < pauseChance) {
        legs.add([route[i]]);
      }
    }
    _goal = goal;
    _legs = [
      for (final leg in legs) smooth([for (final id in leg) map.node(id).at]),
    ];
    _legEnds = [for (final leg in legs) leg.last];
    _startLeg(0);
  }

  void _startLeg(int i) {
    _leg = i;
    _along = 0;
    _length = _lengthOf(_legs[i]);
    _v = 0;
    _sinceStep = 0;
    _turns = null;
  }

  /// Where along [path] (of [length]) it turns round, setting off facing
  /// [facing]: wherever its way ahead is plainly the other way sideways.
  static List<(double, Facing)> turnsAlong(
    List<Offset> path,
    double length,
    Facing facing,
  ) {
    final out = <(double, Facing)>[];
    var f = facing;
    for (var d = 0.0; d < length; d += 0.5) {
      final ahead =
          pointAlong(path, math.min(length, d + 1)) - pointAlong(path, d);
      if (ahead.distance == 0 || ahead.dx.abs() < turnShare * ahead.distance) {
        continue;
      }
      final want = ahead.dx > 0 ? Facing.right : Facing.left;
      if (want != f) {
        out.add((d, want));
        f = want;
      }
    }
    return out;
  }

  void _walk(double dt) {
    final legPath = _legs[_leg];
    final turns = _turns ??= turnsAlong(legPath, _length, _facing);
    // It stops at the next turn, or the leg's end.
    final stopAt = turns.isEmpty ? _length : turns.first.$1;
    if (_along >= stopAt && turns.isNotEmpty) {
      _turn(turns.removeAt(0).$2);
      return;
    }
    final left = stopAt - _along;
    // As fast as it can go and still slow down in time to stop.
    final stopping = math.sqrt(2 * accel * math.max(0, left));
    _v = math.max(
      minSpeed,
      math.min(speed, math.min(_v + accel * dt, stopping)),
    );
    final moved = math.min(left, _v * dt);
    _along += moved;
    _sinceStep += moved;
    while (_sinceStep >= stride) {
      _sinceStep -= stride;
      _frame = (_frame + 1) % CritterPose.walk.length;
    }
    _at = pointAlong(legPath, _along);
    if (_along < _length) return;
    _node = _legEnds[_leg];
    _v = 0;
    if (_leg + 1 < _legs.length) {
      _startLeg(_leg + 1);
      _pauseLeft = _between(pauseFor);
      return;
    }
    _goal = null;
    _restLeft = _between(restFor);
  }

  static double _lengthOf(List<Offset> points) {
    var d = 0.0;
    for (var i = 1; i < points.length; i++) {
      d += (points[i] - points[i - 1]).distance;
    }
    return d;
  }

  /// The point [distance] along the polyline [points] (clamped to it).
  static Offset pointAlong(List<Offset> points, double distance) {
    var left = distance;
    for (var i = 1; i < points.length; i++) {
      final seg = points[i] - points[i - 1];
      final len = seg.distance;
      if (left <= len && len > 0) return points[i - 1] + seg * (left / len);
      left -= len;
    }
    return points.last;
  }

  /// [points] with its corners rounded (Chaikin's corner cutting, twice):
  /// it still starts and ends where they do.
  static List<Offset> smooth(List<Offset> points, {int passes = 2}) {
    var p = points;
    for (var k = 0; k < passes && p.length > 2; k++) {
      final out = <Offset>[p.first];
      for (var i = 0; i < p.length - 1; i++) {
        final a = p[i], b = p[i + 1];
        if (i > 0) out.add(a + (b - a) * 0.25);
        if (i < p.length - 2) out.add(a + (b - a) * 0.75);
      }
      out.add(p.last);
      p = out;
    }
    return p;
  }
}
