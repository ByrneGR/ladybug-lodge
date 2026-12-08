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
/// launched off the side ([Rake.launchSpeed]), already gone from the moss,
/// with how fast each left (art pixels a second, sideways), and the plots
/// that left bare.
class RakeRelease {
  const RakeRelease({this.launched = const [], this.cleared = const []});

  final List<({Debris debris, double speed})> launched;
  final List<String> cleared;

  static const none = RakeRelease();
}

/// Where the rake's tines combed the moss, and when ([Rake.furrows]).
typedef FurrowPoint = ({Offset head, double at});

/// A pull rake on the moss, after v1's: it lies flat, the finger holding
/// its handle and its head trailing [lift] behind, tines toward the finger.
/// It pulls sideways only ([facing]); it turns round only once the finger
/// has gone [turnAfter] the other way, and moving up or down just carries
/// it (and what it holds) to another row. Its head catches the debris it
/// comes to within [reach] rows of its own and carries it in front, a
/// little heap ([held]); debris pushed over the moss's side is swept off
/// ([Litter.push]). Let go while pulling at least [flickSpeed], what it
/// holds slides on and slows ([friction]); anything that comes to rest
/// within [edgeZone] of a side slides off. All in art pixels and seconds.
class Rake {
  Rake(this.litter, this.taken, {bool Function(Offset)? combs})
    : combs = combs ?? MossEdges.contains;

  final Litter litter;

  /// The plots with plants on them, for [Litter.push].
  final Set<String> Function() taken;

  /// Whether the tines comb the moss at a point: on the moss, and not on
  /// a prop (a rock or the log isn't combed).
  final bool Function(Offset) combs;

  /// The rows of its tines' tips, from its head's: they comb a furrow
  /// each. [RakeSprite] draws its tines from them.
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

  /// Where its head combed the moss, a point per art pixel it went, oldest
  /// first: its [tines] comb a furrow along each, so its furrows run the
  /// way it pulled. Moving up, down or back combs nothing.
  List<FurrowPoint> get furrows => _furrows;
  final _furrows = <FurrowPoint>[];

  /// Forgets furrows that have fluffed back up by [now].
  void fluff(double now) {
    _furrows.removeWhere((f) => now - f.at >= furrowLife);
  }

  /// When it last turned round (the scene's seconds), for its little hop.
  double? get turnedAt => _turnedAt;
  double? _turnedAt;

  /// The slowest flick (art pixels a second) that launches what it holds
  /// up into the air and off the side, rather than sliding it.
  static const launchSpeed = 260.0;

  /// How far behind the finger the head trails: about a fingertip, so the
  /// head and what it holds show beside the finger, not under it.
  static const lift = 16.0;

  /// How many rows above and below its own the head catches debris: the
  /// head's half-length. More than a plot's litter spreads (one stroke
  /// along its foot takes it all), so a fingertip a few points off still
  /// catches it (an art pixel is a point or so on a phone).
  static const reach = 9.0;

  /// How far in front of the head the debris it carries sits.
  static const front = 2.0;

  /// How far the finger goes the other way before the rake turns round.
  static const turnAfter = 6.0;

  /// The slowest pull (art pixels a second) that, let go of, flicks what
  /// the rake holds on.
  static const flickSpeed = 90.0;

  /// How fast flicked debris slows, in art pixels a second each second.
  static const friction = 360.0;

  /// Debris coming to rest this close to the moss's side slides off.
  static const edgeZone = 8.0;

  /// How fast debris near a side slides off it.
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

  /// Which way it pulls: 1 to the right (its head left of the finger), -1
  /// to the left. Set by the first sideways move of a stroke.
  double get facing => _facing;
  double _facing = 1;
  bool _facingSet = false;

  /// Where its head is: [lift] behind the finger.
  Offset? get head {
    final f = _finger;
    return f == null ? null : f - Offset(_facing * lift, 0);
  }

  /// The pieces it carries, in the order it caught them.
  List<int> get held => List.unmodifiable(_held);
  final _held = <int>[];

  /// How fast the finger moves sideways, in art pixels a second, smoothed.
  double get speed => _speed;
  double _speed = 0;
  double? _movedAt;

  double _back = 0, _sinceTick = 0, _unset = 0;

  /// The pieces sliding on after a flick, and how fast (signed).
  final _slides = <int, double>{};

  /// Whether anything is still sliding.
  bool get sliding => _slides.isNotEmpty;

  /// The finger touches the moss at [at] at [now] (seconds).
  void start(Offset at, double now) {
    _finger = at;
    _held.clear();
    _facingSet = false;
    _back = _sinceTick = _speed = _unset = 0;
    _movedAt = now;
  }

