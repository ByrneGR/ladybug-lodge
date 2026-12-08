import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/sowing_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/sowing.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  group('Sowing', () {
    test('digs, then the seed, then pats, then water', () {
      expect(
        [for (var i = 0; i <= Sowing.total; i++) Sowing.phaseOf(i)],
        [
          for (var i = 0; i < Sowing.digs; i++) SowPhase.dig,
          SowPhase.sow,
          for (var i = 0; i < Sowing.pats; i++) SowPhase.pat,
          SowPhase.water,
        ],
      );
    });

    test('the hole deepens as it is dug and fills as it is patted', () {
      final depths = [
        for (var i = 0; i <= Sowing.total; i++) Sowing.holeDepth(i),
      ];
      expect(depths.first, 0);
      expect(depths[Sowing.digs], 1);
      expect(depths[Sowing.digs + 1], 1, reason: 'the seed lies in it');
      expect(depths.last, 0);
      for (var i = 1; i <= Sowing.digs; i++) {
        expect(depths[i], greaterThan(depths[i - 1]));
      }
      for (var i = Sowing.digs + 2; i <= Sowing.total; i++) {
        expect(depths[i], lessThan(depths[i - 1]));
      }
      expect(
        [
          for (var i = 0; i <= Sowing.total; i++)
            if (Sowing.seedShows(i)) i,
        ],
        [Sowing.digs + 1],
      );
    });

    test('reads only a count it can use', () {
      expect(Sowing.read(0), 0);
      expect(Sowing.read(Sowing.total), Sowing.total);
      for (final bad in [null, -1, Sowing.total + 1, '2', 1.5]) {
        expect(Sowing.read(bad), isNull, reason: '$bad');
      }
    });
  });

  group('a seed', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    Plant seed([int steps = 0]) =>
        Plant('mushroom', plot: 'r4c2', plantedAt: now, sowing: steps);

    test('wants water only once patted down, and never grows till then', () {
      for (var i = 0; i < Sowing.total; i++) {
        expect(seed(i).canWater(mushroom, now), isFalse, reason: '$i');
      }
      final sown = seed(Sowing.total);
      expect(sown.sown, isTrue);
      expect(sown.canWater(mushroom, now), isTrue);
      final later = now.add(const Duration(days: 3));
      expect(sown.growthAt(mushroom, later), Duration.zero);
      expect(sown.canWater(mushroom, later), isTrue, reason: 'it waits');
    });

    test('steps along, keeping everything else', () {
      var p = seed().copyWith(color: 1);
      for (var i = 0; i < Sowing.total; i++) {
        p = p.sowStep();
      }
      expect(p.sowing, Sowing.total);
      expect(p.color, 1);
      expect(p.plantedAt, now);
      expect(p.copyWith(stage: 0).sowing, Sowing.total);
    });

    test('sprouts at its first watering, which counts toward growing', () {
      final woke = seed(Sowing.total).watered(mushroom, now);
      expect(woke.isSeed, isFalse);
      expect(woke.wateredAt, now);
      expect(woke.dryIn(mushroom, now), isNotNull);
      final later = now.add(mushroom.wetTime);
      expect(woke.growthAt(mushroom, later), greaterThan(Duration.zero));
    });

    test('is saved and read back as far as it got', () {
      for (final steps in [0, 2, Sowing.total]) {
        final back = Garden.fromJson(Garden([seed(steps)]).toJson())!
            .plants
            .single;
        expect(back.sowing, steps);
      }
      final sprout = Garden.fromJson(
        Garden([Plant('mushroom', plot: 'r4c2', plantedAt: now)]).toJson(),
      )!;
      expect(sprout.plants.single.sowing, isNull);
      expect(sprout.toJson().toString(), isNot(contains('sowing')));
      // A count it can't read is a sprout: it still grows.
      final odd = Garden.fromJson({
        'plants': [
          {'kind': 'mushroom', 'plot': 'r4c2', 'sowing': 99},
        ],
      })!;
      expect(odd.plants.single.sowing, isNull);
    });
  });

  group('sowing in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;

    TerrariumGame jar({bool reduceMotion = false}) {
      clock = FakeClock(planted);
      saved = [];
      return TerrariumGame(
        map: TerrariumMap.lodge,
        content: testContent,
        now: clock.call,
        onGardenChanged: saved.add,
        withLitter: false,
      )..reduceMotion = reduceMotion;
    }

    const plot = 'r4c2';
    ui.Offset footOf(TerrariumGame game) => game.map.bed.footOf(plot);

    Future<PlantSprite> sowSeed(TerrariumGame game) async {
      await game.ready();
      expect(await game.plantOn(mushroom, plot, sow: true), isNull);
      await game.ready();
      final seed = game.plantOnPlot(plot)!;
      game.startSowing(seed);
      await game.ready();
      return seed;
    }

    testWithGame<TerrariumGame>('the trowel flies soil about as it digs', jar, (
      game,
    ) async {
      final seed = await sowSeed(game);
      expect(game.world.children.whereType<SowingSprite>(), hasLength(1));
      final effects = game.sowingEffects!;
      expect(effects.busy, isFalse);
      expect(game.sowTapAt(footOf(game)), SowTap.dug);
      expect(effects.busy, isTrue, reason: 'a scoop is in the air');
      game.update(1);
      expect(effects.busy, isFalse, reason: 'and lands');
      expect(seed.plant.sowing, 1);
    });

    testWithGame<TerrariumGame>('a tap away from the plot does nothing', jar, (
      game,
    ) async {
      final seed = await sowSeed(game);
      final away = footOf(game) + const ui.Offset(0, -120);
      expect(game.sowTapAt(away), SowTap.missed);
      expect(seed.plant.sowing, 0);
    });

    testWithGame<TerrariumGame>(
      'put away mid-dig, it picks up where it was',
      jar,
      (game) async {
        final seed = await sowSeed(game);
        game
          ..sowTapAt(footOf(game))
          ..sowTapAt(footOf(game))
          ..stopSowing();
        expect(game.sowing, isNull);
        expect(saved.last.plants.last.sowing, 2);
        game.startSowing(seed);
        expect(game.sowing, seed);
        expect(game.sowTapAt(footOf(game)), SowTap.holeDug);
      },
    );

    testWithGame<TerrariumGame>(
      'nothing flies with Reduce Motion, and it still sows',
      () => jar(reduceMotion: true),
      (game) async {
        final seed = await sowSeed(game);
        for (var i = 0; i < Sowing.total; i++) {
          game.sowTapAt(footOf(game));
          expect(game.sowingEffects?.busy ?? false, isFalse);
        }
        expect(seed.plant.sown, isTrue);
        game.water(seed);
        expect(seed.popping, isFalse);
        expect(seed.plant.isSeed, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a saved seed comes back as far as it got',
      () {
        clock = FakeClock(planted);
        saved = [];
        return TerrariumGame(
          map: TerrariumMap.lodge,
          content: testContent,
          now: clock.call,
          onGardenChanged: saved.add,
          withLitter: false,
          plants: [
            Plant('mushroom', plot: plot, plantedAt: planted, sowing: 2),
          ],
        );
      },
      (game) async {
        await game.ready();
        final seed = game.plantOnPlot(plot)!;
        expect(seed.plant.sowing, 2);
        expect(game.world.children.whereType<SowingSprite>(), hasLength(1));
        expect(game.anyToWater, isFalse, reason: 'not patted down yet');
      },
    );
  });
}
