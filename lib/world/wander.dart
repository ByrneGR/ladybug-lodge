import 'dart:math' as math;
import 'dart:ui';

import 'cheer.dart';
import 'critters.dart';
import 'flight.dart';
import 'hop_flutter.dart';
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
/// ([flyChanceFor], a [Flight]: up toward the window and on a sightseeing
/// tour across the jar first, turning round in the air as it goes): more
/// often the further the paths would take it. Its legs step one walk
/// frame per [stride] it covers, so they slow down and speed up with it
/// and its planted feet stay put on the ground. [at] is where it is, in
/// fractions of an art pixel: it's drawn there to the nearest physical
/// pixel, so it glides.
///
/// It has little habits, each at its own random pace and never two at
/// once: now and then it walks over to see a plant ([visitEvery]: to the
/// path node nearest one of [plants]) and stands beside it looking at it
/// with its curious face ([visitFor]); resting, it glances up toward the
/// window ([windowGlanceEvery], at [windowX]); and its idle loop has it
/// smile to itself ([IdleAnimation.smileEvery]). At [night] it's sleepy at
/// rest, and doesn't glance about. Tapped, it [cheer]s: stops, turns to
/// your finger, hops and beams ([Cheer]), then carries on.
class Wander {
  Wander({
    required this.map,
    required String node,
    math.Random? random,
    this.reduceMotion = false,
    this.plants = const [],
    this.windowX,
    this.canFly = true,
    this.canFlutter = false,
  }) : _random = random ?? math.Random(),
       _node = node,
       _at = map.node(node).at {
    idle = IdleAnimation(random: _random);
    _restLeft = _between(restFor) * _random.nextDouble();
    _untilVisit = _between(visitEvery);
    _untilWindow = _between(windowGlanceEvery);
    _untilFlutter = _between(flutterEvery);
  }

  final TerrariumMap map;
  final math.Random _random;

  /// With Reduce Motion it doesn't fidget while resting or fly; it still
  /// walks.
  bool reduceMotion;

  /// Whether it can fly at all (its stage has wings for it,
  /// `CritterStage.flies`): if not, it always walks.
  final bool canFly;

  /// Whether it tries its soft wings now and then while resting, a hop and
  /// a buzz on its spot ([HopFlutter], `CritterStage.flutters`).
  final bool canFlutter;

  late final IdleAnimation idle;

  /// Where the plants in the jar stand (their drawn feet), for its visits.
  List<Offset> plants;

  /// The middle of the window, sideways, in art pixels: where it glances
  /// up to (null: it doesn't).
  double? windowX;

  /// Night: resting, it's sleepy ([CritterPose.sleepy]) and doesn't glance
  /// about or smile.
  bool night = false;

  /// Seconds between visits to a plant (from when it sets off on the last
  /// one), and how long it stands looking at the plant.
  static const visitEvery = (35.0, 80.0);
  static const visitFor = (3.0, 5.0);

  /// Seconds between glances up toward the window while resting, and how
  /// long each lasts.
  static const windowGlanceEvery = (14.0, 32.0);
  static const windowGlanceFor = (1.4, 2.4);

  /// Seconds resting between tries at its soft wings, if it [canFlutter].
  static const flutterEvery = (14.0, 35.0);

  /// How often it flies rather than walks: [flyChance], plus
  /// [flyChancePerPixel] for every art pixel the paths would take it, up
  /// to [maxFlyChance] (see [flyChanceFor]).
  /// Flying is the grown bug's showpiece, so it's common, but it still
  /// walks plenty (and always walks to see a plant).
  static const flyChance = 0.2;
  static const flyChancePerPixel = 0.005;
  static const maxFlyChance = 0.65;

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

  /// How high it is over [at], in art pixels: 0 unless it's flying or
  /// hopping for joy.
  double get lift => _flight?.lift ?? _flutter?.lift ?? _cheer?.lift ?? 0;

  /// How far it's drawn to the side of [at], in art pixels: its weave in
  /// the air ([Flight.drift]), else 0.
  double get drift => _flight?.drift ?? 0;

