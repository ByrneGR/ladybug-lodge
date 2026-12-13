import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/egg_rock.dart';
import 'package:little_critters/world/nursery.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 13, 9);

/// The ladybug's egg: what it does while it waits, and its hatching.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const dt = 1 / 60;
  final ladybug = testContent.critter('ladybug');
  final wait = ladybug.stages.first.growTime!;

  group('the ladybug', () {
    test('starts as an egg that hatches within a minute, then is grown', () {
      expect(ladybug.hatches, isTrue);
      final egg = ladybug.stages.first;
      expect(egg.isEgg, isTrue);
      expect(egg.walks, isFalse);
      expect(egg.flight, CritterFlight.none);
      expect(egg.poses, [CritterPose.rest, ...CritterPose.egg]);
      expect(wait, lessThan(const Duration(minutes: 1)));
      expect(ladybug.stages[ladybug.firstAfterEgg], same(ladybug.grown));
      // Growing counts from the hatch: never back to the egg.
      expect(ladybug.stageAt(Duration.zero), ladybug.firstAfterEgg);
    });
  });

  group('an egg', () {
    List<CritterPose> watch(EggRock egg, double seconds) {
      final seen = <CritterPose>[];
      for (var t = 0.0; t < seconds; t += dt) {
        if (seen.isEmpty || seen.last != egg.pose) seen.add(egg.pose);
        egg.update(dt);
      }
      return seen;
    }

    int rocks(List<CritterPose> seen) =>
        seen.where((p) => p == CritterPose.wobbleLeft).length;

    test('rests, rocking now and then; more once it\'s ready', () {
      final waiting = rocks(watch(EggRock(random: math.Random(1)), 60));
      final ready = rocks(
        watch(EggRock(random: math.Random(1))..ready = true, 60),
      );
      expect(waiting, inInclusiveRange(3, 12));
      expect(ready, greaterThan(waiting * 3));
    });

    test('rocks once when nudged, and never with Reduce Motion', () {
      final egg = EggRock(random: math.Random(2));
      egg.nudge();
      expect(egg.pose, CritterPose.wobbleLeft);
      final still = EggRock(random: math.Random(2))..reduceMotion = true;
      still.nudge();
      expect(watch(still, 60), [CritterPose.rest]);
    });

    test('hatching, it shakes, cracks, bursts, then is broken', () {
      final egg = EggRock(random: math.Random(3));
      expect(egg.hatch(), isTrue);
      expect(egg.hatch(), isFalse, reason: 'already hatching');
      final seen = watch(egg, 3);
      expect(seen.first, CritterPose.wobbleLeft);
      expect(seen.sublist(seen.length - 2), [
        CritterPose.crack,
        CritterPose.burst,
      ]);
      expect(egg.broken, isTrue);
    });

    test('with Reduce Motion it hatches without shaking', () {
      final egg = EggRock()..reduceMotion = true;
      egg.hatch();
      expect(watch(egg, 3), [CritterPose.crack, CritterPose.burst]);
      expect(egg.broken, isTrue);
    });
  });

  group('a nursling\'s egg', () {
    test('a first jar\'s is just come, and ready after its wait', () {
      final n = Nursery.starting(arrived).critters.single;
      expect(n.isEggIn(ladybug), isTrue);
      expect(n.readyToHatch(ladybug, arrived), isFalse);
      expect(n.readyToHatch(ladybug, arrived.add(wait)), isTrue);
      // A clock set backwards doesn't hatch it.
      expect(
        n.readyToHatch(ladybug, arrived.subtract(const Duration(days: 1))),
        isFalse,
      );
    });

    test('doesn\'t grow out of the egg, however long it waits', () {
      final n = Nursery.starting(arrived).critters.single;
      final later = n.checked(arrived.add(const Duration(days: 30)));
      expect(later.stageIn(ladybug), 0);
    });

    test('hatched, it\'s grown and hungry, and saved so', () {
      final n = Nursery.starting(arrived).critters.single;
      final out = n.hatched(arrived.add(wait));
      expect(out.stageIn(ladybug), ladybug.firstAfterEgg);
      expect(out.hungry(arrived.add(wait)), isTrue);
      final back = Nursery.fromJson(Nursery([out]).toJson())!.critters.single;
      expect(back.stage, 1);
      expect(back.arrivedAt, arrived);
    });

    test('a ladybug saved before eggs counts as hatched', () {
      // Saved when the ladybug had one stage: stage 0 was grown.
      final old = Nursery.fromJson({
        'critters': [
          {'kind': 'ladybug', 'stage': 0, 'checkedAt': '2026-12-01T09:00:00Z'},
        ],
      })!;
      final settled = old.settled((_) => ladybug).critters.single;
      expect(settled.stage, 1);
      expect(settled.isEggIn(ladybug), isFalse);
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> saved;

    TerrariumGame jar() {
      clock = FakeClock(arrived);
      saved = [];
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        nursery: Nursery.starting(arrived),
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: saved.add,
      );
    }

    testWithGame<TerrariumGame>(
      'a first jar\'s egg can\'t be fed, and isn\'t hungry',
      jar,
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.stage.isEgg, isTrue);
        expect(c.egg, isNotNull);
        expect(game.canEat(c), isFalse);
        expect(game.isHungry(c), isFalse);
        expect(game.anyoneHasRoom, isFalse);
        expect(game.hungerBubbles.single.showing, isFalse);
        expect(c.shining, isFalse, reason: 'not ready yet');
      },
    );

    testWithGame<TerrariumGame>(
      'tapped too soon it only rocks; ready, it glows, and a tap hatches it '
      'into a hungry ladybug that hops for joy',
      jar,
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final at = c.at;
        expect(game.tapEgg(c), isFalse);
        expect(c.egg!.hatching, isFalse);

        clock.wind(wait);
        await game.grow();
        expect(c.shining, isTrue, reason: 'ready: it glows for a tap');
        expect(game.tapEgg(c), isTrue);
        for (var t = 0.0; c.egg != null && t < 5; t += dt) {
          game.update(dt);
          await game.hatched;
        }
        expect(c.egg, isNull);
        expect(c.stage, same(ladybug.grown));
        expect(c.at, at, reason: 'it comes out where its egg was');
        expect(c.wander.cheering, isNotNull);
        expect(game.isHungry(c), isTrue);
        expect(saved.last.critters.single.stage, 1);
      },
    );
  });
}
