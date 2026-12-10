import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'litter.dart';

/// What a move of the rake did: the pieces it swept off the moss, the
/// plots that left bare (now clear), whether the finger should feel a
/// tick ([Rake.tickSpacing]), and the pieces that spilled over its tines
/// ([Rake.spillAfter]).
class RakeStep {
  const RakeStep({
    this.swept = 0,
    this.cleared = const [],
    this.tick = false,
    this.spilled = const [],
  });

  final int swept;
  final List<String> cleared;
  final bool tick;
  final List<int> spilled;

  /// This step and [other], one after the other.
  RakeStep then(RakeStep other) => RakeStep(
    swept: swept + other.swept,
    cleared: [...cleared, ...other.cleared],
    tick: tick || other.tick,
    spilled: [...spilled, ...other.spilled],
  );

  static const none = RakeStep();
}

/// What letting go of the rake did: on a hard flick, the pieces it
/// launched off the edge ([Rake.launchSpeed]), already gone from the moss,
/// with how fast each left (art pixels a second, along the rake's [way]),
/// and the plots that left bare.
class RakeRelease {
  const RakeRelease({this.launched = const [], this.cleared = const []});

  final List<({Debris debris, Offset velocity})> launched;
  final List<String> cleared;

  static const none = RakeRelease();
}

/// Where the rake's tines combed the moss, when, and which way it was
/// pulling ([Rake.furrows], a [Rake.direction]): its tines lie across that
/// way.
typedef FurrowPoint = ({Offset head, double at, int direction});

/// A pull rake on the moss, after v1's: it lies flat, the finger holding
/// its handle and its head trailing [lift] behind, tines toward the finger.
/// It pulls one of eight ways at a time ([way]): sideways, up and down or
/// corner to corner, whichever the finger first goes in a stroke
/// ([direction], snapped by [diagonalFrom]). Mid-stroke it follows the
/// finger round: once the finger has gone [steerOver] plainly another way
/// ([steerFrom] off its own, up to a quarter turn), it swings
/// to that way ([swungAt]), its heap swinging round in front of it. It
/// turns round only once the finger has gone [turnAfter] back the other
/// way, to the way the finger is going then. Its head
/// catches the debris it comes to within [reach] of its own line and
/// carries it in front, a little heap ([held]); debris pushed over the
/// moss's edge (a side, the back or the front) is swept off
/// ([Litter.push]). Let go while pulling at least [flickSpeed], what it
/// holds slides on and slows ([friction]); anything that comes to rest
/// within [edgeZone] of an edge slides off. Like a real rake, it pulls in
/// short strokes: past [spillAfter] in one stroke, a heap of more than
/// [spillKeep] starts to spill pieces back over its tines ([spillRate]),
/// and a heap drags its head behind the finger ([dragMost]), so lifting
/// and reaching again is the easy way. All in art pixels and seconds.
class Rake {
  Rake(
    this.litter,
    this.taken, {
    bool Function(Offset)? combs,
    math.Random? random,
  }) : combs = combs ?? MossEdges.contains,
       _random = random ?? math.Random();

  final math.Random _random;

  final Litter litter;

  /// The plots with plants on them, for [Litter.push].
  final Set<String> Function() taken;

  /// Whether the tines comb the moss at a point: on the moss, and not on
  /// a prop (a rock or the log isn't combed).
  final bool Function(Offset) combs;

  /// Where its tines' tips lie across its way, from its head's: they comb
  /// a furrow each. [RakeSprite] draws its tines from them.
  static const tines = [-13, -9, -4, 0, 4, 9, 13];

  /// How long a furrow stays at its deepest before the moss fluffs back
  /// up, and how long until it's gone, in seconds.
  static const furrowHold = 1.5, furrowLife = 4.5;

  /// How many light-ramp steps darker a fresh furrow is: a line, never a
  /// gash.
  static const furrowSteps = 1.6;

  /// The most points it keeps across its furrows; past it, the oldest go.
  static const maxFurrowPoints = 900;

