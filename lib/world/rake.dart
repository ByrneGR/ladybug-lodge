import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'litter.dart';

/// What a move of the rake did: whether the finger should feel a tick
/// ([Rake.tickSpacing]), and the glowing pile it swept off the moss, if it
/// did ([Rake.sweep]), and which way.
class RakeStep {
  const RakeStep({this.tick = false, this.swept = const [], this.way});

  final bool tick;

  /// The pieces of the pile it swept off, already gone from the moss.
  final List<Debris> swept;

  /// The way it swept them, a unit step: the way the finger was going as
  /// it came to the pile, at any angle (not snapped to the rake's eight);
  /// null if it swept none.
  final Offset? way;

  /// This step and [other], one after the other.
  RakeStep then(RakeStep other) => RakeStep(
    tick: tick || other.tick,
    swept: [...swept, ...other.swept],
    way: way ?? other.way,
  );

  static const none = RakeStep();
}

/// Where the rake's tines combed the moss, when, and which way it was
/// pulling ([Rake.furrows], a [Rake.direction]): its tines lie across that
/// way. [marks] are the pixels its tines combed there (whole art pixels,
/// [Rake.combs] already asked), each with whether it's sand ([Rake.sandAt]),
/// so drawing them asks nothing; [sand] if any is, so it lasts as sand does.
typedef FurrowPoint = ({
  Offset head,
  double at,
  int direction,
  List<({Offset at, bool sand})> marks,
  bool sand,
});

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
/// carries it in front, a little heap ([held]) drawn in toward its middle
/// as it goes ([gatherKeep]), so pulling pieces together piles them up;
/// it never pushes anything off the moss ([Litter.push]). Let go while
/// pulling at least [flickSpeed], what it holds slides on and slows
/// ([friction]). Once everything is in one pile ([Litter.pile]) it glows,
/// and the next stroke that comes to it sweeps the whole pile off its way
/// ([sweep]). A heap drags its head behind the finger ([dragMost]). All in
/// art pixels and seconds.
class Rake {
  Rake(
    this.litter, {
    bool Function(Offset)? combs,
    bool Function(Offset)? sandAt,
  }) : combs = combs ?? MossEdges.contains,
       sandAt = sandAt ?? _never;

  static bool _never(Offset _) => false;

  final Litter litter;

  /// Whether the tines comb the moss at a point: on the moss, and not on
  /// a prop (a rock or the log isn't combed).
  final bool Function(Offset) combs;

  /// Whether sand is laid at a point: its furrows are a zen garden's,
  /// deeper grooves that keep their lines far longer ([sandHold],
  /// [sandLife]).
  final bool Function(Offset) sandAt;

  /// Where its tines' tips lie across its way, from its head's: they comb
  /// a furrow each. [RakeSprite] draws its tines from them.
  static const tines = [-13, -9, -4, 0, 4, 9, 13];

  /// How long a furrow stays at its deepest before the moss fluffs back
  /// up, and how long until it's gone, in seconds: long enough to step
  /// back and look at the lines.
  static const furrowHold = 5.0, furrowLife = 16.0;

  /// The same on sand, which doesn't spring back: the lines keep well
  /// after the rake's put away, then the sand settles them out slowly.
  static const sandHold = 45.0, sandLife = 120.0;

  /// How many light-ramp steps darker a fresh furrow is: a line, never a
  /// gash.
  static const furrowSteps = 1.6;

  /// On sand: the groove under each tine, and its shaded wall beside it
  /// (toward the sun, whose side of a groove is in shadow), so each line
  /// reads as a channel pressed into it.
  static const sandSteps = 2.0, sandWallSteps = 1.0;

  /// The most points it keeps across its furrows; past it, the oldest go.
  static const maxFurrowPoints = 2400;

  /// How deep a furrow combed [age] seconds ago still is, from 1 (fresh) to
  /// 0 (fluffed back up): it holds, then eases out, slowly at first.
  static double furrowDepth(double age, {bool sand = false}) {
    final hold = sand ? sandHold : furrowHold;
    final life = sand ? sandLife : furrowLife;
    if (age <= hold) return 1;
    final t = ((age - hold) / (life - hold)).clamp(0.0, 1.0);
    return 1 - t * t;
  }

  /// How long a furrow lasts, on sand or not.
  static double lifeOf({required bool sand}) => sand ? sandLife : furrowLife;

