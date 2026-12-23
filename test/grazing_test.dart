import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/graze.dart';
import 'package:little_critters/world/grazing.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 13, 9);

/// Grown bugs eat grown plants by themselves (`docs/nectar-plan.md`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ladybug = testContent.critter('ladybug');
  final fittonia = testContent.plant('fittonia');

  /// A grown ladybug, last full until [fedUntil] (never fed if null).
  Nursling grown({DateTime? fedUntil}) {
    final n = Nursling(
      'ladybug',
      stage: ladybug.stages.length - 1,
      checkedAt: arrived,
      arrivedAt: arrived,
    );
    return fedUntil == null ? n : n.ate(fedUntil.subtract(Nursling.biteFill));
  }

  Plant grownFittonia(String plot) =>
      Plant('fittonia', plot: plot, stage: fittonia.stages.length - 1);

  test('every plant a bug eats can be eaten: it has bites', () {
    for (final c in testContent.critters) {
      for (final id in c.eats) {
        expect(testContent.plant(id).bites, isNotNull, reason: id);
      }
    }
    expect(fittonia.bites!.perSide, 2);
  });

  test('every stage out of its egg grazes; eggs don\'t', () {
    expect(Grazing.grazes(ladybug, ladybug.grown), isTrue);
    expect(Grazing.grazes(ladybug, ladybug.stages[1]), isTrue);
    expect(Grazing.grazes(ladybug, ladybug.stages[2]), isTrue);
    expect(Grazing.grazes(ladybug, ladybug.stages.first), isFalse);
  });

  test('a baby\'s bite fills it for a meal; with all its meals eaten it '
      'stops, till it grows up', () {
    final baby = ladybug.stages[1];
    expect(baby.mealTime, baby.sipTime);
    expect(baby.mealTime, baby.growTime! ~/ baby.sips);
    expect(ladybug.grown.mealTime, Nursling.biteFill);
    var n = Nursling('ladybug', stage: 1, checkedAt: arrived);
    expect(Grazing.eatsNow(ladybug, n, arrived), isTrue);
    var t = arrived;
    for (var i = 0; i < baby.sips; i++) {
      n = n.ate(t, lasts: baby.mealTime);
      t = t.add(baby.mealTime);
    }
    expect(n.checked(t).toGrowIn(ladybug), Duration.zero);
    expect(
      Grazing.eatsNow(ladybug, n, t),
      isFalse,
      reason: 'it waits on Happy',
    );
  });

  test('a bite fills a grown bug for a while, then it\'s hungry again', () {
    final n = grown().ate(arrived);
    expect(n.hungry(arrived), isFalse);
    expect(n.hungry(arrived.add(Nursling.biteFill)), isTrue);
    // A bite in the past doesn't count fed time twice.
    final later = grown().ate(arrived.add(const Duration(hours: 1)));
    expect(later.ate(arrived).fedFor, later.fedFor);
  });

  test('a meal is mouthfuls of reach, chomp, tug, chew, then lick its '
      'lips and beam; it lasts a while, and the bite is taken once, on the '
      'first chomp', () {
    expect(Graze.length, greaterThan(8), reason: 'it settles in to eat');
    final g = Graze();
    final seen = <CritterPose>[];
    var bites = 0;
    while (!g.done) {
      if (seen.isEmpty || seen.last != g.pose) seen.add(g.pose);
      g.update(1 / 60);
      if (g.takeBite()) {
        bites++;
        expect(g.pose, CritterPose.chomp);
      }
    }
    expect(bites, 1);
    expect(seen.take(3), [
      CritterPose.reach,
      CritterPose.chomp,
      CritterPose.tug,
    ]);
    expect(seen, containsAllInOrder([CritterPose.munch, CritterPose.yum]));
    expect(seen.where((p) => p == CritterPose.chomp).length, Graze.mouthfuls);
    expect(seen.last, CritterPose.happy);
  });

  group('while the jar was closed', () {
    final map = TerrariumMap.planter;

    ({List<Plant> plants, List<Nursling?> nurslings, int bites}) away(
      List<Plant> plants,
      List<Nursling?> nurslings,
      Duration gone, {
      List<Offset>? at,
    }) => Grazing.catchUp(
      plants: plants,
      nurslings: nurslings,
      critterAt: at ?? [for (final _ in nurslings) map.node('middleWest').at],
      plantType: testContent.plant,
      critterType: testContent.critter,
      footOf: (p) => map.bed.footOf(p.plot),
      now: arrived.add(gone),
    );

    test('a hungry grown bug ate a bite each time it went hungry, no more', () {
      final r = away(
        [grownFittonia('r3c2')],
        [grown(fedUntil: arrived)],
        const Duration(minutes: 150),
      );
      // Hungry at 0h, 1h and 2h.
      expect(r.bites, 3);
      final p = r.plants.single;
      expect(p.bittenAt(fittonia, p.bitesAt!).total, 3);
      expect(r.nurslings.single!.fedUntil, p.bitesAt!.add(Nursling.biteFill));
      expect(
        r.nurslings.single!.hungry(arrived.add(const Duration(minutes: 150))),
        isFalse,
      );
    });

    test('it never ate a plant past its bites, nor one that isn\'t its '
        'food or isn\'t grown', () {
      final r = away(
        [
          Plant('fern', plot: 'r3c1', stage: 3),
          Plant('fittonia', plot: 'r3c3', stage: 1),
          grownFittonia('r3c2'),
        ],
        [grown(fedUntil: arrived)],
        const Duration(days: 3),
      );
      expect(r.bites, fittonia.bites!.perSide * 2);
      expect(r.plants[0].bitesAt, isNull);
      expect(r.plants[1].bitesAt, isNull);
      // Hungry now, with nothing left: it goes once the jar opens.
      expect(
        r.nurslings.single!.hungry(arrived.add(const Duration(days: 3))),
        isTrue,
      );
    });

    test('a grown fern is eaten too', () {
      final fern = testContent.plant('fern');
      final r = away(
        [Plant('fern', plot: 'r3c2', stage: fern.stages.length - 1)],
        [grown(fedUntil: arrived)],
        const Duration(hours: 1),
      );
      expect(r.bites, 1);
      expect(r.plants.single.bites.total, 1);
    });

    test('two bugs never take the same bite, and a full one waits', () {
      final r = away(
        [grownFittonia('r3c2')],
        [
          grown(fedUntil: arrived),
          grown(fedUntil: arrived.add(const Duration(minutes: 10))),
          grown(fedUntil: arrived.add(const Duration(hours: 10))),
        ],
        const Duration(minutes: 30),
      );
      expect(r.bites, 2);
      expect(r.plants.single.bites.total, 2, reason: 'one each');
      expect(r.nurslings[2]!.fedUntil, arrived.add(const Duration(hours: 10)));
    });

    test('nothing is eaten when nobody went hungry; eggs never graze', () {
      final r = away(
        [grownFittonia('r3c2')],
        [Nursery.starting(arrived).critters.single, null],
        const Duration(hours: 5),
      );
      expect(r.bites, 0);
      expect(r.plants.single.bitesAt, isNull);
    });

    test('a baby eats its meals while the jar is closed', () {
      final baby = ladybug.stages[1];
      final n = Nursling(
        'ladybug',
        stage: 1,
        checkedAt: arrived,
        arrivedAt: arrived,
      ).ate(arrived, lasts: baby.mealTime);
      final r = away([grownFittonia('r3c2')], [n], const Duration(hours: 5));
      expect(r.bites, baby.sips - 1, reason: 'its meals, then it stops');
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> nurseries;
    late List<Garden> gardens;

    TerrariumGame jar(List<Plant> plants, Nursling n) {
      clock = FakeClock(arrived);
      nurseries = [];
      gardens = [];
      return TerrariumGame(
        content: testContent,
        plants: plants,
        nursery: Nursery([n]),
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: nurseries.add,
        onGardenChanged: gardens.add,
      );
    }

    // Closed after its first meal, opened the next day.
    final baby = ladybug.stages[1];
    testWithGame<TerrariumGame>(
      'a baby\'s meals while the jar was closed count: it\'s ready to grow '
      'up on the first return, and stopped eating at its last',
      () {
        final game = jar(
          [grownFittonia('r3c2')],
          Nursling(
            'ladybug',
            stage: 1,
            checkedAt: arrived,
            arrivedAt: arrived,
            stats: const Stats(happy: 2),
          ).ate(arrived, lasts: baby.mealTime),
        );
        clock.time = arrived.add(const Duration(hours: 22));
        return game;
      },
      (game) async {
        await game.ready();
        final n = nurseries.last.critters.single;
        expect(n.fedFor, baby.growTime);
        expect(n.checkedAt, clock.time);
        expect(game.readyToGrow(game.critterSprites.single), isTrue);
        expect(
          game.plantSprites.single.plant.bites.total,
          baby.sips - 1,
          reason: 'it left the rest of the plant',
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a hungry grown bug walks to a grown fittonia\'s eating spot and takes '
      'a bite from that side; then it\'s full',
      () => jar([grownFittonia('r3c2')], grown(fedUntil: arrived)),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final s = game.plantSprites.single;
        expect(game.wantsABite(c), isTrue);
        expect(game.nothingToEat(c), isFalse);
        expect(game.isHungry(c), isFalse, reason: 'it wants no nectar');
        await game.grow();
        expect(c.wander.grazing, isTrue);
        var reached = false;
        for (var t = 0.0; t < 90; t += 1 / 30) {
          game.update(1 / 30);
          await game.growing;
          if (c.wander.grazingNow != null && !c.wander.turning) {
            reached = true;
            final side = c.at.dx < s.foot.dx ? PlantSide.left : PlantSide.right;
            final spot = game.map.spotNode(s.plant.plot, side)!;
            expect(c.at, spot.at, reason: 'it eats from its spot');
            expect(
              c.facing,
              side == PlantSide.left ? Facing.right : Facing.left,
              reason: 'facing the plant',
            );
          }
          if (reached && !c.wander.grazing) break;
        }
        expect(reached, isTrue);
        expect(s.plant.bitesLeft(s.type, game.gardenTime), 3);
        expect(game.wantsABite(c), isFalse);
        expect(nurseries.last.critters.single.hungry(game.gardenTime), isFalse);
        expect(gardens.last.plants.single.bites.total, 1);
      },
    );

    testWithGame<TerrariumGame>(
      'with nothing grown to eat it just waits, with a leaf in its bubble',
      () => jar([
        Plant('fittonia', plot: 'r3c2', stage: 1),
        Plant('fern', plot: 'r3c1', stage: 3),
      ], grown(fedUntil: arrived)),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(game.nothingToEat(c), isTrue);
        for (var i = 0; i < 5; i++) {
          await game.grow();
        }
        expect(c.wander.grazing, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'opened after a while away, the plant has bites out of it and the bug '
      'is full',
      () {
        final game = jar([grownFittonia('r3c2')], grown(fedUntil: arrived));
        clock.wind(const Duration(minutes: 75));
        return game;
      },
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final s = game.plantSprites.single;
        expect(s.plant.bittenAt(s.type, game.gardenTime).total, 2);
        expect(s.bitten.total, 2, reason: 'shown eaten');
        expect(game.wantsABite(c), isFalse);
        expect(gardens.last.plants.single.bites.total, 2);
      },
    );
  });
}