  /// How deep a furrow combed [age] seconds ago still is, from 1 (fresh) to
  /// 0 (fluffed back up): it holds, then eases out, slowly at first.
  static double furrowDepth(double age) {
    if (age <= furrowHold) return 1;
    final t = ((age - furrowHold) / (furrowLife - furrowHold)).clamp(0.0, 1.0);
    return 1 - t * t;
  }

  /// Where its head combed the moss, a point per art pixel it went its
  /// way, oldest first: its [tines] comb a furrow along each, across the
  /// way it pulled ([tineAt]). Moving across or back combs nothing.
  List<FurrowPoint> get furrows => _furrows;
  final _furrows = <FurrowPoint>[];

  /// Where the tine [across] from the head at [head] lies, pulling
  /// [direction]: on a whole art pixel, so a corner-to-corner furrow is a
  /// clean stair of pixels.
  static Offset tineAt(Offset head, int across, {required int direction}) {
    final p = head + acrossOf(direction) * across.toDouble();
    return Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
  }

  /// The eight ways it pulls, clockwise from right (y runs down, toward
  /// the front): [direction] indexes them.
  static const right = 0,
      downRight = 1,
      down = 2,
      downLeft = 3,
      left = 4,
      upLeft = 5,
      up = 6,
      upRight = 7;

  /// [direction] as a unit step.
  static Offset wayOf(int direction) {
    final a = direction * math.pi / 4;
    final x = math.cos(a), y = math.sin(a);
    // Exact on the axes, so a sideways pull stays on its row.
    return Offset(_clean(x), _clean(y));
  }

  static double _clean(double v) => v.abs() < 1e-9 ? 0 : v;

  /// Across [direction], a unit step: a quarter turn clockwise from it
  /// (down, pulling right).
  static Offset acrossOf(int direction) {
    final w = wayOf(direction);
    return Offset(-w.dy, w.dx);
  }

  /// Whether [direction] is corner to corner.
  static bool isDiagonal(int direction) => direction.isOdd;

  /// How far off an axis (degrees) the finger's first move must be for a
  /// corner-to-corner pull: a little over halfway, so a slightly slanted
  /// sideways or up-and-down stroke stays straight.
  static const diagonalFrom = 25.0;

  /// The [direction] the finger's move [d] is going, snapped to the eight
  /// ways: straight within [diagonalFrom] of an axis, otherwise corner to
  /// corner.
  static int directionOf(Offset d) {
    final deg = math.atan2(d.dy, d.dx) * 180 / math.pi;
    final a = (deg % 360 + 360) % 360;
    final quarter = (a / 90).floor() % 4;
    final within = a - quarter * 90;
    final step = within < diagonalFrom
        ? 0
        : within > 90 - diagonalFrom
        ? 2
        : 1;
    return (quarter * 2 + step) % 8;
  }

  /// Forgets furrows that have fluffed back up by [now].
  void fluff(double now) {
    _furrows.removeWhere((f) => now - f.at >= furrowLife);
  }

  /// When it last turned round or swung to a new way (the scene's
  /// seconds), for its little hop.
  double? get turnedAt => _turnedAt;
  double? _turnedAt;

  /// How far the finger must go plainly off its way ([steerFrom]), without
  /// coming back to it, before it swings to the way the finger's going:
  /// far enough that a wobble or a step aside doesn't swing it.
  static const steerOver = 8.0;

  /// How far (degrees) a move must be off its way to count toward
  /// swinging: more than [diagonalFrom], so a heading near the line
  /// between two ways doesn't swing it back and forth.
  static const steerFrom = 32.0;

  /// The finger's moves since it last went its own way, and how far.
  Offset _off = Offset.zero;
  double _offRun = 0;

  /// Where the finger has headed since it last went its own way, once it
  /// has gone [steerOver] plainly off it; null otherwise.
  Offset? get heading => _offRun >= steerOver ? _off : null;

  void _track(Offset m) {
    if (m == Offset.zero) return;
    if (_offWay(m) <= steerFrom) {
      _off = Offset.zero;
      _offRun = 0;
    } else {
      _off += m;
      _offRun += m.distance;
    }
  }

