import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, kindOf, planted, soak;

/// The first session (`docs/first-session-plan.md`): quick early stages,
/// the first day's litter beside the fern, the nudge and the away hint.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('quick early stages', () {
    for (final id in ['fern', 'fittonia']) {
      test('a $id\'s first two stages take a two- and a four-minute '
          'watering, then hours', () {
        final type = kindOf(id)!;
        expect(type.wateringsAt(0), 1);
        expect(type.wateringsAt(1), 1);
        expect(type.stages[0].growTime, const Duration(minutes: 2));
        expect(type.stages[1].growTime, const Duration(minutes: 4));
        // A watering grows a whole stage: two minutes, then four, then
        // hours.
        var plant = Plant(id, plot: Garden.startingPlot, plantedAt: planted);
        plant = plant.watered(type, planted);
        expect(plant.dryIn(type, planted), const Duration(minutes: 2));
        expect(
          type.stepEnd(type.growthTo(1)) - type.growthTo(1),
          const Duration(minutes: 4),
        );
        expect(
          type.stepEnd(type.growthTo(2)) - type.growthTo(2),
          greaterThanOrEqualTo(const Duration(hours: 1)),
        );
      });
    }

    test('the baby grows up after 8 minutes of being fed', () {
      final ladybug = testContent.critter('ladybug');
      expect(ladybug.stages[1].growTime, const Duration(minutes: 8));
    });
  });

  testWithGame<TerrariumGame>(
    'a first jar starts with bare moss: litter drifts in later, on its own',
    () => TerrariumGame(
      critters: const [],
      content: testContent,
      now: () => planted,
    ),
    (game) async {
      await game.ready();
      expect(game.litter.pieces, isEmpty);
      expect(
        game.litter.next.difference(planted),
        greaterThanOrEqualTo(Litter.every.fewest),
      );
    },
  );

  test('the nudge picks a hungry bug, then water, litter, planting, paint', () {
    JarTool? pick({
      bool hungry = false,
      bool toWater = false,
      bool toRake = false,
      int plants = 3,
      bool painted = true,
    }) => toolToNudge(
      hungry: hungry,
      toWater: toWater,
      toRake: toRake,
      plants: plants,
      painted: painted,
    );
    expect(pick(hungry: true, toWater: true, toRake: true), JarTool.feed);
    expect(pick(toWater: true, toRake: true), JarTool.water);
    expect(pick(toRake: true, plants: 1), JarTool.rake);
    expect(pick(plants: 1, painted: false), JarTool.plant);
    expect(pick(plants: 2, painted: false), JarTool.paint);
    expect(pick(plants: 2), JarTool.plant);
    expect(pick(), isNull);
  });

  group('settling', () {
    late FakeClock clock;

    TerrariumGame jar({Nursery? nursery}) {
      clock = FakeClock(planted);
      return TerrariumGame(
        critters: const [],
        content: testContent,
        nursery: nursery,
        now: clock.call,
        withLitter: false,
      );
    }

    testWithGame<TerrariumGame>(
      'the jar settles once the fern is on an hours-long watering',
      jar,
      (game) async {
        await game.ready();
        expect(game.settledForAWhile, isFalse, reason: 'it wants water');
        for (var i = 0; i < 2; i++) {
          await soak(game, clock);
        }
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 2);
        expect(game.settledForAWhile, isFalse, reason: 'dry again');
        game.water(sprite);
        expect(game.wateredThisVisit, 3);
        expect(game.settledForAWhile, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'not while a bug is hungry',
      () => jar(
        nursery: Nursery([
          Nursling(
            'ladybug',
            stage: 1,
            checkedAt: planted,
            arrivedAt: planted.subtract(const Duration(hours: 1)),
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        for (var i = 0; i < 2; i++) {
          await soak(game, clock);
        }
        game.water(game.plantSprites.single);
        expect(game.anyoneHungry, isTrue);
        expect(game.settledForAWhile, isFalse);
      },
    );
  });
}
