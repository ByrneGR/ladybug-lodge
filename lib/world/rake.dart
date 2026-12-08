import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'litter.dart';

/// What a move of the rake did: the pieces it swept off the moss, the
/// plots that left bare (now clear), and whether the finger should feel a
/// tick ([Rake.tickSpacing]).
class RakeStep {
  const RakeStep({this.swept = 0, this.cleared = const [], this.tick = false});

  final int swept;
  final List<String> cleared;
  final bool tick;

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
/// pulling ([Rake.furrows]): its tines lie across that way.
typedef FurrowPoint = ({Offset head, double at, bool vertical});

/// A pull rake on the moss, after v1's: it lies flat, the finger holding
/// its handle and its head trailing [lift] behind, tines toward the finger.
/// It pulls one way at a time ([way]): sideways or up and down, whichever
/// the finger first goes in a stroke ([vertical], [facing]). It turns round
/// only once the finger has gone [turnAfter] back the other way, and moving
/// across its way just carries it (and what it holds) over. Its head
/// catches the debris it comes to within [reach] of its own line and
/// carries it in front, a little heap ([held]); debris pushed over the
/// moss's edge (a side, the back or the front) is swept off
/// ([Litter.push]). Let go while pulling at least [flickSpeed], what it
/// holds slides on and slows ([friction]); anything that comes to rest
/// within [edgeZone] of an edge slides off. All in art pixels and seconds.
class Rake {
  Rake(this.litter, this.taken, {bool Function(Offset)? combs})
    : combs = combs ?? MossEdges.contains;

  final Litter litter;

  /// The plots with plants on them, for [Litter.push].
  final Set<String> Function() taken;

  /// Whether the tines comb the moss at a point: on the moss, and not on
  /// a prop (a rock or the log isn't combed).
  final bool Function(Offset) combs;

  /// Where its tines' tips lie across its way, from its head's: they comb
  /// a furrow each. [RakeSprite] draws its tines from them.
  static const tines = [-9, -4, 0, 4, 9];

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
  /// [vertical]ly or not.
  static Offset tineAt(Offset head, int across, {required bool vertical}) =>
      vertical
      ? head.translate(across.toDouble(), 0)
      : head.translate(0, across.toDouble());

  /// Forgets furrows that have fluffed back up by [now].
  void fluff(double now) {
    _furrows.removeWhere((f) => now - f.at >= furrowLife);
  }

  /// When it last turned round (the scene's seconds), for its little hop.
  double? get turnedAt => _turnedAt;
  double? _turnedAt;

  /// The slowest flick (art pixels a second) that launches what it holds
  /// up into the air and off the edge, rather than sliding it.
  static const launchSpeed = 260.0;

  /// How far behind the finger the head trails: about a fingertip, so the
  /// head and what it holds show beside the finger, not under it.
  static const lift = 16.0;

  /// How far either side of its own line the head catches debris: the
  /// head's half-length. More than a plot's litter spreads (one stroke
  /// along its foot takes it all), so a fingertip a few points off still
  /// catches it (an art pixel is a point or so on a phone).
  static const reach = 9.0;

  /// How far in front of the head the debris it carries sits.
  static const front = 2.0;

  /// How far the finger goes back the other way before the rake turns
  /// round.
  static const turnAfter = 6.0;

  /// The slowest pull (art pixels a second) that, let go of, flicks what
  /// the rake holds on.
  static const flickSpeed = 90.0;

  /// How fast flicked debris slows, in art pixels a second each second.
  static const friction = 360.0;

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

  /// Where the finger is, while it's on the moss; null otherwise.
  Offset? get finger => _finger;
  Offset? _finger;

  /// Whether it pulls up and down (its head above or below the finger)
  /// rather than sideways. Set by the first move of a stroke.
  bool get vertical => _vertical;
  bool _vertical = false;

  /// Which way along its axis it pulls: 1 to the right (or down, toward
  /// the front), -1 to the left (or up, toward the back).
  double get facing => _facing;
  double _facing = 1;
  bool _facingSet = false;

