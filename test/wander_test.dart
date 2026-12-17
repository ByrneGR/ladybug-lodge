import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/idle.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

void main() {
  const map = TerrariumMap.planter;
  const dt = 1 / 60;

  test('corners are rounded, and the ends stay put', () {
    const points = [Offset(0, 0), Offset(20, 0), Offset(20, 20)];
    final smooth = Wander.smooth(points);
    expect(smooth.first, points.first);
    expect(smooth.last, points.last);
    expect(smooth.length, greaterThan(points.length));
    // It cuts the corner rather than going through it.
    expect(smooth, isNot(contains(points[1])));
    final corner = smooth.map((p) => (p - points[1]).distance).reduce(math.min);
    expect(corner, greaterThan(2));
    // A straight line stays straight.
    expect(Wander.smooth(const [Offset(0, 0), Offset(9, 3)]), const [
      Offset(0, 0),
      Offset(9, 3),
    ]);
    expect(Wander.pointAlong(points, 25), const Offset(20, 5));
    expect(Wander.pointAlong(points, 99), points.last);
  });

  test('it rests, then walks to another node and rests there', () {
    // On foot (flights are tested in flight_test.dart).
    final w = Wander(
      map: map,
      node: 'middleWest',
      random: math.Random(5),
      canFly: false,
    );
    expect(w.walking, isFalse);
    expect(w.at, map.node('middleWest').at);
    var t = 0.0;
    while (!w.walking && t < 30) {
      w.update(dt);
      t += dt;
      if (!w.walking) expect(CritterPose.walk, isNot(contains(w.pose)));
    }
    expect(w.walking, isTrue, reason: 'it sets off within a rest');
    expect(t, lessThanOrEqualTo(Wander.restFor.$2 + 1));
    final goal = w.goal!;
    expect(goal, isNot('middleWest'));
    for (var t = 0.0; w.walking && t < 60; t += dt) {
      w.update(dt);
    }
    expect(w.walking, isFalse);
    expect(w.at, map.node(goal).at);
    expect(w.node, goal);
    expect(CritterPose.walk, isNot(contains(w.pose)));
  });

  test('sent off again mid-walk, it carries on from where it is, not back '
      'from where it set off', () {
    // Its longest walk from here.
    final goal = map.nodes
        .map((n) => n.id)
        .reduce(
          (a, b) =>
              (map.route('middleWest', a)?.length ?? 0) >=
                  (map.route('middleWest', b)?.length ?? 0)
              ? a
              : b,
        );
    final route = map.route('middleWest', goal)!;
    expect(route.length, greaterThanOrEqualTo(5));
    final whole = Wander.lengthOf(map.pathOf(route));
    // Sent on to the same place again (as chasing a ball does), or back to
    // a node it already passed.
    for (final back in [false, true]) {
      final w = Wander(map: map, node: 'middleWest', random: math.Random(1))
        ..walkTo(goal, pauses: false);
      var walked = 0.0;
      var last = w.at;
      // Most of the way along.
      while (walked < whole * 0.6) {
        w.update(dt);
        walked += (w.at - last).distance;
        last = w.at;
      }
      expect(w.walking, isTrue);
      final again = back ? route[2] : goal;
      final most = back ? walked : whole - walked + 12;
      final way = w.wayTo(again)!;
      expect(way.first, w.at);
      expect(Wander.lengthOf(way), lessThan(most), reason: again);
      w.walkTo(again, pauses: false);
      var more = 0.0;
      for (var t = 0.0; t < 60 && w.walking; t += dt) {
        w.update(dt);
        more += (w.at - last).distance;
        last = w.at;
      }
      expect(w.node, again);
      expect(more, lessThan(most), reason: again);
    }
  });

  test('it glides, easing in and out, its legs keeping pace', () {
    final w = Wander(map: map, node: 'middleWest', random: math.Random(1))
      ..walkTo('middle', pauses: false);
    final speeds = <double>[];
    var travelled = 0.0, frames = 0;
    var last = w.at, lastPose = w.pose;
    while (w.walking) {
      w.update(dt);
      final moved = (w.at - last).distance;
      // Never a jump: at most its top speed for one frame.
      expect(moved, lessThanOrEqualTo(Wander.fastest * dt + 1e-9));
      travelled += moved;
      if (w.walking) {
        speeds.add(w.velocity);
        if (w.pose != lastPose) frames++;
      }
      last = w.at;
      lastPose = w.pose;
    }
    // Starts slow, gets up to speed, ends slow.
    expect(speeds.first, lessThan(Wander.speed / 2));
    // At its own pace for this walk.
    expect(
      speeds.reduce(math.max),
      inInclusiveRange(
        Wander.speed * Wander.paceRange.$1,
        Wander.speed * Wander.paceRange.$2,
      ),
    );
    expect(speeds.last, lessThan(Wander.speed / 2));
    // One walk frame per stride covered, give or take the last.
    expect(frames, closeTo(travelled / Wander.stride, 1.5));
    expect(w.at, map.node('middle').at);
  });

  test('it faces the way it goes, but not on a path mostly up the jar', () {
    final w = Wander(map: map, node: 'middleWest', random: math.Random(1))
      ..walkTo('middle', pauses: false);
    w.update(0.5);
    expect(w.facing, Facing.right);
    final back = Wander(map: map, node: 'middle', random: math.Random(1))
      ..walkTo('middleWest', pauses: false);
    for (var t = 0.0; t < 0.5; t += dt) {
      back.update(dt);
    }
    expect(back.facing, Facing.left);
    // On to leftBend, still left; then down to the stairs' top, which runs
    // straight down: facing left first, it keeps facing left.
    for (var t = 0.0; back.walking; t += dt) {
      back.update(dt);
    }
    back.walkTo('leftBend', pauses: false);
    for (var t = 0.0; back.walking; t += dt) {
      back.update(dt);
    }
    expect(back.facing, Facing.left);
    back.walkTo('lowerStairsTop', pauses: false);
    final d = map.node('lowerStairsTop').at - map.node('leftBend').at;
    expect(d.dx.abs(), lessThan(d.distance * 0.9));
    back.update(0.3);
    if (d.dx.abs() < Wander.turnShare * d.distance) {
      expect(back.facing, Facing.left);
    }
  });

  test('it never walks backwards', () {
    // A spread of walks, down the stairs among them: it hardly ever goes
    // the other way from where it faces (a pixel or few in a bend).
    final nodes = map.nodes.toList();
    final walks = [
      ('upperStairsTop', 'r4c3Right'),
      for (var i = 0; i < nodes.length; i += 3)
        for (var j = 1; j < nodes.length; j += 5)
          (nodes[i].id, nodes[(i + j) % nodes.length].id),
    ];
    var walked = 0;
    for (final (a, b) in walks) {
      if (a == b) continue;
      final w = Wander(map: map, node: a, random: math.Random(1))
        ..walkTo(b, pauses: false);
      if (!w.walking) continue;
      walked++;
      var back = 0.0, last = w.at;
      for (var t = 0.0; w.walking && t < 60; t += dt) {
        w.update(dt);
        final step = w.at - last;
        last = w.at;
        if (w.turning) continue;
        final along = w.facing == Facing.right ? step.dx : -step.dx;
        if (along < 0) back -= along;
      }
      expect(back, lessThan(4), reason: '$a to $b');
    }
    expect(walked, greaterThan(8));
  });

  test('turns are found where its way is plainly the other way', () {
    // Right, then a bend down (no turn), then back left.
    const path = [Offset(0, 0), Offset(10, 0), Offset(10, 10), Offset(0, 10)];
    final turns = Wander.turnsAlong(path, 30, Facing.right);
    expect(turns, hasLength(1));
    expect(turns.single.$2, Facing.left);
    // On the bend down, before it heads back.
    expect(turns.single.$1, inInclusiveRange(10, 20));
    // Facing left to start, it turns round first thing, then back.
    final first = Wander.turnsAlong(path, 30, Facing.left);
    expect(first.map((t) => t.$2), [Facing.right, Facing.left]);
    expect(first.first.$1, 0);
  });

  test('it slows to a stop to turn round, turns, and eases off', () {
    // Somewhere on the paths it turns round mid-walk: find a walk that does.
    Wander? w;
    for (final a in map.nodes) {
      for (final b in map.nodes) {
        if (a.id == b.id) continue;
        final c = Wander(map: map, node: a.id, random: math.Random(1))
          ..walkTo(b.id, pauses: false);
        if (!c.walking) continue;
        // Up to full speed first, then slowing into the turn.
        var top = 0.0, before = 0.0;
        for (var t = 0.0; c.walking && !c.turning; t += dt) {
          before = c.velocity;
          c.update(dt);
          top = math.max(top, c.velocity);
        }
        if (c.turning && top >= Wander.speed * Wander.paceRange.$1) {
          expect(before, lessThan(Wander.speed / 2), reason: '${a.id}-${b.id}');
          w = c;
        }
      }
    }
    expect(w, isNotNull, reason: 'some walk turns round on the way');
    // It stopped dead on the spot it turns, and stands still for the turn.
    final c = w!;
    final at = c.at, from = c.facing;
    expect(c.pose, CritterPose.rest);
    var held = 0.0;
    var flippedAt = -1.0;
    // It swings round through facing straight out (the middle half of the
    // turn), so the flip halfway doesn't show.
    final runs = <(CritterPose, double)>[(c.pose, 0)];
    while (c.turning) {
      c.update(dt);
      held += dt;
      expect(c.at, at);
      if (c.facing != from && flippedAt < 0) flippedAt = held;
      if (!c.turning) break;
      if (c.pose == runs.last.$1) {
        runs.last = (c.pose, runs.last.$2 + dt);
      } else {
        runs.add((c.pose, dt));
      }
      if (c.pose == CritterPose.front) {
        expect(
          held,
          inInclusiveRange(
            Wander.turnTime / 4 - dt,
            Wander.turnTime * 3 / 4 + dt,
          ),
        );
      }
    }
    expect(held, closeTo(Wander.turnTime, 2 * dt));
    expect(flippedAt, closeTo(Wander.turnTime / 2, 2 * dt));
    expect(
      [for (final r in runs) r.$1],
      [CritterPose.rest, CritterPose.front, CritterPose.rest],
    );
    // Each long enough to see.
    for (final (_, t) in runs.skip(1)) {
      expect(t, greaterThanOrEqualTo(IdleAnimation.minHold));
    }
    // Then it sets off gently the new way.
    c.update(dt);
    expect(c.velocity, lessThan(Wander.speed / 2));
    expect(c.facing, isNot(from));
  });

  test('resting, it glances the other way now and then, and back', () {
    var glances = 0;
    for (var seed = 0; seed < 10; seed++) {
      final w = Wander(map: map, node: 'middleWest', random: math.Random(seed));
      var was = w.glancing;
      final facing = w.facing;
      for (var t = 0.0; !w.travelling && t < 30; t += dt) {
        w.update(dt);
        if (w.glancing && !was) {
          glances++;
          expect(w.facing, isNot(facing));
          // Facing straight out for a beat as it swings round.
          expect(w.pose, CritterPose.front);
        }
        if (!w.glancing && was) expect(w.pose, CritterPose.front);
        if (!w.glancing) expect(w.facing, facing, reason: 'it looks back');
        was = w.glancing;
      }
      // Never sets off mid-glance.
      expect(w.glancing, isFalse);
    }
    expect(glances, greaterThan(3));
    // With Reduce Motion it doesn't.
    final still = Wander(
      map: map,
      node: 'middleWest',
      random: math.Random(1),
      reduceMotion: true,
    );
    for (var t = 0.0; !still.walking && t < 30; t += dt) {
      still.update(dt);
      expect(still.glancing, isFalse);
    }
  });

  test('it sometimes stops on the way, then sets off gently again', () {
    var paused = false;
    for (var seed = 0; seed < 20 && !paused; seed++) {
      final w = Wander(map: map, node: 'leftBend', random: math.Random(seed))
        ..walkTo('front');
      for (var t = 0.0; w.walking && t < 60; t += dt) {
        w.update(dt);
        if (w.pausing) {
          paused = true;
          expect(CritterPose.walk, isNot(contains(w.pose)));
          final at = w.at;
          while (w.pausing) {
            w.update(dt);
          }
          expect(w.velocity, lessThan(Wander.speed / 2));
          expect((w.at - at).distance, lessThan(Wander.speed * dt));
        }
      }
      expect(w.at, map.node('front').at);
    }
    expect(paused, isTrue);
  });

  test('with Reduce Motion it rests still, and still walks', () {
    final w = Wander(
      map: map,
      node: 'middleWest',
      random: math.Random(2),
      reduceMotion: true,
    );
    var walkedAt = -1.0;
    for (var t = 0.0; t < 40; t += 1 / 30) {
      w.update(1 / 30);
      if (w.walking) {
        walkedAt = t;
        break;
      }
      expect(w.pose, CritterPose.rest);
    }
    expect(walkedAt, greaterThan(0));
  });
}