  /// How far (degrees) [d] is off its way.
  double _offWay(Offset d) {
    final cos = (d.dx * _way.dx + d.dy * _way.dy) / d.distance;
    return math.acos(cos.clamp(-1.0, 1.0)) * 180 / math.pi;
  }

  /// The slowest flick (art pixels a second) that launches what it holds
  /// skimming off the edge, rather than sliding it: low, so a little flick
  /// of the finger is enough.
  static const launchSpeed = 120.0;

  /// How far behind the finger the head trails: about a fingertip, so the
  /// head and what it holds show beside the finger, not under it.
  static const lift = 16.0;

  /// How far either side of its own line the head catches debris: the
  /// head's half-length, so it's half a plot wide
  /// ([MossBed.plotWidth]). More than a plot's litter spreads across (one
  /// stroke along its foot takes it all), so a fingertip a few points off
  /// still catches it (an art pixel is a point or so on a phone).
  static const reach = 13.0;

  /// How far in front of the head the debris it carries sits.
  static const front = 2.0;

  /// How far the finger goes before the rake takes its way from it: a
  /// couple of art pixels, enough to tell a corner from a side.
  static const firstMove = 2.0;

  /// How far the finger goes back the other way before the rake turns
  /// round.
  static const turnAfter = 6.0;

  /// The slowest pull (art pixels a second) that, let go of, flicks what
  /// the rake holds on.
  static const flickSpeed = 90.0;

  /// How fast flicked debris slows, in art pixels a second each second:
  /// little, so it glides like a puck on an air hockey table.
  static const friction = 140.0;

  /// Debris coming to rest this close to the moss's edge slides off.
  static const edgeZone = 8.0;

  /// How fast debris near an edge slides off it.
  static const slideOff = 60.0;

  /// How far the head goes between the finger's ticks while it holds
  /// [held] pieces: closer and firmer the more it carries, far apart when
  /// it's only combing the moss.
  static double tickSpacing(int held) => switch (held) {
    0 => 14,
    1 || 2 => 9,
    _ => 6,
  };

  /// How far its head goes its way in one stroke before what it holds
  /// starts to spill back over its tines: a short pull, a bit more than a
  /// plot's width.
  static const spillAfter = 30.0;

  /// How far past [spillAfter] the spill takes to reach [spillRate].
  static const spillRamp = 30.0;

  /// The chance, each art pixel its head goes, that each piece past
  /// [spillKeep] spills, once the stroke is [spillRamp] past [spillAfter].
  static const spillRate = 0.025;

  /// How many pieces it never spills: one drags along as far as you like,
  /// but a plot's litter ([Litter.perPlot]) wants short pulls.
  static const spillKeep = 1;

  /// The share of spills that pop out past an end of its head, where
  /// they're easy to see and catch on the next pull, rather than rolling
  /// back between its tines.
  static const spillEndShare = 0.25;

  /// How far its head goes its way this stroke (since the finger touched
  /// down, or it turned round).
  double get run => _run;
  double _run = 0;

  /// How far (art pixels) its head drags behind where it would be, pulling
  /// a full heap ([dragFull] or more pieces) at [dragSpeed] or faster: the
  /// finger slides along its handle, and the head catches up when it
  /// slows.
  static const dragMost = 8.0, dragSpeed = 140.0;
  static const dragFull = 4;

  /// How fast its drag eases to where it's headed, a share a second.
  static const dragEase = 9.0;

  /// How far its head drags behind the finger's [lift] now.
  double get drag => _drag;
  double _drag = 0;

  /// How long since the finger last moved, in seconds: held still past
  /// [stillAfter], its head catches up.
  double _sinceMove = 0;
  static const stillAfter = 0.08;

  double get _dragTarget => _sinceMove > stillAfter
      ? 0
      : dragMost *
            math.min(_held.length, dragFull) /
            dragFull *
            (_speed / dragSpeed).clamp(0.0, 1.0);

  /// Where the finger is, while it's on the moss; null otherwise.
  Offset? get finger => _finger;
  Offset? _finger;