  /// The finger moves to [to] at [now] (seconds): the head follows, turns
  /// round if it's plainly going the other way, and pushes what's in front
  /// of it.
  RakeStep move(Offset to, double now) {
    final from = _finger;
    if (from == null) return RakeStep.none;
    final dx = to.dx - from.dx;
    final dt = now - (_movedAt ?? now);
    _movedAt = now;
    if (dt > 0) {
      final t = math.min(1.0, dt / 0.05);
      _speed += (dx / dt - _speed) * t;
    }
    if (!_facingSet) {
      // Its way is the first pixel it goes sideways, however slowly.
      _unset += dx;
      if (_unset.abs() < 1) {
        _finger = Offset(from.dx, to.dy);
        return RakeStep.none;
      }
      _facing = _unset.sign;
      _facingSet = true;
      _finger = from;
    } else if (_facingSet && dx * _facing < 0) {
      _back += dx.abs();
      if (_back >= turnAfter) {
        // Turned round: the head is now on the finger's other side, and
        // what it held is behind it.
        _facing = -_facing;
        _back = 0;
        _held.clear();
        _finger = to;
        _turnedAt = now;
        return RakeStep.none;
      }
    } else if (dx * _facing > 0) {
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
    final ahead = (h1.dx - h0.dx) * _facing;
    if (ahead <= 0) return;
    final steps = ahead.ceil();
    for (var i = 1; i <= steps; i++) {
      final p = Offset.lerp(h0, h1, i / steps)!;
      final head = Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
      if (_furrows.isNotEmpty && _furrows.last.head == head) continue;
      if (!combs(head)) continue;
      _furrows.add((head: head, at: now));
    }
    if (_furrows.length > maxFurrowPoints) {
      _furrows.removeRange(0, _furrows.length - maxFurrowPoints);
    }
  }

  RakeStep _push(Offset h0, Offset h1) {
    final ahead = (h1.dx - h0.dx) * _facing;
    final dy = h1.dy - h0.dy;
    // Catch what the head comes to on its row.
    if (ahead > 0) {
      for (final d in litter.pieces) {
        if (_held.contains(d.id) || _slides.containsKey(d.id)) continue;
        if ((d.at.dy - h1.dy).abs() > reach) continue;
        final behindOld = (d.at.dx - h0.dx) * _facing < -1;
        final farAhead = (d.at.dx - h1.dx) * _facing >= front;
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
      // Heaped in front of the head, a pixel or two deep, and carried up
      // or down with it, never out of its reach.
      final edge = h1.dx + _facing * (front + k % 3);
      final x = (d.at.dx - edge) * _facing < 0 ? edge : d.at.dx;
      final y = (d.at.dy + dy).clamp(h1.dy - reach, h1.dy + reach);
      final to = Offset(x, y);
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
  /// of a side slides off. At [launchSpeed] or more, if it may [launch]
  /// (not with Reduce Motion), it's launched off the side instead, gone
  /// from the moss at once ([RakeRelease]).
  RakeRelease release({bool launch = true}) {
    final flick = _speed * _facing >= flickSpeed;
    final launching = launch && _speed * _facing >= launchSpeed;
    final launched = <({Debris debris, double speed})>[];
    final cleared = <String>[];
    final taken = this.taken();
    for (final id in _held) {
      final d = litter.piece(id);
      if (d == null) continue;
      if (launching) {
        final far = Offset(_facing * 1e4, d.at.dy);
        final r = litter.push(id, far, taken);
        cleared.addAll(r.cleared);
        launched.add((debris: d, speed: _speed));
      } else if (flick) {
        _slides[id] = _speed;
      } else if (_nearSide(d) case final side?) {
        _slides[id] = side * slideOff;
      }
    }
    _held.clear();
    _finger = null;
    _movedAt = null;
    _speed = 0;
    return RakeRelease(launched: launched, cleared: cleared);
  }

  /// Which side of the moss [d] lies within [edgeZone] of: -1 left, 1
  /// right, or null.
  static double? _nearSide(Debris d) {
    if (d.at.dx - MossEdges.leftAt(d.at.dy) < edgeZone) return -1;
    if (MossEdges.rightAt(d.at.dy) - d.at.dx < edgeZone) return 1;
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
      var v = _slides[id]!;
      if (d == null) {
        _slides.remove(id);
        continue;
      }
      final r = litter.push(id, d.at.translate(v * dt, 0), taken);
      cleared.addAll(r.cleared);
      if (r.swept) {
        _slides.remove(id);
        swept++;
        continue;
      }
      final slowed = v.abs() - friction * dt;
      if (slowed > 0) {
        _slides[id] = v.sign * slowed;
        continue;
      }
      _slides.remove(id);
      // Come to rest by a side: it slides off.
      final side = _nearSide(litter.piece(id)!);
      if (side != null) _slides[id] = side * slideOff;
    }
    return RakeStep(swept: swept, cleared: cleared);
  }
}
