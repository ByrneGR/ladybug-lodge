import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/flight.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';

void main() {
  const map = TerrariumMap.planter;
  const dt = 1 / 60;
  final grown = testContent.critter('ladybug').grown;

  /// Every flight between two different nodes, [seeds] random routes each.
  Iterable<(PathNode, PathNode, Flight)> everyFlight({int seeds = 2}) sync* {
    for (final a in map.nodes) {
      for (final b in map.nodes) {
        if (a == b) continue;
        for (var seed = 0; seed < seeds; seed++) {
          yield (
            a,
            b,
            Flight(
              from: a.at,
              to: b.at,
              facing: Facing.right,
              // Seeded as when the jar was half the pixels, for the same flights.
              random: math.Random(
                seed * 101 + (a.at.dx / TerrariumArt.coarse).round(),
              ),
              hills: map.occluders,
            ),
          );
        }
      }
    }
  }

  test('a happy flight beats its wings with its happy face', () {
    for (final happy in [false, true]) {
      final f = Flight(
        from: const Offset(158, 362),
        to: const Offset(304, 354),
        facing: Facing.right,
        random: math.Random(2),
        happy: happy,
      );
      final seen = <CritterPose>{};
      while (!f.done) {
        f.update(dt);
        seen.add(f.pose);
      }
      expect(
        seen.intersection(CritterPose.flyHappy.toSet()),
        happy ? isNotEmpty : isEmpty,
      );
      // Its feet still kick and reach for the ground.
      expect(seen.intersection(CritterPose.flyReach.toSet()), isNotEmpty);
      if (happy) {
        expect(seen.intersection(CritterPose.fly.toSet()), isEmpty);
      }
    }
  });

  test('it opens up, flies up and over, and lands like a hero', () {
    const from = Offset(158, 362), to = Offset(304, 354);
    final f = Flight(
      from: from,
      to: to,
      facing: Facing.left,
      random: math.Random(1),
      sights: const [],
      circles: false,
    );
    // A straight hop: it faces the way it's going, the whole way.
    expect(f.facing, Facing.right);
    expect(f.turns, isEmpty);
    expect(f.at, from);
    expect(f.lift, 0);
    final poses = <CritterPose>[f.pose];
    var lastX = f.at.dx, highest = double.infinity, beats = 0;
    var lastWings = f.pose.wings;
    while (!f.done) {
      f.update(dt);
      if (f.pose != poses.last) poses.add(f.pose);
      // Sideways it only ever goes one way.
      expect(f.at.dx, greaterThanOrEqualTo(lastX));
      expect(f.facing, Facing.right);
      lastX = f.at.dx;
      highest = math.min(highest, f.at.dy - f.lift);
      if (f.airborne) {
        expect(CritterPose.inFlight, contains(f.pose));
        if (f.pose.wings != lastWings) beats++;
      } else if (f.dropping) {
        // Folding its wings a little way up, then dropping.
        expect(f.at, to);
        expect(
          f.lift,
          inInclusiveRange(0, Flight.dropHeight + Flight.foldPop + 1e-9),
        );
        expect([...CritterPose.liftoff, CritterPose.stretch], contains(f.pose));
      } else {
        // On the ground, its height is the ground's.
        expect(f.lift, 0);
        expect([
          ...CritterPose.liftoff,
          CritterPose.pushOff,
          for (final (pose, _) in Flight.landing) pose,
        ], contains(f.pose));
      }
      lastWings = f.pose.wings;
    }
    expect(f.at, to);
    expect(f.lift, 0);
    // Opening up and crouching to push off, the wing beat (its feet
    // reaching down, just off the ground), then snapping its wings shut a
    // little way up, dropping with its legs stretched down, and landing
    // squashed in a crouch, then winking.
    expect(poses.take(6), [
      ...CritterPose.liftoff,
      CritterPose.pushOff,
      CritterPose.flyReach0,
    ]);
    expect(poses.skip(poses.length - 9), [
      ...CritterPose.liftoff.reversed,
      CritterPose.stretch,
      CritterPose.crouch,
      CritterPose.squash,
      CritterPose.crouch,
      CritterPose.wink,
    ]);
    // Up at its cruising row, give or take its drift and flutter.
    expect(
      f.cruiseRow,
      inInclusiveRange(Flight.cruiseRows.$1, Flight.cruiseRows.$2),
    );
    const slack = Flight.wave + Flight.bob + 0.01;
    expect(highest, inInclusiveRange(f.cruiseRow - slack, f.cruiseRow + slack));
    // Its wings beat at their own pace.
    final expected = f.airTime * Flight.beatRate * Flight.beatFrames.length;
    expect(beats, closeTo(expected, 3));
  });

  test('it climbs well up toward the window, and cruises a while', () {
    // Up in front of the window's sill, above every prop.
    final halfway = Flight.cruiseRows.$1;
    for (final (a, b, f) in everyFlight(seeds: 1)) {
      var highest = double.infinity, cruising = 0.0;
      var last = f.at;
      while (!f.done) {
        f.update(dt);
        final drawn = f.at - Offset(0, f.lift);
        highest = math.min(highest, drawn.dy);
        if (f.cruising) cruising += dt;
        // No sudden jumps where it's drawn (under 180 pixels a second: the
        // planter is tall, so long flights go fast).
        expect((drawn - last).distance, lessThan(3), reason: '${a.id}>${b.id}');
        last = drawn;
      }
      expect(highest, lessThan(Flight.cruiseRows.$2 + Flight.wave + 0.5));
      expect(highest, greaterThan(halfway - Flight.wave - Flight.bob - 1));
      expect(cruising, greaterThan(1.5), reason: '${a.id} to ${b.id}');
      expect(f.duration, greaterThanOrEqualTo(Flight.minCrossing));
    }
  });

  test(
    'it takes sightseeing routes across the jar, some ending in a circle',
    () {
      var hops = 0, tours = 0, circles = 0, wide = 0, deep = 0;
      var total = 0;
      for (final (_, _, f) in everyFlight()) {
        total++;
        if (f.sights.isEmpty) hops++;
        if (f.sights.length >= 2) tours++;
        if (f.circles) circles++;
        for (final s in f.sights) {
          expect(Flight.sightArea.inflate(1e-9).contains(s), isTrue);
        }
        // How much of the jar it covers, sideways and in depth.
        var l = double.infinity, r = -l, t = l, btm = -l;
        for (var i = 0; i <= 200; i++) {
          final p = f.groundAt(i / 200);
          l = math.min(l, p.dx);
          r = math.max(r, p.dx);
          t = math.min(t, p.dy);
          btm = math.max(btm, p.dy);
        }
        if (r - l > 120) wide++;
        if (btm - t > 40) deep++;
        // It still sets off and lands where it was going.
        expect((f.groundAt(0) - f.from).distance, lessThan(1e-9));
        expect((f.groundAt(1) - f.to).distance, lessThan(1e-9));
      }
      expect(hops, greaterThan(0));
      expect(hops, lessThan(total * 0.3));
      expect(tours, greaterThan(total * 0.25));
      expect(circles, inInclusiveRange(total * 0.2, total * 0.5));
      expect(wide, greaterThan(total * 0.6));
      expect(deep, greaterThan(total * 0.6));
    },
  );

  test(
    'it stays inside the glass, under the jar\'s top, and clear of hills',
    () {
      // Where the ground under it passes a hill's front, it goes from
      // sorting behind the hill to in front (or back): drawn over the hill's
      // outline there, it would pop through it.
      final height = grown.size.height;
      // Its shell's half width, inside its outline (its wings fold away
      // within it at the ends).
      final half = grown.size.width * CritterSprite.bodyShare / 2 - 2;
      var climbs = 0;
      for (final (a, b, f) in everyFlight()) {
        if (f.climb > 0 || f.settle > 0) climbs++;
        var last = f.at;
        final why = '${a.id} to ${b.id}';
        while (!f.done) {
          f.update(dt);
          final drawn = f.at - Offset(0, f.lift);
          for (final h in map.occluders) {
            if ((last.dy < h.baseY) == (f.at.dy < h.baseY)) continue;
            for (var dx = -f.reach; dx <= f.reach; dx++) {
              expect(
                h.contains(drawn + Offset(dx, 0)),
                isFalse,
                reason: '$why over ${h.id}',
              );
            }
          }
          // Its body, top to toe, is inside the glass, and never above where
          // the jar's air ends.
          final top = drawn.dy - height;
          expect(top, greaterThanOrEqualTo(Flight.ceiling), reason: why);
          for (final corner in [
            Offset(drawn.dx - half, top),
            Offset(drawn.dx + half, top),
            Offset(drawn.dx - half, drawn.dy - 2),
            Offset(drawn.dx + half, drawn.dy - 2),
          ]) {
            // Over the planter, between its sides; above it, the room's air
            // up to the ceiling (it cruises in front of the window).
            final g = TerrariumArt.glass.outerRect;
            final air = Rect.fromLTRB(
              g.left,
              Flight.ceiling,
              g.right,
              g.bottom,
            );
            expect(air.contains(corner), isTrue, reason: why);
          }
          // Cruising, it's well inside the jar's sides.
          if (f.cruising) {
            expect(
              drawn.dx - half,
              greaterThanOrEqualTo(TerrariumArt.core.left),
            );
            expect(drawn.dx + half, lessThanOrEqualTo(TerrariumArt.core.right));
          }
          last = f.at;
        }
      }
      // (The planter has only its two walls to climb over.)
      expect(climbs, greaterThan(5), reason: 'some flights must climb');
    },
  );

  test('it turns round in the air only in a turn beat', () {
    var turned = 0;
    for (final (a, b, f) in everyFlight()) {
      var facing = f.facing, beat = 0.0, wasTurning = false;
      final why = '${a.id} to ${b.id}';
      for (var i = 1; i < f.turns.length; i++) {
        expect(
          f.turns[i].$1 - f.turns[i - 1].$1,
          greaterThanOrEqualTo(Flight.turnTime + Flight.turnGap - 1e-9),
        );
      }
      while (!f.done) {
        f.update(dt);
        if (f.turning) {
          expect(f.pose.wings, CritterPose.glide, reason: 'gliding round');
          beat += dt;
        } else if (wasTurning) {
          expect(beat, closeTo(Flight.turnTime, 2 * dt), reason: why);
          beat = 0;
        }
        if (f.facing != facing) {
          // Only ever halfway through a turn beat.
          expect(f.turning, isTrue, reason: why);
          expect(beat, closeTo(Flight.turnTime / 2, 2 * dt), reason: why);
          turned++;
        }
        facing = f.facing;
        wasTurning = f.turning;
      }
      expect(f.turning, isFalse);
    }
    expect(turned, greaterThan(100), reason: 'tours turn round');
  });

  test(
    'in the air its feet kick now and then and reach for the ground near it, '
    'and it weaves a little',
    () {
      var kicked = 0.0, air = 0.0, kicks = 0, fullKicks = 0, weaves = 0;
      for (final (a, b, f) in everyFlight(seeds: 1)) {
        final why = '${a.id} to ${b.id}';
        var wasKicking = false, kick = 0.0;
        var reachedOff = false, reachedOn = false;
        var widest = 0.0;
        while (!f.done) {
          f.update(dt);
          if (!f.airborne) {
            expect(f.drift, 0, reason: 'on its spot');
            expect(f.kicking || f.reaching, isFalse);
            continue;
          }
          air += dt;
          expect(f.drift.abs(), lessThanOrEqualTo(Flight.weave + 1e-9));
          widest = math.max(widest, f.drift.abs());
          // Near the ground, its feet reach for it; higher up, never.
          expect(f.reaching, f.lift < Flight.reachLift, reason: why);
          if (f.reaching) {
            expect(CritterPose.flyReach, contains(f.pose));
            // Just after it lifts off, and coming in to land.
            if (f.progress < 0.5) {
              reachedOff = true;
            } else {
              reachedOn = true;
            }
          } else if (f.kicking) {
            expect(CritterPose.flyKick, contains(f.pose));
            kicked += dt;
            kick += dt;
          } else {
            expect(CritterPose.fly, contains(f.pose));
          }
          if (wasKicking && !f.kicking) {
            // Each kick lasts kickFor (less only where reaching cut it).
            expect(kick, lessThan(Flight.kickFor + 2 * dt), reason: why);
            if ((kick - Flight.kickFor).abs() < 2 * dt) fullKicks++;
            kicks++;
          }
          if (!f.kicking) kick = 0;
          wasKicking = f.kicking;
        }
        expect(reachedOff, isTrue, reason: why);
        expect(reachedOn, isTrue, reason: why);
        if (widest > Flight.weave * 0.8) weaves++;
      }
      // Kicks now and then: about a fifth to a third of the time up high.
      expect(kicks, greaterThan(100));
      expect(fullKicks, greaterThan(kicks * 0.9));
      expect(kicked / air, inInclusiveRange(0.1, 0.4));
      expect(weaves, greaterThan(100));
    },
  );

  test('by a hill\'s foot, it climbs straight up first, and settles down', () {
    // Setting off just in front of a hill's foot and flying off behind it,
    // it must clear the hill before the ground under it passes behind the
    // hill's front (and the other way landing). Rising toward the window
    // usually clears it anyway; where it doesn't, it climbs or settles.
    var climbs = 0, settles = 0;
    for (final (a, b, f) in everyFlight()) {
      if (f.climb < 10 && f.settle < 10) continue;
      final why = '${a.id} to ${b.id}';
      var last = 0.0;
      if (f.climb >= 10) {
        climbs++;
        while (true) {
          f.update(dt);
          if (f.progress > 0) break;
          expect((f.at - a.at).distance, lessThan(1e-9), reason: why);
          expect(f.lift, greaterThanOrEqualTo(last), reason: why);
          last = f.lift;
        }
        expect(last, closeTo(f.climb, 0.5), reason: why);
      }
      if (f.settle >= 10) {
        settles++;
        while (f.progress < 1) {
          f.update(dt);
        }
        last = f.lift;
        expect(last, greaterThan(10), reason: why);
        while (!f.done) {
          f.update(dt);
          // Its wings shut, it pops up a touch before it drops.
          if (f.dropping && f.lift > Flight.dropHeight) {
            last = f.lift;
            continue;
          }
          expect((f.at - b.at).distance, lessThan(1e-9), reason: why);
          expect(f.lift, lessThanOrEqualTo(last), reason: why);
          last = f.lift;
        }
        expect(last, 0);
      }
    }
    // The planter's floor is flat: only the props by a path's end make it
    // climb or settle, and few do.
    expect(climbs + settles, greaterThan(0));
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

  test('cruising toward the window, its shadow still reads', () {
    final shadow = grown.shadow;
    expect(CritterShadow.high(shadow, 0).halfWidth, shadow.halfWidth);
    expect(CritterShadow.high(shadow, 0).steps, shadow.steps);
    var last = CritterShadow.high(shadow, 0);
    for (var lift = 1.0; lift <= 280; lift++) {
      final up = CritterShadow.high(shadow, lift);
      expect(up.halfWidth, lessThanOrEqualTo(last.halfWidth));
      expect(up.steps, lessThanOrEqualTo(last.steps));
      expect(up.offset, shadow.offset, reason: 'still under it');
      last = up;
    }
    // At its highest: smaller and a little fainter, but a dot a score of
    // pixels wide and nearly as dark as on the ground, so it doesn't
    // vanish on the speckled path.
    expect(
      last.halfWidth,
      closeTo(shadow.halfWidth * CritterShadow.highSize, 1e-9),
    );
    expect(last.halfWidth, lessThan(shadow.halfWidth * 0.75));
    expect(last.halfWidth, greaterThanOrEqualTo(10));
    // A soft dot a few rows deep, not a one-pixel line.
    expect(last.halfHeight, CritterShadow.minHalfHeight);
    expect(last.steps, closeTo(shadow.steps * CritterShadow.highSteps, 1e-9));
    expect(last.steps, greaterThan(2));
    expect(last.steps, lessThan(shadow.steps));
  });

  test('going straight up the jar, it keeps facing the way it was', () {
    for (final facing in Facing.values) {
      final f = Flight(
        from: const Offset(200, 368),
        to: const Offset(202, 320),
        facing: facing,
        sights: const [],
        circles: false,
      );
      expect(f.facing, facing);
    }
  });

  test('the further the paths would take it, the likelier it flies', () {
    expect(Wander.flyChanceFor(0), Wander.flyChance);
    expect(Wander.flyChanceFor(100), greaterThan(Wander.flyChanceFor(30)));
    expect(Wander.flyChanceFor(1000), Wander.maxFlyChance);
  });

  test('it turns to face the way first, flies round, and rests there', () {
    // middleWest to leftNook: it starts facing right.
    final w = Wander(map: map, node: 'middleWest', random: math.Random(4));
    expect(w.facing, Facing.right);
    w.flyTo('leftBend');
    final flight = w.flight!;
    expect(w.flying, isTrue);
    expect(w.walking, isFalse);
    expect(w.travelling, isTrue);
    final start = w.at;
    if (flight.startFacing != Facing.right) {
      expect(w.turning, isTrue);
      while (w.turning) {
        w.update(dt);
        expect(w.at, start);
        expect(w.lift, 0);
      }
    }
    expect(w.facing, flight.startFacing);
    var top = 0.0;
    for (var t = 0.0; w.flying && t < 60; t += dt) {
      final was = w.facing;
      w.update(dt);
      if (w.facing != was) {
        expect(flight.turning, isTrue, reason: 'only in a turn beat');
      }
      top = math.max(top, w.lift);
    }
    expect(top, greaterThan(120));
    expect(w.flying, isFalse);
    expect(w.travelling, isFalse);
    expect(w.node, 'leftBend');
    expect((w.at - map.node('leftBend').at).distance, lessThan(1e-9));
    expect(w.lift, 0);
    expect(w.pose.airborne, isFalse);
  });

  test('left to itself it often flies, but never with Reduce Motion', () {
    var flights = 0, walks = 0;
    for (var seed = 0; seed < 32; seed++) {
      final w = Wander(map: map, node: 'middleWest', random: math.Random(seed));
      var was = false;
      for (var t = 0.0; t < 240; t += 1 / 30) {
        w.update(1 / 30);
        if (w.travelling && !was) w.flying ? flights++ : walks++;
        was = w.travelling;
      }
    }
    // Flying is its showpiece, but it still walks plenty.
    expect(flights, greaterThan(40));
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
      expect(still.lift, 0);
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

  test('it slows to a hang, snaps its wings shut and drops', () {
    for (final (a, b, f) in everyFlight(seeds: 1)) {
      final why = '${a.id} to ${b.id}';
      while (!f.dropping) {
        f.update(dt);
      }
      // It came in slowly to hang just off the ground, feet reaching.
      expect(f.lift, closeTo(Flight.dropHeight, 0.5), reason: why);
      var last = f.lift, fell = 0.0, fastest = 0.0;
      var easing = false;
      // Hanging, it pops up a touch as its wings shut.
      while (f.dropping && f.pose != CritterPose.stretch) {
        f.update(dt);
        expect(f.lift, greaterThanOrEqualTo(Flight.dropHeight), reason: why);
      }
      // Then it drops onto its spot, faster and faster, then easing off.
      while (true) {
        f.update(dt);
        if (!f.dropping) break;
        expect((f.at - b.at).distance, lessThan(1e-9), reason: why);
        final step = last - f.lift;
        if (f.lift < Flight.dropHeight) {
          if (step < fell - 1e-9) easing = true;
          // Once it eases off, it only slows.
          if (easing) {
            expect(step, lessThanOrEqualTo(fell + 1e-9), reason: why);
          }
          fastest = math.max(fastest, step);
          fell = step;
        }
        last = f.lift;
      }
      // It touched down softly, well under its fastest.
      expect(easing, isTrue, reason: why);
      expect(fell, lessThan(fastest * 0.85), reason: why);
      expect(f.lift, 0, reason: why);
      expect(f.pose, CritterPose.crouch, reason: why);
    }
  });
}
