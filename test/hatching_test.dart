import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/first_flight_sparks.dart';
import 'package:little_critters/scene/flight_spotlight.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/warm_ring.dart';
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

    test('crawls and eats, doesn\'t fly, and is grown after 4 hours fed', () {
      expect(baby.name, 'baby');
      expect(baby.walks, isTrue);
      expect(baby.flight, CritterFlight.none);
      for (final p in [...CritterPose.eating, ...CritterPose.expressions]) {
        expect(baby.has(baby.shown(p)), isTrue, reason: '$p');
      }
      // Hours, so it's ready to grow up on the player's first return
      // (`docs/pacing-plan.md`).
      expect(baby.growTime, const Duration(hours: 4));
      expect(ladybug.stageAt(const Duration(hours: 3)), 1);
      expect(ladybug.stageAt(const Duration(hours: 4)), 2);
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
      // Toasty from a warming: it only rocks now and then.
      final toasty = EggRock(random: math.Random(1))..warmth.restLeft = 1e9;
      final waiting = rocks(watch(toasty, 60));
      final ready = rocks(
        watch(EggRock(random: math.Random(1))..ready = true, 60),
      );
      expect(waiting, inInclusiveRange(3, 12));
      expect(ready, greaterThan(waiting * 3));
    });

    test('wanting warming, it hops about; never with Reduce Motion', () {
      final chilly = EggRock(random: math.Random(4));
      expect(chilly.warmth.wantsWarming, isTrue);
      var hopRuns = 0;
      var was = false;
      var highest = 0.0;
      for (var t = 0.0; t < 40; t += dt) {
        chilly.update(dt);
        if (chilly.hopping && !was) hopRuns++;
        was = chilly.hopping;
        highest = math.max(highest, chilly.lift);
      }
      expect(hopRuns, inInclusiveRange(40 ~/ 5.6, 40 ~/ 2.5 + 1));
      // Happy hops, not a shiver: it leaves the ground, slowly.
      expect(highest, greaterThan(EggRock.hopHeight * 0.9));
      expect(EggRock.hopTime, greaterThanOrEqualTo(0.3));
      // Held, it stops hopping and nestles in.
      chilly.warmth.press();
      watch(chilly, 1.5); // Hops under way play out.
      for (var t = 0.0; t < 10; t += dt) {
        chilly.update(dt);
        expect(chilly.hopping, isFalse);
        expect(chilly.lift, 0);
      }
      final still = EggRock(random: math.Random(4))..reduceMotion = true;
      expect(watch(still, 30), [CritterPose.rest]);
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
      var n = lettersRead(Nursery.starting(arrived)).critters.single;
      expect(n.isEggIn(ladybug), isTrue);
      expect(n.readyToHatch(ladybug), isFalse);
      expect(n.warmRestLeft(arrived), Duration.zero, reason: 'wants it now');
      for (var i = 1; i < EggWarmth.warmingsToHatch; i++) {
        n = n.warmedOnce(arrived);
        expect(n.readyToHatch(ladybug), isFalse);
      }
      // Its warmings and its rest are saved, so a jar closed mid-way keeps
      // them.
      final back = Nursery.fromJson(Nursery([n]).toJson())!.critters.single;
      expect(back.warmed, EggWarmth.warmingsToHatch - 1);
      expect(back.warmedAt, arrived);
      expect(n.warmedOnce(arrived).readyToHatch(ladybug), isTrue);
    });

    test('rests toasty after a warming, and time away counts', () {
      final n = lettersRead(Nursery.starting(arrived)).critters.single
          .warmedOnce(arrived);
      const rest = Duration(seconds: 20);
      expect(EggWarmth.restFor, rest.inSeconds);
      expect(n.warmRestLeft(arrived), rest);
      expect(
        n.warmRestLeft(arrived.add(const Duration(seconds: 5))),
        const Duration(seconds: 15),
      );
      expect(n.warmRestLeft(arrived.add(rest)), Duration.zero);
      // A clock set backwards never makes it longer.
      expect(n.warmRestLeft(arrived.subtract(const Duration(days: 1))), rest);
    });

    test('doesn\'t grow out of the egg, however long it waits', () {
      final n = lettersRead(Nursery.starting(arrived)).critters.single;
      final later = n.checked(arrived.add(const Duration(days: 30)));
      expect(later.stageIn(ladybug), 0);
    });

    test('hatched, it\'s a hungry baby, and saved so', () {
      final n = lettersRead(Nursery.starting(arrived)).critters.single;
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
        // An egg that's done incubating: it wants warming.
        nursery:
            nursery ??
            lettersRead(
              Nursery.starting(arrived.subtract(EggWarmth.incubateFor)),
            ),
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: saved.add,
      )..onHatched = hatchedBugs.add;
    }

    /// A new egg that's had its first warming a while back.
    Nursery warmedOnce() => Nursery([
      lettersRead(Nursery.starting(arrived)).critters.single
          .warmedOnce(arrived.subtract(const Duration(hours: 1))),
    ]);

    testWithGame<TerrariumGame>(
      'a new egg wants its first warming at once, glowing for it',
      () => jar(lettersRead(Nursery.starting(arrived))),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        game.update(dt);
        expect(game.homeReady, isFalse);
        expect(game.incubating(c), isFalse);
        expect(game.wantsWarming(c), isTrue);
        expect(c.wantsWarmth, isTrue);
        expect(c.shining, isTrue, reason: 'it glows to be warmed');
        expect(c.glow, greaterThan(0));
      },
    );

    testWithGame<TerrariumGame>(
      'once warmed, it incubates till its home is ready: a trampoline wakes it',
      () => jar(warmedOnce()),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final stirred = <CritterSprite>[];
        game.onEggStirred = stirred.add;
        game.update(dt);
        expect(game.incubating(c), isTrue);
        expect(game.wantsWarming(c), isFalse, reason: 'not yet');
        expect(game.hungerBubbles.single.showing, isFalse);
        // Held, its ring doesn't fill.
        final warmth = c.egg!.warmth..press();
        for (var i = 0; i < 30; i++) {
          game.update(dt);
        }
        expect(warmth.fill, 0);
        warmth.lift();
        expect(stirred, isEmpty);

        // A trampoline placed (the ants still building it): it stirs.
        final trampoline = testContent.thing('trampoline')!;
        final plot = game.openSpotsFor(trampoline).first;
        expect(await game.placeOn(trampoline, plot), isNull);
        game.update(dt);
        expect(game.homeReady, isTrue);
        expect(game.incubating(c), isFalse);
        expect(game.wantsWarming(c), isTrue);
        expect(stirred, [c]);
      },
    );

    testWithGame<TerrariumGame>(
      'tidied moss gets its home ready too',
      () => jar(warmedOnce()),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        game.update(dt);
        expect(game.incubating(c), isTrue);
        game.mossTidied = true;
        game.update(dt);
        expect(game.homeReady, isTrue);
        expect(game.incubating(c), isFalse);
        expect(game.wantsWarming(c), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'with no trampoline, an egg still stirs once it\'s waited long enough',
      () => jar(warmedOnce()),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        game.update(dt);
        expect(game.incubating(c), isTrue);
        clock.wind(EggWarmth.incubateFor);
        game.update(dt);
        expect(game.incubating(c), isFalse);
        expect(game.wantsWarming(c), isTrue);
      },
    );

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
        // It wants warming: no bubble, its ring hints at it with a finger
        // pressing, as it's never been warmed.
        expect(game.wantsWarming(c), isTrue);
        expect(game.hungerBubbles.single.showing, isFalse);
        final ring = game.world.children.whereType<WarmRing>().single;
        expect(ring.hinting, isTrue);
        expect(ring.pressing, isTrue);
        expect(c.egg!.ready, isFalse, reason: 'not ready to hatch yet');
        expect(c.shining, isTrue, reason: 'it glows to be warmed');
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
        final ring = game.world.children.whereType<WarmRing>().single;
        final bubble = game.hungerBubbles.single;
        for (var i = 0; i < EggWarmth.warmingsToHatch; i++) {
          expect(bubble.showing, isFalse, reason: 'an egg has no bubble');
          expect(ring.hinting, isTrue, reason: 'it wants warming');
          // The finger shows only until its first warming.
          expect(ring.pressing, i == 0);
          final warmth = c.egg!.warmth..press();
          game.update(dt);
          expect(c.shining, isTrue, reason: 'held: it glows warm');
          expect(ring.showing, isTrue);
          expect(ring.hinting, isFalse, reason: 'held: the ring itself');
          for (var t = 0.0; t < EggWarmth.warmFor + 0.2; t += dt) {
            game.update(dt);
          }
          warmth.lift();
          if (i < EggWarmth.warmingsToHatch - 1) {
            expect(saved.last.critters.single.warmed, i + 1);
            expect(saved.last.critters.single.warmedAt, isNotNull);
            expect(c.egg!.hatching, isFalse);
            // Toasty, it rests: held again, its ring doesn't fill, and it
            // shows no hint.
            for (var t = 0.0; t < EggWarmth.cozyFor + 2.5; t += dt) {
              game.update(dt);
            }
            expect(warmth.resting, isTrue);
            expect(game.wantsWarming(c), isFalse);
            expect(ring.hinting, isFalse);
            expect(game.warmRestLeft(c), greaterThan(Duration.zero));
            warmth.press();
            for (var t = 0.0; t < 1; t += dt) {
              game.update(dt);
            }
            expect(warmth.fill, 0);
            warmth.lift();
            // Its rest is in garden time: once it's passed, it wants
            // warming again.
            clock.wind(const Duration(seconds: 20));
            game.update(dt);
            expect(game.wantsWarming(c), isTrue);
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
        expect(game.wantsABite(c), isTrue, reason: "it hatches hungry");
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
      'a baby fed long enough grows up while the jar is open: an '
      'adolescent tries its wings, hungry and not ready again at once',
      () => jar(
        Nursery([
          Nursling(
            'ladybug',
            stage: 1,
            fedFor: const Duration(hours: 5),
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
        Future<void> growUp() async {
          // It glows, ready, and waits for a tap; tapped once it's on the
          // ground and not busy, it grows up.
          for (var i = 0; i < 200 && !game.growUp(c); i++) {
            game.update(TerrariumGame.growCheckEvery);
            await game.growing;
          }
          await game.grewUp;
        }

        clock.wind(const Duration(minutes: 2));
        await growUp();
        expect(c.stage.name, 'adolescent');
        expect(c.wander.canFly, isFalse);
        expect(c.wander.canFlutter, isTrue);
        // Its wings are too soft yet: no first flight.
        expect(game.firstFlightDue(c), isFalse);
        expect(saved.last.critters.single.stage, 2);
        // Its baby meal doesn't feed it on: with nothing it eats in the jar
        // it stays an adolescent, however long it's been.
        expect(game.readyToGrow(c), isFalse);
        clock.wind(ladybug.stages[2].growTime! * 3);
        for (var i = 0; i < 5; i++) {
          game.update(TerrariumGame.growCheckEvery);
          await game.growing;
        }
        expect(game.readyToGrow(c), isFalse);
        expect(game.growUp(c), isFalse);
        expect(saved.last.critters.single.stage, 2);
        // Hatched before names, it was given one as the jar opened.
        expect(ladybug.names, contains(saved.last.critters.single.name));
      },
    );

    testWithGame<TerrariumGame>(
      'an adolescent fed through its own meals grows up, and flies',
      () => jar(
        Nursery([
          Nursling(
            'ladybug',
            stage: 2,
            fedFor: ladybug.startOf(2),
            fedUntil: arrived.add(const Duration(hours: 20)),
            // Cozy enough from a nap to grow up.
            stats: const Stats(cozy: 2),
            checkedAt: arrived,
            arrivedAt: arrived.subtract(const Duration(hours: 2)),
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.stage.name, 'adolescent');
        clock.wind(ladybug.stages[2].growTime!);
        for (var i = 0; i < 200 && !game.growUp(c); i++) {
          game.update(TerrariumGame.growCheckEvery);
          await game.growing;
        }
        await game.grewUp;
        expect(c.stage.name, 'grown');
        expect(c.wander.canFly, isTrue);
        expect(saved.last.critters.single.stage, 3);

        // Its first flight waits for the grow-up's screens ...
        expect(game.firstFlightDue(c), isTrue);
        var waits = true, noted = 0;
        game
          ..firstFlightWaits = (() => waits)
          ..onFirstFlight = (_) => noted++;
        for (var i = 0; i < 30; i++) {
          game.update(0.1);
        }
        expect(game.firstFlightDue(c), isTrue);
        expect(c.wander.gathering, isNull);
        expect(c.wander.flying, isFalse);
        // ... then it gathers itself, trembling, and takes off, sparkling.
        waits = false;
        for (var i = 0; i < 30 && c.wander.gathering == null; i++) {
          game.update(0.1);
        }
        expect(c.wander.gathering, isNotNull);
        expect(game.firstFlightDue(c), isFalse);
        expect(noted, 1);
        game.update(0);
        expect(
          game.world.children.whereType<FirstFlightSparks>(),
          hasLength(1),
        );
        final spot = game.world.children.whereType<FlightSpotlight>().single;
        for (var i = 0; i < 40 && !c.wander.flying; i++) {
          game.update(0.1);
        }
        expect(c.wander.onFirstFlight, isTrue);
        // The spot's full on it in the air, and follows it round.
        for (var i = 0; i < 20; i++) {
          game.update(0.1);
        }
        expect(spot.strength, 1);
        expect((spot.at - spot.heart).distance, lessThan(30));
        // It lands, and that was its only first flight.
        for (var i = 0; i < 400 && c.wander.flying; i++) {
          game.update(0.1);
        }
        expect(c.wander.flying, isFalse);
        expect(c.wander.onFirstFlight, isFalse);
        game
          ..update(1)
          ..update(0.1);
        expect(game.world.children.whereType<FirstFlightSparks>(), isEmpty);
        expect(game.world.children.whereType<FlightSpotlight>(), isEmpty);
        expect(noted, 1);
      },
    );
  });
}
