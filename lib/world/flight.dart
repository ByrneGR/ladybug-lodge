import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';
import 'terrarium_map.dart';

/// One flight from one spot on the ground to another: it opens its shell
/// and unfolds its wings ([CritterPose.liftoff]), rises into the air,
/// flutters across in a gentle arc, settles down and folds its wings away
/// again (the liftoff frames backwards).
///
/// Where it is has two parts: [at], the point on the ground under it (what
/// it sorts, hazes and casts its shadow by, like a critter walking), and
/// [lift], how high above that it is, in art pixels. The ground point eases
/// from [from] to [to] along a curve that sways forward or back in the jar
/// ([sway]) but always moves the same way sideways, so it never has to
/// turn round in the air. Its height rises to [cruise] and falls back,
/// with a flutter on top ([bob]). Its wings beat at their own pace
/// ([beatRate]), however fast it's going.
///
/// It clears the hills ([hills]): wherever the ground under it passes a
/// hill's front ([Occluder.baseY]), which is where it starts sorting in
/// front of the hill or behind it, it's drawn above that hill's outline,
/// so it never pops in front of a hill it was behind, or behind one it was
/// in front of. Where that's near the start, it climbs straight up first
/// ([climb]); near the end, it comes in high and settles straight down
/// ([settle]), so landing behind a hill, it drops down behind it.
class Flight {
  Flight({
    required this.from,
    required this.to,
    required Facing facing,
    math.Random? random,
    this.hills = const [],
    this.reach = 11,
  }) : facing = _facingFor(from, to, facing) {
    final r = random ?? math.Random();
    final distance = (to - from).distance;
    duration = math.max(minAirTime, distance / speed);
    cruise = (cruiseFor.$1 + distance * cruisePerPixel).clamp(
      cruiseFor.$1,
      cruiseFor.$2,
    );
    _sway = (r.nextDouble() * 2 - 1) * sway;
    _bobPhase = r.nextDouble() * 2 * math.pi;
    _clearHills();
    climbTime = climb > 0 ? math.max(minClimbTime, climb / climbSpeed) : 0;
    settleTime = settle > 0 ? math.max(minClimbTime, settle / climbSpeed) : 0;
  }

  final Offset from, to;

  /// The way it faces the whole flight: the way it's going sideways, or
  /// the way it already faced if it's going almost straight up or down
  /// the jar.
  final Facing facing;

  /// The hills and rocks it must clear (`TerrariumMap.occluders`).
  final List<Occluder> hills;

  /// How far it reaches either side of its feet, in art pixels: the
  /// columns it must be clear of a hill's outline over.
  final double reach;

  /// How long each takeoff frame shows (landing the same, backwards).
  static const liftoffHold = 0.14;

  /// Its speed over the ground, in art pixels a second (walking is 9), and
  /// the shortest time it spends crossing.
  static const speed = 24.0;
  static const minAirTime = 1.4;

  /// How high it flies, in art pixels: higher the further it goes, within
  /// these.
  static const cruiseFor = (12.0, 22.0);
  static const cruisePerPixel = 0.12;

  /// How fast it climbs straight up before crossing, or settles straight
  /// down after, to clear a hill, in art pixels a second, and the shortest
  /// time either takes.
  static const climbSpeed = 18.0;
  static const minClimbTime = 0.4;

  /// How far above a hill's outline it stays where it crosses the hill's
  /// front, in art pixels (more than its flutter).
  static const clearance = 2.0;

  /// How far the ground under it may bow forward or back in the jar
  /// between its ends, in art pixels at most (random each flight).
  static const sway = 8.0;

  /// The flutter on its height: how far, in art pixels, and how fast, in
  /// rises a second.
  static const bob = 1.5;
  static const bobRate = 1.7;

  /// Wing beats a second: each beat shows every [CritterPose.fly] frame.
  static const beatRate = 5.0;

  /// Seconds crossing (the ground under it moving from [from] to [to]).
  late final double duration;

  /// Its height at the top of the arc, over the line from [climb] to
  /// [settle], in art pixels.
  late final double cruise;