  /// Which of the eight ways it pulls ([right] to [upRight]), set by the
  /// first move of a stroke ([directionOf]); it swings to follow the
  /// finger ([steerFrom]), and turning round reverses it.
  int get direction => _direction;
  int _direction = right;
  bool _facingSet = false;

  /// The way it pulls, a unit step: its head trails the finger the other
  /// way.
  Offset get way => _way;
  Offset _way = wayOf(right);
  Offset _acrossWay = acrossOf(right);

  void _setDirection(int direction) {
    _direction = direction % 8;
    _way = wayOf(_direction);
    _acrossWay = acrossOf(_direction);
  }

  /// How far [o] goes its way, and across it.
  double _along(Offset o) => o.dx * _way.dx + o.dy * _way.dy;
  double _across(Offset o) => o.dx * _acrossWay.dx + o.dy * _acrossWay.dy;

  /// [along] its way and [across] it, as a point.
  Offset _point(double along, double across) =>
      _way * along + _acrossWay * across;

  /// Where its head is: [lift] behind the finger, and its [drag].
  Offset? get head {
    final f = _finger;
    return f == null ? null : f - way * (lift + _drag);
  }

  /// The pieces it carries, in the order it caught them.
  List<int> get held => List.unmodifiable(_held);
  final _held = <int>[];

  /// How fast the finger moves along its way, in art pixels a second,
  /// smoothed (negative going back).
  double get speed => _speed;
  double _speed = 0;
  double? _movedAt;

  double _back = 0, _sinceTick = 0;
  Offset _unset = Offset.zero;

  /// The pieces sliding on after a flick, and how fast.
  final _slides = <int, Offset>{};

  /// Whether anything is still sliding.
  bool get sliding => _slides.isNotEmpty;

  /// The finger touches the moss at [at] at [now] (seconds).
  void start(Offset at, double now) {
    _finger = at;
    _held.clear();
    _facingSet = false;
    _back = _sinceTick = _speed = _run = _drag = 0;
    _unset = Offset.zero;
    _off = Offset.zero;
    _offRun = 0;
    _movedAt = now;
  }

  /// The finger moves to [to] at [now] (seconds): the head follows, turns
  /// round if it's plainly going the other way, and pushes what's in front
  /// of it.
  RakeStep move(Offset to, double now) {
    final from = _finger;
    if (from == null) return RakeStep.none;
    final dt = now - (_movedAt ?? now);
    _movedAt = now;
    _sinceMove = 0;
    if (!_facingSet) {
      // Its way is the first couple of pixels it goes, however slowly,
      // snapped to the nearest of its eight.
      _unset += to - from;
      if (_unset.distance < firstMove) return RakeStep.none;
      _setDirection(directionOf(_unset));
      _facingSet = true;
      // Laid down where the finger first was, pointing its way.
    }
    _track(to - from);
    // Heading plainly another way, up to a quarter turn off: it swings
    // round to it, about the finger, and what it holds with it.
    if (heading case final h?) {
      final off = _offWay(h);
      final swing = directionOf(h);
      if (off > steerFrom && off <= 90 + steerFrom / 2 && swing != _direction) {
        _setDirection(swing);
        _back = 0;
        _turnedAt = now;
        _off = Offset.zero;
        _offRun = 0;
      }
    }
    final d = _along(to - from);
    if (dt > 0) {
      final t = math.min(1.0, dt / 0.05);
      _speed += (d / dt - _speed) * t;
    }
    if (d < 0) {
      _back += d.abs();
      if (_back >= turnAfter) {
        // Turned round: the head is now on the finger's other side, and
        // what it held is behind it. It pulls the way the finger is going
        // now, or straight back.
        final h = heading;
        _setDirection(
          h != null && _offWay(h) > 90 + steerFrom / 2
              ? directionOf(h)
              : _direction + 4,
        );
        _off = Offset.zero;
        _offRun = 0;
        _speed = -_speed;
        _back = _run = _drag = 0;
        _held.clear();
        _finger = to;
        _turnedAt = now;
        return RakeStep.none;
      }
    } else if (d > 0) {
      _back = 0;
    }
    final h0 = head!;
    _finger = to;
    if (dt > 0) _easeDrag(dt);
    final h1 = head!;
    _comb(h0, h1, now);
    return _push(h0, h1);
  }