  /// The way it pulls, a unit step: its head trails the finger the other
  /// way.
  Offset get way => _vertical ? Offset(0, _facing) : Offset(_facing, 0);

  /// How far [o] goes along its axis, and across it.
  double _along(Offset o) => _vertical ? o.dy : o.dx;
  double _across(Offset o) => _vertical ? o.dx : o.dy;

  /// [along] its axis and [across] it, as a point.
  Offset _point(double along, double across) =>
      _vertical ? Offset(across, along) : Offset(along, across);

  /// Where its head is: [lift] behind the finger.
  Offset? get head {
    final f = _finger;
    return f == null ? null : f - way * lift;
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
    _back = _sinceTick = _speed = 0;
    _unset = Offset.zero;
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
    if (!_facingSet) {
      // Its way is the first pixel it goes, however slowly: along the
      // axis it went further on.
      _unset += to - from;
      if (_unset.distance < 1) return RakeStep.none;
      _vertical = _unset.dy.abs() > _unset.dx.abs();
      _facing = _along(_unset).sign;
      _facingSet = true;
      // Laid down where the finger first was, pointing its way.
    }
    final d = _along(to - from);
    if (dt > 0) {
      final t = math.min(1.0, dt / 0.05);
      _speed += (d / dt * _facing - _speed) * t;
    }
    if (d * _facing < 0) {
      _back += d.abs();
      if (_back >= turnAfter) {
        // Turned round: the head is now on the finger's other side, and
        // what it held is behind it.
        _facing = -_facing;
        _speed = -_speed;
        _back = 0;
        _held.clear();
        _finger = to;
        _turnedAt = now;
        return RakeStep.none;
      }
    } else if (d * _facing > 0) {
      _back = 0;
    }
    final h0 = head!;
    _finger = to;
    final h1 = head!;
    _comb(h0, h1, now);
    return _push(h0, h1);
  }

  /// Combs furrows from [h0] to [h1], a point per art pixel, if it went
  /// its way.
  void _comb(Offset h0, Offset h1, double now) {
    final ahead = _along(h1 - h0) * _facing;
    if (ahead <= 0) return;
    final steps = ahead.ceil();
    for (var i = 1; i <= steps; i++) {
      final p = Offset.lerp(h0, h1, i / steps)!;
      final head = Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
      if (_furrows.isNotEmpty && _furrows.last.head == head) continue;
      if (!tines.any((t) => combs(tineAt(head, t, vertical: _vertical)))) {
        continue;
      }
      _furrows.add((head: head, at: now, vertical: _vertical));
    }
    if (_furrows.length > maxFurrowPoints) {
      _furrows.removeRange(0, _furrows.length - maxFurrowPoints);
    }
  }

  RakeStep _push(Offset h0, Offset h1) {
    final ahead = _along(h1 - h0) * _facing;
    final across = _across(h1 - h0);
    final a1 = _along(h1), c1 = _across(h1);
    // Catch what the head comes to on its line.
    if (ahead > 0) {
      for (final d in litter.pieces) {
        if (_held.contains(d.id) || _slides.containsKey(d.id)) continue;
        if ((_across(d.at) - c1).abs() > reach) continue;
        final behindOld = (_along(d.at) - _along(h0)) * _facing < -1;
        final farAhead = (_along(d.at) - a1) * _facing >= front;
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
      final edge = a1 + _facing * (front + k % 3);
      final along = (_along(d.at) - edge) * _facing < 0 ? edge : _along(d.at);
      final over = (_across(d.at) + across).clamp(c1 - reach, c1 + reach);
      final to = _point(along, over);
      if (to == d.at) continue;
      final r = litter.push(id, to, taken);
      cleared.addAll(r.cleared);
      if (r.swept) {
        _held.remove(id);
        swept++;
      }
    }
    _sinceTick += (h1 - h0).distance;
    final spacing = tickSpacing(_held.length);
    final tick = _sinceTick >= spacing;
    if (tick) _sinceTick %= spacing;
    return RakeStep(swept: swept, cleared: cleared, tick: tick);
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
    _speed = 0;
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
  RakeStep update(double dt) {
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
