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
    // Each stage's time in minutes, curl to grown: the fittonia (the
    // first food, `docs/food-loop-plan.md`) in four, so a first visit sees
    // it grown and grazed; the fern over about seven hours, the plant that
    // grows overnight (`docs/pacing-plan.md`).
    const stageTimes = {
      'fern': [15, 60, 120, 240],
      'fittonia': [1, 1, 2],
    };
    for (final MapEntry(key: id, value: minutes) in stageTimes.entries) {
      test('a $id grows up a watering a stage', () {
        final type = kindOf(id)!;
        expect(type.stages, hasLength(minutes.length + 1));
        for (var i = 0; i < minutes.length; i++) {
          expect(type.wateringsAt(i), 1);
          expect(
            type.stages[i].growTime!.inSeconds,
            closeTo(minutes[i] * 60, 1),
            reason: 'stage $i',
          );
          // A watering grows a whole stage.
          final from = type.growthTo(i);
          expect(
            (type.stepEnd(from) - from).inSeconds,
            closeTo(minutes[i] * 60, 1),
          );
        }
        var plant = Plant(id, plot: Garden.startingPlot, plantedAt: planted);
        plant = plant.watered(type, planted);
        expect(
          plant.dryIn(type, planted)!.inSeconds,
          closeTo(minutes.first * 60, 1),
        );
      });
    }

    test('the baby grows up after 4 hours of being fed, the adolescent '
        'after 16 more', () {
      // Hours, not minutes: the baby is ready on the first return and the
      // adolescent is grown on day 2 or 3 (`docs/pacing-plan.md`).
      final ladybug = testContent.critter('ladybug');
      expect(ladybug.stages[1].growTime, const Duration(hours: 4));
      expect(ladybug.stages[2].growTime, const Duration(hours: 16));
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

  test('a first jar is bare: no plant, nothing planted for the player', () {
    expect(Garden.starting.plants, isEmpty);
  });

  test('a drift can be called in sooner, never put off', () {
    var now = planted;
    final litter = Litter(
      now: () => now,
      saved: LitterState(next: planted.add(Litter.firstWait)),
    );
    expect(litter.next, planted.add(Litter.firstWait));
    expect(litter.driftBy(planted.add(const Duration(seconds: 3))), isTrue);
    expect(litter.driftBy(planted.add(const Duration(hours: 1))), isFalse);
    expect(litter.next, planted.add(const Duration(seconds: 3)));
    now = litter.next;
    expect(litter.drift(keepOff: (_) => false), isNotEmpty);
  });

  var clockNow = planted;
  testWithGame<TerrariumGame>(
    'the tidy-up step\'s breeze blows leaves in on a gust, moments later',
    () {
      clockNow = planted;
      return TerrariumGame(
        critters: const [],
        content: testContent,
        now: () => clockNow,
        litter: LitterState(next: planted.add(Litter.firstWait)),
      );
    },
    (game) async {
      await game.ready();
      var drifts = 0;
      game.onDrift = (_) => drifts++;
      expect(game.breezeSoon(), isTrue);
      game.update(1 / 60);
      expect(game.litter.pieces, isEmpty, reason: 'a moment later');
      clockNow = planted.add(const Duration(seconds: 4));
      game.update(1 / 60);
      expect(game.litter.pieces.length, greaterThanOrEqualTo(Litter.pileOf));
      expect(drifts, 1);
      expect(game.breeze.front, isNotNull, reason: 'it rides in on a gust');
      expect(game.breezeSoon(), isFalse, reason: 'leaves are lying there');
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
    expect(pick(plants: 1, painted: false), JarTool.shop);
    expect(pick(plants: 2, painted: false), JarTool.paint);
    expect(pick(plants: 2), JarTool.shop);
    expect(pick(), isNull);
  });

  group('settling', () {
    late FakeClock clock;

    TerrariumGame jar({Nursery? nursery}) {
      clock = FakeClock(planted);
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: const [starterFern],
        nursery: nursery,
        now: clock.call,
        withLitter: false,
      );
    }

    testWithGame<TerrariumGame>('the jar settles once the fern is grown', jar, (
      game,
    ) async {
      await game.ready();
      expect(game.settledForAWhile, isFalse, reason: 'it wants water');
      for (var i = 0; i < 3; i++) {
        await soak(game, clock);
      }
      final sprite = game.plantSprites.single;
      expect(sprite.stage, 3);
      expect(game.settledForAWhile, isFalse, reason: 'dry again');
      await soak(game, clock);
      expect(sprite.stage, 4);
      expect(game.wateredThisVisit, 4);
      expect(game.settledForAWhile, isTrue);
    });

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
        for (var i = 0; i < 4; i++) {
          await soak(game, clock);
        }
        // Hungry, it heads off for a bite by itself, so it may have eaten
        // by now; till it has, the jar isn't settled.
        final bug = game.critterSprites.single;
        if (game.wantsABite(bug)) expect(game.settledForAWhile, isFalse);
        expect(game.wantsABite(bug) || game.isFull(bug), isTrue);
      },
    );
  });
}