  /// Its try at its soft wings, while it lasts ([canFlutter]).
  HopFlutter? get fluttering => _flutter;
  HopFlutter? _flutter;
  late double _untilFlutter;

  /// Its happy reaction to a tap, while it lasts ([cheer]).
  Cheer? get cheering => _cheer;
  Cheer? _cheer;

  /// The way it faced when tapped: walking, it turns back to it after.
  Facing _cheerFrom = Facing.right;

  /// The plant it's on its way to see, or looking at.
  Offset? get visiting => _visit;
  Offset? _visit;

  /// Standing beside a plant, looking at it.
  bool get lookingAtPlant => _visitLeft > 0;
  double _visitLeft = 0;
  late double _untilVisit;

  /// Glancing up toward the window.
  bool get lookingAtWindow => _glancing && _glanceUp;
  bool _glanceUp = false;

  /// Whether the glance turned it round (so it turns back after).
  bool _glanceTurned = false;
  late double _untilWindow;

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

  /// Stopped to turn round (on the ground: in the air, see
  /// [Flight.turning]).
  bool get turning => _turnLeft > 0;

  /// Looking the other way for a moment.
  bool get glancing => _glancing;

  /// How fast it's going now, in art pixels a second.
  double get velocity => _v;

  /// The frame it shows now.
  CritterPose get pose {
    if (_cheer != null) return CritterPose.happy;
    if (_flutter case final f?) return f.pose;
    if (turning) return CritterPose.rest;
    if (_flight case final f?) return f.pose;
    if (walking && !pausing) return CritterPose.walk[_frame];
    if (lookingAtPlant || lookingAtWindow) {
      return _blinkOr(CritterPose.curious);
    }
    if (night && !travelling) return _blinkOr(CritterPose.sleepy);
    return reduceMotion ? CritterPose.rest : idle.pose;
  }