  /// How high it climbs straight up from [from] before setting off, and
  /// how high over [to] it settles straight down from, in art pixels: 0
  /// unless a hill near that end needs it.
  double climb = 0, settle = 0;

  /// Seconds climbing and settling.
  late final double climbTime, settleTime;

  late final double _sway;
  late final double _bobPhase;

  double _t = 0;

  static Facing _facingFor(Offset from, Offset to, Facing facing) {
    final dx = to.dx - from.dx;
    if (dx.abs() < 2) return facing;
    return dx > 0 ? Facing.right : Facing.left;
  }

  static const _takeoff = liftoffHold * 2;

  /// Seconds in the air: climbing, crossing and settling.
  double get airTime => climbTime + duration + settleTime;

  /// Seconds from setting off to having landed.
  double get totalTime => _takeoff + airTime + _takeoff;

  bool get done => _t >= totalTime;

  double get _air => _t - _takeoff;

  /// In the air (not opening up or folding away on the ground).
  bool get airborne => _air > 0 && _air < airTime;

  /// How far it's crossed, 0 to 1 (0 while it climbs, 1 as it settles).
  double get progress => ((_air - climbTime) / duration).clamp(0.0, 1.0);

  /// Moves on by [dt] seconds.
  void update(double dt) => _t = math.min(totalTime, _t + dt);

  /// The frame it shows now.
  CritterPose get pose {
    if (_t < liftoffHold) return CritterPose.liftoff0;
    if (_t < _takeoff) return CritterPose.liftoff1;
    final landed = _air - airTime;
    if (landed >= liftoffHold) return CritterPose.liftoff0;
    if (landed >= 0) return CritterPose.liftoff1;
    final beat = (_air * beatRate * CritterPose.fly.length).floor();
    return CritterPose.fly[beat % CritterPose.fly.length];
  }

  static double _smooth(double s) => s * s * (3 - 2 * s);

  /// The point on the ground under it, [s] of the way across.
  Offset groundAt(double s) {
    final e = _smooth(s);
    // Bowed forward or back in the jar (rows only, so it never goes the
    // other way sideways), most in the middle.
    return Offset.lerp(from, to, e)! + Offset(0, _sway * 4 * e * (1 - e));
  }

  /// The arc's share of [cruise], [s] of the way across: rising quickly
  /// and settling gently.
  static double _arc(double s) =>
      math.pow(math.sin(math.pi * s), 0.6).toDouble();

  /// Its height crossing, [s] of the way, without the flutter.
  double heightAt(double s) => climb * (1 - s) + settle * s + cruise * _arc(s);

  /// The point on the ground under it, in art pixels.
  Offset get at => groundAt(progress);

  /// How high it is over [at], in art pixels: 0 on the ground, climbing
  /// to [climb], up to [cruise] (over the line from [climb] to [settle])
  /// in the middle of its crossing with a flutter, and settling from
  /// [settle].
  double get lift {
    if (!airborne) return 0;
    final air = _air;
    if (air < climbTime) return climb * _smooth(air / climbTime);
    final settling = air - climbTime - duration;
    if (settling > 0) return settle * (1 - _smooth(settling / settleTime));
    final s = progress;
    final flutter =
        bob * math.sin(2 * math.pi * bobRate * air + _bobPhase) * _arc(s);
    return math.max(0, heightAt(s) + flutter);
  }

  /// Raises [climb] and [settle] just enough that wherever the ground under
  /// it crosses a hill's front, it's drawn [clearance] above the hill's
  /// outline in every column it reaches over. A crossing in the first half
  /// is cleared by climbing first, one in the second by settling.
  void _clearHills() {
    const samples = 240;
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
    for (var pass = 0; pass < 3; pass++) {
      for (final (s, need) in needs) {
        final short = need - heightAt(s);
        if (short <= 0) continue;
        if (s < 0.5) {
          climb += short / (1 - s);
        } else {
          settle += short / s;
        }
      }
    }
  }
}
