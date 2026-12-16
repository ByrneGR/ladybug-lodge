import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'terrarium_map.dart';

/// The ball (`docs/food-loop-plan.md`): the first toy, free, lying loose on
/// the moss (no plot). The player flicks it ([flick]); it rolls, slowing
/// by [friction], bouncing off the moss's edges, the walls ([Occluder]s)
/// and plants' stems ([plantReach]); a bug that wants to play walks over
/// and nudges it on ([nudge]), hopping it up a little. A few nudges are a
/// game, which fills a block of Happy ([BallGame]).
///
/// All in art pixels and seconds. [at] is the point on the moss under it;
/// [height] is how far it's hopped up off it.
class Ball {
  Ball(this.at);

  /// Where it lies on the moss.
  Offset at;

  /// How fast it's rolling, art pixels a second.
  Offset velocity = Offset.zero;

  /// How far up it's hopped, and how fast it's rising.
  double height = 0, rise = 0;

  /// How far it has rolled in all, for its spin.
  double rolled = 0;

  /// Its radius on the moss.
  static const radius = 5.0;

  /// How far in from the moss's edges it keeps.
  static const margin = radius + 2;

  /// How quickly it slows: its speed shrinks by e each 1/[friction]
  /// seconds.
  static const friction = 1.4;

  /// Under this speed it stops.
  static const stopSpeed = 4.0;

  /// The fastest a flick sends it.
  static const fastest = 240.0;

  /// The share of its speed a bounce keeps.
  static const bounciness = 0.7;

  /// How close to a plant's foot it bounces off its stems.
  static const plantReach = 10.0;

  /// Its fall, art pixels a second squared, when hopped up.
  static const gravity = 260.0;

  /// Whether it's rolling or in the air.
  bool get moving => velocity.distance > 0 || height > 0 || rise != 0;

  /// Flicked at [v] (art pixels a second; capped at [fastest]).
  void flick(Offset v) {
    final speed = v.distance;
    velocity = speed > fastest ? v / speed * fastest : v;
  }

  /// Nudged on by a bug at [from]: off away from it, toward [toward] if
  /// given, at [speed], with a hop [up] high.
  void nudge(
    Offset from, {
    Offset? toward,
    double speed = 90,
    double up = 6,
    math.Random? random,
    double wobble = 0.6,
  }) {
    var way = toward != null ? toward - at : at - from;
    if (way.distance < 0.01) way = const Offset(0, 1);
    // A little off straight, so it's never quite the same twice.
    final off = ((random ?? math.Random()).nextDouble() - 0.5) * wobble;
    final angle = math.atan2(way.dy, way.dx) + off;
    velocity = Offset(math.cos(angle), math.sin(angle)) * speed;
    rise = math.sqrt(2 * gravity * up);
  }

  /// Rolls on [dt]: slowing, bouncing off the moss's edges, [walls] and
  /// [plants] (their feet). Returns whether it bounced off anything.
  bool update(
    double dt, {
    List<Occluder> walls = const [],
    List<Offset> plants = const [],
  }) {
    // Its hop.
    if (height > 0 || rise > 0) {
      rise -= gravity * dt;
      height += rise * dt;
      if (height <= 0) {
        height = 0;
        // A little second bounce, then down.
        rise = rise.abs() > 40 ? rise.abs() * 0.35 : 0;
      }
    }
    final speed = velocity.distance;
    if (speed == 0) return false;
    final slowed = speed * math.exp(-friction * dt);
    if (slowed < stopSpeed) {
      velocity = Offset.zero;
      return false;
    }
    velocity = velocity / speed * slowed;
    final was = at;
    var next = at + velocity * dt;
    var vx = velocity.dx, vy = velocity.dy;
    var bounced = false;
    // The moss's back and front.
    final back = MossEdges.back + margin, front = MossEdges.front - margin;
    if (next.dy < back) {
      next = Offset(next.dx, back);
      vy = vy.abs() * bounciness;
      bounced = true;
    } else if (next.dy > front) {
      next = Offset(next.dx, front);
      vy = -vy.abs() * bounciness;
      bounced = true;
    }
    // Its sides.
    final left = MossEdges.leftAt(next.dy) + margin;
    final right = MossEdges.rightAt(next.dy) - margin;
    if (next.dx < left) {
      next = Offset(left, next.dy);
      vx = vx.abs() * bounciness;
      bounced = true;
    } else if (next.dx > right) {
      next = Offset(right, next.dy);
      vx = -vx.abs() * bounciness;
      bounced = true;
    }
    // The walls: it can't roll into one; it bounces back the way it came
    // across them.
    for (final w in walls) {
      if (!w.contains(next)) continue;
      next = Offset(next.dx, was.dy);
      vy = -vy * bounciness;
      if (w.contains(next)) {
        next = was;
        vx = -vx * bounciness;
      }
      bounced = true;
    }
    // Plants' stems.
    for (final p in plants) {
      final gap = next - p;
      final d = gap.distance;
      if (d >= plantReach) continue;
      final n = d < 0.01 ? const Offset(0, 1) : gap / d;
      next = p + n * plantReach;
      final along = vx * n.dx + vy * n.dy;
      if (along < 0) {
        vx -= (1 + bounciness) * along * n.dx;
        vy -= (1 + bounciness) * along * n.dy;
      }
      bounced = true;
    }
    velocity = Offset(vx, vy);
    rolled += (next - at).distance;
    at = next;
    return bounced;
  }
}

/// A bug's game of ball: [nudges] of it, each [nudgesFor] the bug walking
/// over and nudging it on, fill a block of Happy; then it rests [rest]
/// (`Nursling.rested`) before it plays again.
abstract final class BallGame {
  /// Nudges a game.
  static const nudges = 3;

  /// How long between games, while the jar is open.
  static const rest = Duration(seconds: 45);

  /// How near the ball a bug's feet must be to nudge it.
  static const reach = 50.0;

  /// How long after a flick (or a nudge) bugs still want to chase it.
  static const playFor = 10.0;

  /// How long a bug tries to get to it before giving up.
  static const chaseFor = 9.0;

  /// How far a nudge sends it, at least and at most: to a spot a bug can
  /// stand by.
  static const near = 40.0, far = 110.0;
}