  void _easeDrag(double dt) {
    final target = _dragTarget;
    _drag += (target - _drag) * math.min(1.0, dt * dragEase);
    if ((_drag - target).abs() < 0.01) _drag = target;
  }

  /// Combs furrows from [h0] to [h1], a point per art pixel, if it went
  /// its way.
  void _comb(Offset h0, Offset h1, double now) {
    final ahead = _along(h1 - h0);
    if (ahead <= 0) return;
    final steps = ahead.ceil();
    for (var i = 1; i <= steps; i++) {
      final p = Offset.lerp(h0, h1, i / steps)!;
      final head = Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
      if (_furrows.isNotEmpty && _furrows.last.head == head) continue;
      if (!tines.any((t) => combs(tineAt(head, t, direction: _direction)))) {
        continue;
      }
      _furrows.add((head: head, at: now, direction: _direction));
    }
    if (_furrows.length > maxFurrowPoints) {
      _furrows.removeRange(0, _furrows.length - maxFurrowPoints);
    }
  }

  RakeStep _push(Offset h0, Offset h1) {
    final ahead = _along(h1 - h0);
    final across = _across(h1 - h0);
    final a1 = _along(h1), c1 = _across(h1);
    // Catch what the head comes to on its line.
    if (ahead > 0) {
      for (final d in litter.pieces) {
        if (_held.contains(d.id) || _slides.containsKey(d.id)) continue;
        if ((_across(d.at) - c1).abs() > reach) continue;
        final behindOld = _along(d.at) - _along(h0) < -1;
        final farAhead = _along(d.at) - a1 >= front;
        if (!behindOld && !farAhead) _held.add(d.id);
      }
    }
    var swept = 0;
    final cleared = <String>[];
    final taken = this.taken();
    for (final (k, id) in _held.toList().indexed) {
      final d = litter.piece(id);
      if (d == null) {
        _held.remove(id);
        continue;
      }
      // Heaped in front of the head, a pixel or two deep, and carried
      // across with it, never out of its reach.
      final edge = a1 + front + k % 3;
      final along = _along(d.at) < edge ? edge : _along(d.at);
      final over = (_across(d.at) + across).clamp(c1 - reach, c1 + reach);
      final to = _point(along, over);
      if ((to - d.at).distance < 1e-9) continue;
      final r = litter.push(id, to, taken);
      cleared.addAll(r.cleared);
      if (r.swept) {
        _held.remove(id);
        swept++;
      }
    }
    final spilled = ahead > 0 ? _spill(ahead, a1, c1, taken) : const <int>[];
    _sinceTick += (h1 - h0).distance;
    final spacing = tickSpacing(_held.length);
    final tick = _sinceTick >= spacing;
    if (tick) _sinceTick %= spacing;
    return RakeStep(
      swept: swept,
      cleared: cleared,
      tick: tick,
      spilled: spilled,
    );
  }

  /// Past [spillAfter] in a stroke, pieces it holds past [spillKeep] roll
  /// back over its tines as its head goes [ahead] more, to lie behind it
  /// (its head at [a1] along its way, [c1] across), or now and then pop
  /// out past an end. Never off the moss: one that would spill there
  /// stays held.
  List<int> _spill(double ahead, double a1, double c1, Set<String> taken) {
    _run += ahead;
    final past = _run - spillAfter;
    if (past <= 0 || _held.length <= spillKeep) return const [];
    final chance =
        1 -
        math
            .pow(1 - spillRate * math.min(1.0, past / spillRamp), ahead)
            .toDouble();
    final spilled = <int>[];
    // The newest caught sit on top of the heap, so they go first.
    for (final id in _held.reversed.toList()) {
      if (_held.length <= spillKeep) break;
      if (_random.nextDouble() >= chance) continue;
      final Offset to;
      if (_random.nextDouble() < spillEndShare) {
        final side = _random.nextBool() ? 1 : -1;
        to = _point(
          a1 + _random.nextDouble() * front,
          c1 + side * (reach + 2 + _random.nextDouble() * 2),
        );
      } else {
        to = _point(
          a1 - 2 - _random.nextDouble() * 3,
          c1 + (_random.nextDouble() * 2 - 1) * (reach - 2),
        );
      }
      if (MossEdges.sweptOff(to)) continue;
      litter.push(id, to, taken);
      _held.remove(id);
      spilled.add(id);
    }
    return spilled;
  }