  /// Which side across [direction] a groove's shaded wall is: the unit
  /// step across it nearer the sun (up and left), on whole pixels.
  static Offset wallOf(int direction) {
    final a = acrossOf(direction);
    final toSun = -a.dx - a.dy;
    final s = toSun >= 0 ? a : -a;
    return Offset(s.dx.sign, s.dy.sign);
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
    _furrows.removeWhere((f) => now - f.at >= lifeOf(sand: f.sand));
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

  /// How far behind the finger the head trails: about a fingertip, so the
  /// head and what it holds show beside the finger, not under it.
  static const lift = 16.0;

  /// How far either side of its own line the head catches debris: the
  /// head's half-length, so it's half a plot wide
  /// ([MossBed.plotWidth]), so a fingertip a few points off still
  /// catches it (an art pixel is a point or so on a phone).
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

  /// How far the head goes between the finger's ticks while it holds
  /// [held] pieces: closer and firmer the more it carries, far apart when
  /// it's only combing the moss.
  static double tickSpacing(int held) => switch (held) {
    0 => 14,
    1 || 2 => 9,
    _ => 6,
  };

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

  /// The finger's path over its last [flingOver] art pixels, oldest
  /// first: from its start to where the finger is now is which way it's
  /// going just now, at any angle, so a sweep flings the pile the way the
  /// finger flicks ([flingWay]). A stretch that long (a few millimeters of
  /// thumb) steadies it: a touch report or two alone wobble by degrees,
  /// which a diagonal flick shows and a straight one hides.
  final _trail = <Offset>[];
  static const flingOver = 28.0;

  Offset get _motion =>
      _trail.length < 2 ? Offset.zero : _trail.last - _trail.first;

  /// The finger went on to [to]: its trail, cut to [flingOver] long.
  void _trailTo(Offset to) {
    _trail.add(to);
    var left = flingOver;
    for (var i = _trail.length - 1; i > 0; i--) {
      final back = _trail[i - 1] - _trail[i];
      final step = back.distance;
      if (step >= left) {
        _trail[i - 1] = _trail[i] + back * (left / step);
        _trail.removeRange(0, i - 1);
        return;
      }
      left -= step;
    }
  }

  /// The way the finger is going just now, a unit step, or the rake's way
  /// if it's hardly moved.
  Offset get flingWay =>
      _motion.distance < 0.5 ? way : _motion / _motion.distance;

  /// The pieces sliding on after a flick, and how fast.
  final _slides = <int, Offset>{};

  /// Whether this stroke sweeps off the pile it comes to: it was a pile
  /// past the shooting line ([Litter.ready]) as the finger touched down. A
  /// stroke that gathers the last piece in, or pulls the pile over the
  /// line, doesn't; the next one does.
  bool _sweeps = false;

  /// How much of a held piece's distance from the middle of the head,
  /// across its way, is left after each art pixel it's pulled: the heap
  /// draws in toward the middle, so pulled together, pieces pile up.
  static const gatherKeep = 0.92;

  /// Whether anything is still sliding.
  bool get sliding => _slides.isNotEmpty;

  /// The finger touches the moss at [at] at [now] (seconds).
  void start(Offset at, double now) {
    _finger = at;
    _held.clear();
    _facingSet = false;
    _back = _sinceTick = _speed = _drag = 0;
    _sweeps = litter.ready != null;
    _unset = Offset.zero;
    _trail
      ..clear()
      ..add(at);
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
    _trailTo(to);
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
        _back = _drag = 0;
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
      final marks = [
        for (final t in tines)
          if (tineAt(head, t, direction: _direction) case final p when combs(p))
            (at: p, sand: sandAt(p)),
      ];
      if (marks.isEmpty) continue;
      _furrows.add((
        head: head,
        at: now,
        direction: _direction,
        marks: marks,
        sand: marks.any((m) => m.sand),
      ));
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
        if (behindOld || farAhead) continue;
        // The glowing pile: the whole of it goes.
        if (_sweeps) return sweep();
        _held.add(d.id);
      }
    }
    final gather = ahead > 0 ? math.pow(gatherKeep, ahead).toDouble() : 1.0;
    for (final (k, id) in _held.toList().indexed) {
      final d = litter.piece(id);
      if (d == null) {
        _held.remove(id);
        continue;
      }
      // Heaped in front of the head, a pixel or two deep, carried across
      // with it, never out of its reach, and drawn in toward its middle.
      final edge = a1 + front + k % 3;
      final along = _along(d.at) < edge ? edge : _along(d.at);
      final off = (_across(d.at) + across - c1).clamp(-reach, reach) * gather;
      final to = _point(along, c1 + off);
      if ((to - d.at).distance < 1e-9) continue;
      litter.push(id, to);
    }
    _sinceTick += (h1 - h0).distance;
    final spacing = tickSpacing(_held.length);
    final tick = _sinceTick >= spacing;
    if (tick) _sinceTick %= spacing;
    return RakeStep(tick: tick);
  }

  /// Sweeps the whole pile off the moss ([Litter.sweep]), flung the way
  /// the finger's going ([flingWay]); what it held and what slid goes with
  /// it.
  RakeStep sweep() {
    final swept = litter.sweep();
    _held.clear();
    _slides.clear();
    _sweeps = false;
    if (swept.isEmpty) return RakeStep.none;
    return RakeStep(swept: swept, way: flingWay);
  }

  /// The finger lifts. Pulling at least [flickSpeed], what the rake holds
  /// slides on at the finger's speed, slowing ([friction]); it stops at the
  /// moss's edge.
  void release() {
    if (_speed >= flickSpeed) {
      for (final id in _held) {
        if (litter.piece(id) != null) _slides[id] = way * _speed;
      }
    }
    _held.clear();
    _finger = null;
    _movedAt = null;
    _speed = _drag = 0;
  }

  /// Slides what's sliding on by [dt] seconds, slowing it.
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
    if (dt <= 0) return RakeStep.none;
    for (final id in _slides.keys.toList()) {
      final d = litter.piece(id);
      final v = _slides[id]!;
      if (d == null) {
        _slides.remove(id);
        continue;
      }
      litter.push(id, d.at + v * dt);
      final slowed = v.distance - friction * dt;
      // Stopped by the edge, or slowed to a stop.
      if (litter.piece(id)!.at == d.at || slowed <= 0) {
        _slides.remove(id);
      } else {
        _slides[id] = v / v.distance * slowed;
      }
    }
    return RakeStep.none;
  }
}
