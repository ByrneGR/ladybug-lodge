import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/flight.dart';
import 'package:little_critters/world/idle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('flight dawdle', () {
    // A straight hop long enough that it dawdles fully, twice.
    Flight long() => Flight(
      from: const Offset(0, 180),
      to: const Offset(280, 180),
      facing: Facing.right,
      random: math.Random(1),
      sights: const [],
      circles: false,
    );

    double pace(Flight f, double u) {
      const h = 1e-4;
      return (f.crossingClock(u + h) - f.crossingClock(u - h)) / (2 * h);
    }

    test('it keeps the crossing\'s length and only ever goes forward', () {
      final f = long();
      expect(f.crossingClock(0), 0);
      expect(f.crossingClock(f.duration), closeTo(f.duration, 1e-9));
      var last = -1.0;
      for (var i = 0; i <= 2000; i++) {
        final c = f.crossingClock(f.duration * i / 2000);
        expect(c, greaterThan(last));
        last = c;
      }
    });

    test('it slows to under half pace midway, then makes up time', () {
      final f = long();
      final dawdles = (f.duration / Flight.dawdleEvery).round();
      expect(dawdles, 2);
      final period = f.duration / dawdles;
      // Slow in the middle of the crossing, where one dawdle meets the
      // next, and setting off; fast between.
      expect(pace(f, f.duration / 2), lessThan(0.5));
      expect(pace(f, 1e-3), lessThan(0.5));
      for (var k = 0; k < dawdles; k++) {
        expect(pace(f, period * (k + 0.5)), greaterThan(1.5));
      }
    });

    test('it lands where and when it would have', () {
      final f = long();
      expect(
        f.totalTime,
        closeTo(
          Flight.takeOffTime +
              f.climbTime +
              f.duration +
              f.settleTime +
              Flight.landingTime,
          1e-9,
        ),
      );
      var lastX = f.at.dx;
      while (!f.done) {
        f.update(1 / 60);
        expect(f.at.dx, greaterThanOrEqualTo(lastX));
        lastX = f.at.dx;
      }
      expect(f.at, const Offset(280, 180));
      expect(f.lift, 0);
    });

    test('a short hop still takes its time, and lands on time', () {
      final f = Flight(
        from: const Offset(79, 181),
        to: const Offset(90, 181),
        facing: Facing.right,
        random: math.Random(1),
        sights: const [],
        circles: false,
      );
      // Long enough to rise, cruise a while and come down.
      expect(f.duration, Flight.minCrossing);
      expect(f.crossingClock(f.duration), closeTo(f.duration, 1e-9));
    });
  });

  test('it opens up slowly before it lifts, and tucks away slowly', () {
    const from = Offset(79, 181), to = Offset(152, 177);
    final f = Flight(
      from: from,
      to: to,
      facing: Facing.right,
      random: math.Random(1),
    );
    const dt = 1 / 240;
    // How long each run of the same frame lasted, in order.
    final runs = <(CritterPose, double)>[];
    void record() {
      if (runs.isEmpty || runs.last.$1 != f.pose) {
        runs.add((f.pose, dt));
      } else {
        runs.last = (f.pose, runs.last.$2 + dt);
      }
    }

    record();
    while (!f.done) {
      final before = f.pose;
      if (!before.airborne && !CritterPose.flyReach.contains(before)) {
        // On the ground for every takeoff and landing beat.
        expect(f.lift, 0);
        expect(f.at == from || f.at == to, isTrue);
      }
      f.update(dt);
      record();
    }
    // Every liftoff frame, in order, each held as long as it says; the last
    // landing one runs until the flight's done.
    final n = Flight.takeOff.length, m = Flight.landing.length;
    final start = runs.take(n).toList();
    final end = runs.skip(runs.length - m).toList();
    for (var i = 0; i < n; i++) {
      expect(start[i].$1, Flight.takeOff[i].$1);
      expect(start[i].$2, closeTo(Flight.takeOff[i].$2, 2 * dt));
    }
    for (var i = 0; i < m; i++) {
      expect(end[i].$1, Flight.landing[i].$1);
      if (i < m - 1) {
        expect(end[i].$2, closeTo(Flight.landing[i].$2, 2 * dt));
      }
    }
    // It opens up, crouches to push off; it touches down squashed, then
    // folds away.
    expect(start.map((r) => r.$1), [
      ...CritterPose.liftoff,
      CritterPose.pushOff,
    ]);
    expect(end.map((r) => r.$1), [
      CritterPose.touchdown,
      ...CritterPose.liftoff.reversed,
    ]);
    // Each long enough to see (and to show steadily at 60 Hz), and about
    // as long in all as the two frames it had.
    for (final (_, held) in [...Flight.takeOff, ...Flight.landing]) {
      expect(held, greaterThanOrEqualTo(IdleAnimation.minHold));
    }
    expect(Flight.takeOffTime, closeTo(0.64, 1e-9));
    expect(Flight.landingTime, closeTo(0.6, 1e-9));
  });

  test('a fine-pixel critter bounces half as far, as fine as it\'s drawn', () {
    for (final scale in [4, 6, 8]) {
      for (final pose in CritterPose.walk) {
        final fine = CritterSprite.riseOf(pose, scale, density: 2);
        final art = CritterSprite.riseOf(pose, scale);
        expect(fine * scale, (fine * scale).roundToDouble());
        expect(fine, closeTo(art / 2, 0.5 / scale), reason: '$pose');
      }
      expect(CritterSprite.riseOf(CritterPose.walk2, scale, density: 2), 0.5);
      // Its wings heave it as far as any critter's.
      expect(
        CritterSprite.riseOf(CritterPose.fly3, scale, density: 2),
        CritterSprite.riseOf(CritterPose.fly3, scale),
      );
    }
  });

  test('walking, it bounces up a pixel and sinks a touch', () {
    for (final scale in [3, 6, 8]) {
      for (final pose in CritterSprite.bobPoses) {
        expect(CritterSprite.riseOf(pose, scale), 1.0);
      }
      // Half as high on the way up and down, to whole physical pixels.
      for (final pose in CritterSprite.risingPoses) {
        final rise = CritterSprite.riseOf(pose, scale);
        expect(rise * scale, (rise * scale).roundToDouble());
        expect(rise, closeTo(0.5, 0.5 / scale));
      }
      // Every walk frame is one of the bounce's, up, half up or down.
      expect({
        ...CritterSprite.bobPoses,
        ...CritterSprite.risingPoses,
        ...CritterSprite.plantedPoses,
      }, CritterPose.walk.toSet());
      for (final pose in CritterSprite.plantedPoses) {
        final drop = CritterSprite.riseOf(pose, scale);
        expect(drop, lessThan(0));
        // To whole physical pixels, about a quarter of an art pixel.
        expect(drop * scale, (drop * scale).roundToDouble());
        expect(-drop, closeTo(CritterSprite.plantDrop, 0.5 / scale));
      }
      expect(CritterSprite.riseOf(CritterPose.rest, scale), 0);
      // Flying, its body heaves with its wings, whatever its feet do: up on
      // the downstroke, down a touch with its wings up, by whole screen
      // pixels.
      for (final set in [
        CritterPose.fly,
        CritterPose.flyKick,
        CritterPose.flyReach,
      ]) {
        final i = CritterPose.fly.indexOf;
        final up = CritterSprite.riseOf(
          set[i(CritterPose.downstroke.last)],
          scale,
        );
        final down = CritterSprite.riseOf(set[i(CritterPose.wingsUp)], scale);
        expect(up, greaterThan(0));
        expect(up * scale, (up * scale).roundToDouble());
        expect(up, closeTo(CritterSprite.wingLift, 0.5 / scale + 1e-9));
        expect(down, lessThan(0));
        expect(-down, lessThanOrEqualTo(up));
        for (final pose in CritterPose.fly) {
          if (pose == CritterPose.wingsUp) continue;
          final rise = CritterSprite.riseOf(set[i(pose)], scale);
          expect(
            CritterPose.downstroke.contains(pose) ? rise == up : rise == 0,
            isTrue,
            reason: '$pose',
          );
        }
        expect(
          CritterSprite.riseOf(
            set[i(CritterPose.downstroke.last)],
            scale,
            reduceMotion: true,
          ),
          0,
          reason: 'with Reduce Motion it does not fly anyway',
        );
      }
      // With Reduce Motion, it bobs as gently as it did: a screen pixel.
      expect(
        CritterSprite.riseOf(CritterPose.walk2, scale, reduceMotion: true),
        1 / scale,
      );
      expect(
        CritterSprite.riseOf(CritterPose.walk0, scale, reduceMotion: true),
        0,
      );
    }
    expect(CritterSprite.riseOf(CritterPose.walk0, 8), -0.25);
  });

  testWithGame<TerrariumGame>(
    'its shadow shrinks as it bounces up, on the art\'s grid',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final shadow = game.critterShadows.single;
      final full = bug.stage.shadow.halfWidth;
      bug.wander.walkTo('back', pauses: false);
      var up = 0, down = 0;
      for (var t = 0.0; t < 20 && bug.wander.walking; t += 1 / 30) {
        final look = shadow.look;
        final wasStepping = shadow.stepping;
        bug.update(1 / 30);
        shadow.update(1 / 30);
        if (shadow.stepping) {
          up++;
          expect(shadow.shadow.halfWidth, lessThan(full));
        } else {
          down++;
          expect(shadow.shadow.halfWidth, full);
        }
        // Its look changes with the bounce, so it's redrawn.
        if (shadow.stepping != wasStepping) {
          expect(shadow.look, isNot(look));
        }
        expect(shadow.position.x, shadow.position.x.roundToDouble());
        expect(shadow.position.y, shadow.position.y.roundToDouble());
      }
      expect(up, greaterThan(5));
      expect(down, greaterThan(5));
      // With Reduce Motion it holds its size.
      game.reduceMotion = true;
      bug.wander.walkTo('middleWest', pauses: false);
      for (var t = 0.0; t < 20 && bug.wander.walking; t += 1 / 30) {
        bug.update(1 / 30);
        shadow.update(1 / 30);
        expect(shadow.stepping, isFalse);
        expect(shadow.shadow.halfWidth, full);
      }
    },
  );
}