  /// [face], or a blink if its idle loop is blinking.
  CritterPose _blinkOr(CritterPose face) =>
      !reduceMotion && idle.pose == CritterPose.blink
      ? CritterPose.blink
      : face;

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
    _untilVisit -= dt;
    if (_turnLeft > 0) {
      _turnLeft -= dt;
      if (_turnLeft <= turnTime / 2) _facing = _turnTo;
      return;
    }
    if (_cheer case final cheer?) {
      cheer.update(dt);
      if (cheer.done) {
        _cheer = null;
        // Back to what it was doing: walking, it faces its way again.
        if (walking && _facing != _cheerFrom) _turn(_cheerFrom);
      }
      return;
    }
    if (_flutter case final flutter?) {
      flutter.update(dt);
      if (flutter.done) _flutter = null;
      return;
    }
    if (_flight != null) {
      _fly(dt);
      return;
    }
    if (_visitLeft > 0) {
      if (!reduceMotion) idle.update(dt, smiles: false);
      _visitLeft -= dt;
      if (_visitLeft <= 0) _visit = null;
      return;
    }
    if (!walking) {
      _still(dt);
      _restLeft -= dt;
      // Set off only from a still pose, never mid-blink, mid-glance or
      // trying its wings.
      if (_restLeft <= 0 &&
          idle.pose == CritterPose.rest &&
          !glancing &&
          _flutter == null) {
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

  /// Resting or paused: its idle loop, and now and then a glance, the
  /// other way or (resting) up at the window. At night, resting, it's
  /// sleepy and stays put.
  void _still(double dt) {
    if (reduceMotion) return;
    final sleepy = night && !travelling;
    idle.update(dt, smiles: !sleepy && !_glancing);
    if (_glancing) {
      _glanceLeft -= dt;
      if (_glanceLeft <= 0) _endGlance();
      return;
    }
    if (sleepy) return;
    _untilGlance -= dt;
    if (!travelling) {
      _untilWindow -= dt;
      _untilFlutter -= dt;
    }
    // Only from a still pose, one habit at a time.
    if (idle.pose != CritterPose.rest) return;
    if (_untilWindow <= 0 && windowX != null) {
      _untilWindow = _between(windowGlanceEvery);
      _glance(
        up: true,
        to: windowX! < _at.dx ? Facing.left : Facing.right,
        seconds: _between(windowGlanceFor),
      );
    } else if (canFlutter && !travelling && _untilFlutter <= 0) {
      _untilFlutter = _between(flutterEvery);
      _flutter = HopFlutter();
    } else if (_untilGlance <= 0) {
      _untilGlance = _between(glanceEvery);
      _glance(up: false, to: _other(_facing), seconds: _between(glanceFor));
    }
  }

  void _glance({
    required bool up,
    required Facing to,
    required double seconds,
  }) {
    _glancing = true;
    _glanceUp = up;
    _glanceLeft = seconds;
    _glanceTurned = to != _facing;
    _facing = to;
  }

  /// Looks back the way it was facing, if it's glancing.
  void _endGlance() {
    if (!_glancing) return;
    _glancing = false;
    _glanceUp = false;
    _glanceLeft = 0;
    if (_glanceTurned) _facing = _other(_facing);
    _glanceTurned = false;
  }

  /// Tapped: it stops, turns toward the finger ([toward]), hops once and
  /// beams ([Cheer]; with Reduce Motion, just the face), then goes back to
  /// what it was doing. Not in the air (flying or fluttering), nor while
  /// it's already beaming.
  /// Returns whether it did.
  bool cheer({required Facing toward}) {
    if (flying || _flutter != null || _cheer != null) return false;
    if (_turnLeft > 0) {
      _turnLeft = 0;
      _facing = _turnTo;
    }
    _endGlance();
    if (_visitLeft > 0) {
      _visitLeft = 0;
      _visit = null;
    }
    _cheerFrom = _facing;
    _cheer = Cheer(hop: !reduceMotion);
    idle.putOffSmile();
    _v = 0;
    if (toward != _facing) _turn(toward);
    return true;
  }

  /// The path node nearest [point].
  String nearestNode(Offset point) {
    var best = map.nodes.first;
    for (final n in map.nodes) {
      if ((n.at - point).distance < (best.at - point).distance) best = n;
    }
    return best.id;
  }

  /// Goes to see [plant] (where it stands): walks to the path node nearest
  /// it, then stands there looking at it ([visitFor], curious). Returns
  /// whether it could.
  bool visit(Offset plant) {
    final node = nearestNode(plant);
    _untilVisit = _between(visitEvery);
    _endGlance();
    _visit = plant;
    if (node == _node) {
      _lookAt(plant);
      return true;
    }
    final route = map.route(_node, node);
    if (route == null || route.length < 2) {
      _visit = null;
      return false;
    }
    walkTo(node, pauses: false);
    return true;
  }

  /// Stands looking at [plant], turning to it first.
  void _lookAt(Offset plant) {
    _visitLeft = _between(visitFor);
    _restLeft = _between(restFor);
    final want = plant.dx < _at.dx ? Facing.left : Facing.right;
    if ((plant.dx - _at.dx).abs() >= 1 && want != _facing) _turn(want);
  }

  static Facing _other(Facing f) =>
      f == Facing.right ? Facing.left : Facing.right;

  void _turn(Facing to) {
    _turnTo = to;
    _turnLeft = turnTime;
    _v = 0;
  }

  void _setOff() {
    if (_untilVisit <= 0 && plants.isNotEmpty) {
      if (visit(plants[_random.nextInt(plants.length)])) return;
    }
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
    if (canFly &&
        !reduceMotion &&
        _random.nextDouble() < flyChanceFor(length)) {
      flyTo(goal);
    } else {
      walkTo(goal);
    }
  }

  /// Takes off and flies to node [goal] (from where it rests), turning
  /// round first if it faces the other way from the way it sets off: up
  /// into the jar and round its sights ([Flight]), turning in the air as it
  /// goes.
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
    _facing = flight.facing;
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
    if (_visit case final plant?) _lookAt(plant);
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
