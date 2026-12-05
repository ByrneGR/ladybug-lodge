import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/flight.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';

void main() {
  const map = TerrariumMap.sunsetJar;
  const dt = 1 / 60;

  test('it opens up, flies over in an arc, and folds away on landing', () {
    const from = Offset(79, 181), to = Offset(152, 177);
    final f = Flight(
      from: from,
      to: to,
      facing: Facing.left,
      random: math.Random(1),
    );
    // It faces the way it's going, the whole way.
    expect(f.facing, Facing.right);
    expect(f.at, from);
    expect(f.lift, 0);
    expect(
      f.cruise,
      inInclusiveRange(Flight.cruiseFor.$1, Flight.cruiseFor.$2),
    );
    final poses = <CritterPose>[f.pose];
    var lastX = f.at.dx, top = 0.0, beats = 0;
    var lastPose = f.pose;
    while (!f.done) {
      f.update(dt);
      if (f.pose != poses.last) poses.add(f.pose);
      // Sideways it only ever goes one way.
      expect(f.at.dx, greaterThanOrEqualTo(lastX));
      lastX = f.at.dx;
      top = math.max(top, f.lift);
      if (f.airborne) {
        expect(f.pose.airborne, isTrue);
        if (f.pose != lastPose) beats++;
      } else {
        // On the ground, its height is the ground's.
        expect(f.lift, 0);
        expect(CritterPose.liftoff, contains(f.pose));
      }
      lastPose = f.pose;
    }
    expect(f.at, to);
    expect(f.lift, 0);
    // Opening up, the wing beat, then folding away backwards.
    expect(poses.take(3), [
      CritterPose.liftoff0,
      CritterPose.liftoff1,
      CritterPose.fly0,
    ]);
    expect(poses.skip(poses.length - 2), [
      CritterPose.liftoff1,
      CritterPose.liftoff0,
    ]);
    // Up near its cruising height, flutter and all.
    expect(top, greaterThan(f.cruise * 0.9));
    expect(top, lessThan(f.cruise + Flight.bob + 0.01));
    // Its wings beat at their own pace.
    final expected = f.airTime * Flight.beatRate * CritterPose.fly.length;
    expect(beats, closeTo(expected, 3));
  });

  test('it rises and falls gently, and flies higher the further it goes', () {
    final near = Flight(
      from: const Offset(60, 163),
      to: const Offset(79, 181),
      facing: Facing.right,
      random: math.Random(2),
    );
    final far = Flight(
      from: const Offset(24, 161),
      to: const Offset(163, 170),
      facing: Facing.right,
      random: math.Random(2),
    );
    expect(far.cruise, greaterThan(near.cruise));
    expect(near.duration, Flight.minAirTime);
    expect(far.duration, greaterThan(near.duration));
    // No sudden jumps in height.
    var last = 0.0;
    while (!far.done) {
      far.update(dt);
      expect((far.lift - last).abs(), lessThan(1.5));
      last = far.lift;
    }
  });

  test('it never passes a hill\'s front where it overlaps the hill', () {
    // Where the ground under it passes a hill's front, it goes from
    // sorting behind the hill to in front (or back): drawn over the hill's
    // outline there, it would pop through it.
    final height = testContent.critter('ladybug').grown.size.height;
    var climbs = 0;
    for (final a in map.nodes) {
      for (final b in map.nodes) {
        if (a == b) continue;
        for (var seed = 0; seed < 2; seed++) {
          final f = Flight(
            from: a.at,
            to: b.at,
            facing: Facing.right,
            random: math.Random(seed),
            hills: map.occluders,
          );
          if (f.climb > 0 || f.settle > 0) climbs++;
          var last = f.at;
          while (!f.done) {
            f.update(dt);
            final drawn = f.at - Offset(0, f.lift);
            for (final h in map.occluders) {
              if ((last.dy < h.baseY) == (f.at.dy < h.baseY)) continue;
              for (var dx = -f.reach; dx <= f.reach; dx++) {
                expect(
                  h.contains(drawn + Offset(dx, 0)),
                  isFalse,
                  reason: '${a.id} to ${b.id} over ${h.id}',
                );
              }
            }
            // Up high, it's still inside the glass.
            expect(
              TerrariumArt.glass.contains(drawn - Offset(0, height)),
              isTrue,
            );
            last = f.at;
          }
        }
      }
    }
    expect(climbs, greaterThan(10), reason: 'some flights must climb');
  });

  test('by a hill\'s foot, it climbs straight up first, and settles down', () {
    // middleWest is just in front of the center hill's foot: flying off
    // behind the hill, it must clear the hill before the ground under it
    // passes behind the hill's front.
    final nook = map.node('leftNook').at, mid = map.node('middleWest').at;
    final off = Flight(
      from: mid,
      to: nook,
      facing: Facing.left,
      random: math.Random(1),
      hills: map.occluders,
    );
    expect(off.climb, greaterThan(10));
    var last = 0.0;
    while (true) {
      off.update(dt);
      if (off.progress > 0) break;
      expect((off.at - mid).distance, lessThan(1e-9), reason: 'straight up');
      expect(off.lift, greaterThanOrEqualTo(last));
      last = off.lift;
    }
    expect(last, closeTo(off.climb, 0.5));

    final back = Flight(
      from: nook,
      to: mid,
      facing: Facing.right,
      random: math.Random(1),
      hills: map.occluders,
    );
    expect(back.settle, greaterThan(10));
    while (back.progress < 1) {
      back.update(dt);
    }
    last = back.lift;
    expect(last, greaterThan(10));
    while (!back.done) {
      back.update(dt);
      expect((back.at - mid).distance, lessThan(1e-9), reason: 'straight down');
      expect(back.lift, lessThanOrEqualTo(last));
      last = back.lift;
    }
    expect(last, 0);
  });

  test('its shadow is smaller and fainter the higher it flies', () {
    const shadow = FootShadow(halfWidth: 10, halfHeight: 2.5);
    final ground = shadow.raised(0);
    expect(ground.halfWidth, shadow.halfWidth);
    expect(ground.steps, shadow.steps);
    var last = ground;
    for (var lift = 2.0; lift <= 40; lift += 2) {
      final up = shadow.raised(lift);
      expect(up.halfWidth, lessThanOrEqualTo(last.halfWidth));
      expect(up.halfHeight, lessThanOrEqualTo(last.halfHeight));
      expect(up.steps, lessThanOrEqualTo(last.steps));
      expect(up.offset, shadow.offset, reason: 'still under it');
      last = up;
    }
    final high = shadow.raised(FootShadow.raisedFull);
    expect(high.halfWidth, shadow.halfWidth * FootShadow.raisedSize);
    expect(high.steps, closeTo(shadow.steps * FootShadow.raisedSteps, 1e-9));
    expect(shadow.raised(99).halfWidth, high.halfWidth);
  });

  test('going straight up the jar, it keeps facing the way it was', () {
    for (final facing in Facing.values) {
      final f = Flight(
        from: const Offset(100, 184),
        to: const Offset(101, 160),
        facing: facing,
      );
      expect(f.facing, facing);
    }
  });

  test('the further the paths would take it, the likelier it flies', () {
    expect(Wander.flyChanceFor(0), Wander.flyChance);
    expect(Wander.flyChanceFor(100), greaterThan(Wander.flyChanceFor(30)));
    expect(Wander.flyChanceFor(1000), Wander.maxFlyChance);
  });

  test('it turns to face the way first, flies over, and rests there', () {
    // middleWest to leftNook: to the left, and it starts facing right.
    final w = Wander(map: map, node: 'middleWest', random: math.Random(1));
    expect(w.facing, Facing.right);
    w.flyTo('leftNook');
    expect(w.flying, isTrue);
    expect(w.walking, isFalse);
    expect(w.travelling, isTrue);
    expect(w.turning, isTrue);
    final start = w.at;
    while (w.turning) {
      w.update(dt);
      expect(w.at, start);
      expect(w.lift, 0);
    }
    expect(w.facing, Facing.left);
    var top = 0.0;
    for (var t = 0.0; w.flying && t < 20; t += dt) {
      w.update(dt);
      expect(w.facing, Facing.left, reason: 'it never turns in the air');
      top = math.max(top, w.lift);
    }
    expect(top, greaterThan(Flight.cruiseFor.$1 * 0.9));
    expect(w.flying, isFalse);
    expect(w.travelling, isFalse);
    expect(w.node, 'leftNook');
    expect(w.at, map.node('leftNook').at);
    expect(w.lift, 0);
    expect(w.pose.airborne, isFalse);
  });

  test('left to itself it sometimes flies, but never with Reduce Motion', () {
    var flights = 0, walks = 0;
    for (var seed = 0; seed < 32; seed++) {
      final w = Wander(map: map, node: 'middleWest', random: math.Random(seed));
      var was = false;
      for (var t = 0.0; t < 120; t += 1 / 30) {
        w.update(1 / 30);
        if (w.travelling && !was) w.flying ? flights++ : walks++;
        was = w.travelling;
      }
    }
    expect(flights, greaterThan(8));
    // Over many seeds it flies about as often as it walks (longer trips
    // are likelier flights), and it still walks plenty.
    expect(walks, greaterThan(flights * 0.6));

    final still = Wander(
      map: map,
      node: 'middleWest',
      random: math.Random(1),
      reduceMotion: true,
    );
    var trips = 0;
    var was = false;
    for (var t = 0.0; t < 300; t += 1 / 30) {
      still.update(1 / 30);
      expect(still.flying, isFalse);
      if (still.travelling && !was) trips++;
      was = still.travelling;
    }
    expect(trips, greaterThan(5), reason: 'it still walks');
  });

  test('a stage without wings never flies, and still walks', () {
    var trips = 0;
    for (var seed = 0; seed < 8; seed++) {
      final w = Wander(
        map: map,
        node: 'middleWest',
        random: math.Random(seed),
        canFly: false,
      );
      var was = false;
      for (var t = 0.0; t < 120; t += 1 / 30) {
        w.update(1 / 30);
        expect(w.flying, isFalse);
        if (w.travelling && !was) trips++;
        was = w.travelling;
      }
    }
    expect(trips, greaterThan(10));
  });
}