  /// The finger lifts. Pulling at least [flickSpeed], what the rake holds
  /// slides on at the finger's speed; anything it leaves within [edgeZone]
  /// of an edge slides off. At [launchSpeed] or more, if it may [launch]
  /// (not with Reduce Motion), it's launched off the edge instead, gone
  /// from the moss at once ([RakeRelease]).
  RakeRelease release({bool launch = true}) {
    final flick = _speed >= flickSpeed;
    final launching = launch && _speed >= launchSpeed;
    final launched = <({Debris debris, Offset velocity})>[];
    final cleared = <String>[];
    final taken = this.taken();
    for (final id in _held) {
      final d = litter.piece(id);
      if (d == null) continue;
      if (launching) {
        final r = litter.push(id, d.at + way * 1e4, taken);
        cleared.addAll(r.cleared);
        launched.add((debris: d, velocity: way * _speed));
      } else if (flick) {
        _slides[id] = way * _speed;
      } else if (_nearEdge(d) case final off?) {
        _slides[id] = off * slideOff;
      }
    }
    _held.clear();
    _finger = null;
    _movedAt = null;
    _speed = _run = _drag = 0;
    return RakeRelease(launched: launched, cleared: cleared);
  }

  /// Which way off the moss [d] lies within [edgeZone] of its edge, a unit
  /// step (left, right, back or front), or null.
  static Offset? _nearEdge(Debris d) {
    final p = d.at;
    if (p.dx - MossEdges.leftAt(p.dy) < edgeZone) return const Offset(-1, 0);
    if (MossEdges.rightAt(p.dy) - p.dx < edgeZone) return const Offset(1, 0);
    if (p.dy - MossEdges.back < edgeZone) return const Offset(0, -1);
    if (MossEdges.front - p.dy < edgeZone) return const Offset(0, 1);
    return null;
  }

  /// Slides what's sliding on by [dt] seconds, slowing it; returns what
  /// that swept off and cleared.
  RakeStep update(double dt) => _catchUp(dt).then(_slide(dt));

  /// With the finger down, eases its [drag] by [dt] seconds: as it slows,
  /// its head catches up, pushing what's in front of it.
  RakeStep _catchUp(double dt) {
    if (_finger == null || !_facingSet || dt <= 0) return RakeStep.none;
    _sinceMove += dt;
    final h0 = head!;
    _easeDrag(dt);
    final h1 = head!;
    if ((h1 - h0).distance < 1e-6) return RakeStep.none;
    _comb(h0, h1, (_movedAt ?? 0) + _sinceMove);
    return _push(h0, h1);
  }

  RakeStep _slide(double dt) {
    if (_slides.isEmpty) return RakeStep.none;
    var swept = 0;
    final cleared = <String>[];
    final taken = this.taken();
    for (final id in _slides.keys.toList()) {
      final d = litter.piece(id);
      final v = _slides[id]!;
      if (d == null) {
        _slides.remove(id);
        continue;
      }
      final r = litter.push(id, d.at + v * dt, taken);
      cleared.addAll(r.cleared);
      if (r.swept) {
        _slides.remove(id);
        swept++;
        continue;
      }
      final slowed = v.distance - friction * dt;
      if (slowed > 0) {
        _slides[id] = v / v.distance * slowed;
        continue;
      }
      _slides.remove(id);
      // Come to rest by an edge: it slides off.
      final off = _nearEdge(litter.piece(id)!);
      if (off != null) _slides[id] = off * slideOff;
    }
    return RakeStep(swept: swept, cleared: cleared);
  }
}
