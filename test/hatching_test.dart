import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/egg_rock.dart';
import 'package:little_critters/world/egg_warmth.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';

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
    test('starts as an egg that hatches within a minute into a baby', () {
      expect(ladybug.hatches, isTrue);
      final egg = ladybug.stages.first;
      expect(egg.isEgg, isTrue);
      expect(egg.walks, isFalse);
      expect(egg.flight, CritterFlight.none);
      expect(egg.poses, [CritterPose.rest, ...CritterPose.egg]);
      expect(wait, lessThan(const Duration(minutes: 1)));
      expect(ladybug.stages[ladybug.firstAfterEgg].name, 'baby');
      // Growing counts from the hatch: never back to the egg.
      expect(ladybug.stageAt(Duration.zero), ladybug.firstAfterEgg);
    });
  });

  group('the baby', () {
    final baby = ladybug.stages[1];

    test('crawls and eats, doesn\'t fly, and is grown after 8 minutes fed', () {
      expect(baby.name, 'baby');
      expect(baby.walks, isTrue);
      expect(baby.flight, CritterFlight.none);
      for (final p in [...CritterPose.eating, ...CritterPose.expressions]) {
        expect(baby.has(baby.shown(p)), isTrue, reason: '$p');
      }
      // Quick, so the first session ends with it grown and flying.
      expect(baby.growTime, const Duration(minutes: 8));
      expect(ladybug.stageAt(const Duration(minutes: 7)), 1);
      expect(ladybug.stageAt(const Duration(minutes: 8)), 2);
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
    test('a first jar\'s is just come, and ready once warmed enough', () {
      var n = Nursery.starting(arrived).critters.single;
      expect(n.isEggIn(ladybug), isTrue);
      expect(n.readyToHatch(ladybug), isFalse);
      for (var i = 1; i < EggWarmth.warmingsToHatch; i++) {
        n = n.warmedOnce();
        expect(n.readyToHatch(ladybug), isFalse);
      }
      // Its warmings are saved, so a jar closed mid-way keeps them.
      final back = Nursery.fromJson(Nursery([n]).toJson())!.critters.single;
      expect(back.warmed, EggWarmth.warmingsToHatch - 1);
      expect(n.warmedOnce().readyToHatch(ladybug), isTrue);
    });

    test('doesn\'t grow out of the egg, however long it waits', () {
      final n = Nursery.starting(arrived).critters.single;
      final later = n.checked(arrived.add(const Duration(days: 30)));
      expect(later.stageIn(ladybug), 0);
    });

    test('hatched, it\'s a hungry baby, and saved so', () {
      final n = Nursery.starting(arrived).critters.single;
      final out = n.hatched(arrived.add(wait));
      expect(out.stageIn(ladybug), ladybug.firstAfterEgg);
      expect(out.hungry(arrived.add(wait)), isTrue);
      final back = Nursery.fromJson(Nursery([out]).toJson())!.critters.single;
      expect(back.stage, 1);
      expect(back.arrivedAt, arrived);
    });

    test('a ladybug saved before eggs counts as hatched', () {
      // Saved when the ladybug had one stage: stage 0 was grown, and stays
      // grown.
      final old = Nursery.fromJson({
        'critters': [
          {'kind': 'ladybug', 'stage': 0, 'checkedAt': '2026-12-01T09:00:00Z'},
        ],
      })!;
      final settled = old.settled((_) => ladybug).critters.single;
      expect(settled.stage, ladybug.stages.length - 1);
      expect(settled.isEggIn(ladybug), isFalse);
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> saved;
    late List<CritterSprite> hatchedBugs;

    TerrariumGame jar([Nursery? nursery]) {
      clock = FakeClock(arrived);
      saved = [];
      hatchedBugs = [];
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        nursery: nursery ?? Nursery.starting(arrived),
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: saved.add,
      )..onHatched = hatchedBugs.add;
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
      'tapped it only rocks; held, it glows warm, each warming is saved, '
      'and the last hatches it into a hungry baby that hops for joy',
      jar,
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final at = c.at;
        expect(game.tapEgg(c), isFalse);
        expect(c.egg!.hatching, isFalse);
        // Waiting alone never hatches it now.
        clock.wind(const Duration(days: 1));
        await game.grow();
        expect(game.readyToHatch(c), isFalse);

        final warmed = <int>[];
        game.onEggWarmed = (_, done) => warmed.add(done);
        for (var i = 0; i < EggWarmth.warmingsToHatch; i++) {
          final warmth = c.egg!.warmth..press();
          game.update(dt);
          expect(c.shining, isTrue, reason: 'held: it glows warm');
          for (var t = 0.0; t < EggWarmth.holdFor + 0.2; t += dt) {
            game.update(dt);
          }
          warmth.lift();
          if (i < EggWarmth.warmingsToHatch - 1) {
            expect(saved.last.critters.single.warmed, i + 1);
            expect(c.egg!.hatching, isFalse);
            // Let it rest cozy before the next one.
            for (var t = 0.0; t < EggWarmth.cozyFor + 0.1; t += dt) {
              game.update(dt);
            }
          }
        }
        expect(warmed, [1, 2, 3]);
        expect(c.egg!.hatching, isTrue, reason: 'the last warming hatches it');
        for (var t = 0.0; c.egg != null && t < 5; t += dt) {
          game.update(dt);
          await game.hatched;
        }
        expect(c.egg, isNull);
        expect(c.stage.name, 'baby');
        expect(c.wander.canFly, isFalse);
        expect(c.at, at, reason: 'it comes out where its egg was');
        expect(c.wander.cheering, isNotNull);
        expect(game.isHungry(c), isTrue);
        expect(saved.last.critters.single.stage, 1);
        // It comes out named, from its kind's names, and the screen hears.
        expect(hatchedBugs, [c]);
        final name = saved.last.critters.single.name;
        expect(ladybug.names, contains(name));
        expect(game.nameOf(c), name);
        // The player can give it their own.
        expect(game.rename(c, '  Sir   Wiggles '), isTrue);
        expect(game.nameOf(c), 'Sir Wiggles');
        expect(saved.last.critters.single.name, 'Sir Wiggles');
        expect(game.rename(c, '   '), isFalse, reason: 'never blank');
        expect(game.nameOf(c), 'Sir Wiggles');
      },
    );

    testWithGame<TerrariumGame>(
      'a baby fed long enough grows up while the jar is open, and flies',
      () => jar(
        Nursery([
          Nursling(
            'ladybug',
            stage: 1,
            fedFor: const Duration(minutes: 7),
            // Happy enough from the trampoline to grow up.
            stats: const Stats(happy: 3),
            fedUntil: arrived.add(const Duration(hours: 4)),
            checkedAt: arrived,
            arrivedAt: arrived.subtract(const Duration(hours: 2)),
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.stage.name, 'baby');
        expect(c.egg, isNull);
        clock.wind(const Duration(minutes: 2));
        // It glows, ready, and waits for a tap; tapped once it's on the
        // ground and not busy, it grows up.
        for (var i = 0; i < 200 && !game.growUp(c); i++) {
          game.update(TerrariumGame.growCheckEvery);
          await game.growing;
        }
        await game.grewUp;
        expect(c.stage.name, 'grown');
        expect(c.wander.canFly, isTrue);
        expect(saved.last.critters.single.stage, 2);
        // Hatched before names, it was given one as the jar opened.
        expect(ladybug.names, contains(saved.last.critters.single.name));
      },
    );
  });
}
