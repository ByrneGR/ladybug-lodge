import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeClock clock;
  late List<Garden> saved;

  TerrariumGame jar({List<Plant>? plants, List<Critter>? critters}) {
    clock = FakeClock(planted);
    saved = [];
    return TerrariumGame(
      critters: critters ?? const [],
      content: testContent,
      plants: plants ?? const [starterFern],
      now: clock.call,
      onGardenChanged: saved.add,
    );
  }

  int splashes(TerrariumGame game) =>
      game.world.children.whereType<WaterSplash>().length;

  test(
    'the thirsty drop is closed in by its outline, so it reads anywhere',
    () {
      const drop = WateringGuide.drop;
      String at(int r, int c) =>
          r < 0 || r >= drop.length || c < 0 || c >= drop[r].length
          ? '.'
          : drop[r][c];
      for (var r = 0; r < drop.length; r++) {
        expect(drop[r].length, drop.first.length);
        for (var c = 0; c < drop[r].length; c++) {
          final v = drop[r][c];
          if (v == '.') continue;
          expect(WateringGuide.colors, contains(v));
          expect(Palette.all, contains(WateringGuide.colors[v]));
          if (v == 'o') continue;
          // Water never touches the clear: the outline is all round it.
          for (final (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
            expect(at(r + dr, c + dc), isNot('.'), reason: 'row $r col $c');
          }
        }
      }
      expect(WateringGuide.halo, isNotEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'a drop shows over a thirsty plant even with the can put away',
    jar,
    (game) async {
      await game.ready();
      expect(game.watering, isFalse);
      expect(game.world.children.whereType<WateringGuide>(), hasLength(1));
      expect(game.thirstyTops(), [game.topOf(game.plantSprites.single)]);
    },
  );

  testWithGame<TerrariumGame>(
    'a tap on a dry plant waters it: a splash, and it is saved',
    jar,
    (game) async {
      await game.ready();
      final sprite = game.plantSprites.single;
      expect(game.anyToWater, isTrue);
      game.startWatering();
      await game.ready();
      expect(game.watering, isTrue);
      expect(game.thirstyTops(), [game.topOf(sprite)]);
      final tap = game.wateringTapAt(sprite.foot.translate(0, -2));
      expect(tap.kind, WateringTapKind.watered);
      expect(tap.note, 'Fern · Growing');
      await game.ready();
      expect(splashes(game), 1);
      expect(saved.last.plants.single.wateredAt, planted);
      expect(game.anyToWater, isFalse);
      expect(game.thirstyTops(), isEmpty, reason: 'no drop over a wet one');
      // The splash goes once it's done.
      game.update(WaterSplash.duration + 0.01);
      await game.ready();
      expect(splashes(game), 0);
      game.stopWatering();
      expect(game.watering, isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'a wet plant says when to water again, a grown one that it is grown',
    jar,
    (game) async {
      await game.ready();
      final sprite = game.plantSprites.single;
      game.startWatering();
      game.wateringTapAt(sprite.foot);
      clock.wind(const Duration(minutes: 14, seconds: 40));
      final wet = game.wateringTapAt(sprite.foot);
      expect(wet.kind, WateringTapKind.stillWet);
      expect(wet.note, 'Still wet · Water again in 20s');
      final miss = game.wateringTapAt(const ui.Offset(2, 2));
      expect(miss.kind, WateringTapKind.missed);
      expect(miss.note, isNull);
    },
  );

  testWithGame<TerrariumGame>(
    'a grown plant needs no water',
    () => jar(
      plants: const [Plant('mushroom', plot: Garden.startingPlot, stage: 3)],
    ),
    (game) async {
      await game.ready();
      expect(game.anyToWater, isFalse);
      final tap = game.wateringTapAt(game.plantSprites.single.foot);
      expect(tap.kind, WateringTapKind.grown);
      // Unmisted, it makes no nectar: it wants misting, not water.
      expect(tap.note, 'Mushroom · Mist it for nectar');
    },
  );

  testWithGame<TerrariumGame>(
    'waterings close together are a run, each a step up',
    () => jar(
      plants: const [
        Plant('mushroom', plot: 'r2c1'),
        Plant('mushroom', plot: 'r3c2'),
        Plant('mushroom', plot: 'r2c3'),
      ],
    ),
    (game) async {
      await game.ready();
      final steps = [for (final s in game.plantSprites) game.water(s).step];
      expect(steps, [0, 1, 2]);
      expect(splashes(game), 0, reason: 'not added till the next frame');
      await game.ready();
      final bubbles = game.world.children.whereType<WaterSplash>().map(
        (s) => WateringRun.bubbles(s.step),
      );
      expect(bubbles, [0, 0, 2]);
    },
  );

  testWithGame<TerrariumGame>('a run ends after a pause', jar, (game) async {
    await game.ready();
    final sprite = game.plantSprites.single;
    expect(game.water(sprite).step, 0);
    clock.wind(const Duration(hours: 1));
    game.update(WateringRun.gap.inMilliseconds / 1000 + 0.1);
    expect(game.water(sprite).step, 0);
  });

  testWithGame<TerrariumGame>('with Reduce Motion there is no splash', jar, (
    game,
  ) async {
    game.reduceMotion = true;
    await game.ready();
    game.water(game.plantSprites.single);
    await game.ready();
    expect(splashes(game), 0);
    expect(saved.last.plants.single.wateredAt, planted);
  });

  testWithGame<TerrariumGame>(
    'the ladybug nearby turns to look at a watering',
    () => jar(critters: TerrariumGame.startingCritters),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single.wander;
      expect(bug.noticing, isNull);
      game.water(game.plantSprites.single);
      expect(bug.noticing, game.plantFeet.single);
    },
  );

  test('the splash draws every frame of a run without throwing', () {
    for (var step = 0; step < 6; step++) {
      for (final top in [
        const ui.Offset(160, 250),
        const ui.Offset(160, 294),
        const ui.Offset(160, 30),
      ]) {
        final splash = WaterSplash(
          const ui.Offset(160, 302),
          top: top,
          step: step,
        );
        for (var t = 0.0; t < WaterSplash.duration; t += 1 / 60) {
          final recorder = ui.PictureRecorder();
          splash.render(ui.Canvas(recorder));
          recorder.endRecording().dispose();
          splash.update(1 / 60);
        }
      }
    }
  });

  test('the splash pours from high over the plant onto it and its soil', () {
    const foot = ui.Offset(160.4, 301.7), top = ui.Offset(160.4, 250.2);
    const width = 52.0;
    final seen = <int>{};
    for (var t = 0.0; t < WaterSplash.duration; t += 0.01) {
      for (final (:x, :y, :speed) in WaterSplash.dropsAt(
        t,
        foot,
        top,
        width,
        0,
      )) {
        expect(y, lessThanOrEqualTo(foot.dy.floor() + 2), reason: 'not below');
        expect(
          y,
          greaterThan(top.dy - WaterSplash.over - WaterSplash.overSpread - 1),
        );
        expect(x, inInclusiveRange(132, 189), reason: 'over its soil');
        expect(speed, inInclusiveRange(0, 1));
        seen.add(x);
      }
    }
    expect(seen.length, greaterThan(10), reason: 'spread out, not a column');
    final drops = WaterSplash.drops(foot, top, width, 0);
    expect(drops.length, WateringRun.splashDrops(0));
    expect(drops.where((d) => d.onCap), isNotEmpty, reason: 'some hit its cap');
    expect(drops.where((d) => !d.onCap).length, greaterThan(drops.length / 2));
    for (final d in drops) {
      expect(
        d.startY,
        lessThan(top.dy - WaterSplash.over + 1),
        reason: 'starts well over the plant',
      );
      expect(
        (d.x0 - foot.dx).abs(),
        lessThanOrEqualTo((d.x - foot.dx).abs()),
        reason: 'fans out as it falls',
      );
      expect(
        WaterSplash.landOf(d) + WaterSplash.crownTime + 0.2,
        lessThan(WaterSplash.duration),
      );
    }
    // A seed has no cap: every drop lands on its soil.
    final seed = WaterSplash.drops(foot, foot.translate(0, -8), width, 0);
    expect(seed.where((d) => d.onCap), isEmpty);
    // Never higher than the art's top.
    final high = WaterSplash.drops(foot, const ui.Offset(160, 20), width, 0);
    expect(high.map((d) => d.startY), everyElement(WaterSplash.minStartY));
    expect(WateringRun.splashDrops(0), 16);
    expect(WateringRun.splashDrops(9), 24);
    expect(WateringRun.sparkles(0), 4);
    expect(WateringRun.sparkles(9), 8);
    expect(WateringRun.splashScale(4), closeTo(1.4, 1e-9));
    expect(
      [for (var i = 0; i < 6; i++) WateringRun.tap(i)],
      [0, 0, 1, 1, 2, 2],
    );
  });

  test('waits read short and plain', () {
    expect(WateringTap.waitLabel(const Duration(seconds: 20)), '20s');
    expect(WateringTap.waitLabel(const Duration(seconds: 61)), '2m');
    expect(WateringTap.waitLabel(Duration.zero), 'a moment');
    expect(WateringTap.waitLabel(const Duration(minutes: 40)), '40m');
    expect(WateringTap.waitLabel(const Duration(hours: 2)), '2h');
    expect(
      WateringTap.waitLabel(const Duration(hours: 2, minutes: 9, seconds: 5)),
      '2h 10m',
    );
  });

  group('wet soil', () {
    testWithGame<TerrariumGame>(
      'a watered plant\'s soil shows wet, darker, until it dries',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        final patch = game.soilPatches.single;
        final stages = sprite.type.stages.length;
        expect(patch.wet, isFalse);
        expect(patch.slot.cell, 0);
        final dry = (await patch.slot.batch.pixelsOf(patch.slot)).occlusion;
        game.water(sprite);
        expect(patch.wet, isTrue);
        expect(patch.slot.cell, stages, reason: 'the wet row');
        final wet = (await patch.slot.batch.pixelsOf(patch.slot)).occlusion;
        var darker = 0;
        for (var i = 0; i < wet.length; i += 4) {
          expect(wet[i], greaterThanOrEqualTo(dry[i]));
          if (wet[i] > dry[i]) darker++;
        }
        expect(darker, greaterThan(wet.length ~/ 4 ~/ 3));
        clock.wind(const Duration(minutes: 14, seconds: 59));
        await game.grow();
        expect(patch.wet, isTrue);
        clock.wind(const Duration(seconds: 1));
        await game.grow();
        expect(patch.wet, isFalse);
        expect(patch.slot.cell, lessThan(stages), reason: 'the dry row');
      },
    );

    testWithGame<TerrariumGame>(
      'a jar opened while a plant is wet shows it wet',
      () => jar(
        plants: [
          Plant(
            'mushroom',
            plot: Garden.startingPlot,
            wateredAt: planted.subtract(const Duration(minutes: 10)),
          ),
        ],
      ),
      (game) async {
        await game.ready();
        expect(game.soilPatches.single.wet, isTrue);
      },
    );
  });

  group('the plant card', () {
    final mushroom = testContent.plant('mushroom');
    DateTime after(double hours) =>
        planted.add(Duration(minutes: (hours * 60).round()));

    test('its slots fill as a watering soaks in', () {
      final plant = const Plant('mushroom', plot: 'r3c2');
      expect(plant.wateringSteps(mushroom, after(0)), (
        done: 0,
        needed: 2,
        current: 0.0,
      ));
      final wet = plant.watered(mushroom, after(0));
      expect(wet.wateringSteps(mushroom, after(0.5)), (
        done: 0,
        needed: 2,
        current: 0.5,
      ));
      expect(wet.wateringSteps(mushroom, after(1)), (
        done: 1,
        needed: 2,
        current: 0.0,
      ));
      final grown = const Plant('mushroom', plot: 'r3c2', stage: 3);
      expect(grown.wateringSteps(mushroom, after(0)), isNull);
    });

    test('it says how the soil is, after v1', () {
      final plant = const Plant('mushroom', plot: 'r3c2');
      expect(soilNote(mushroom, plant, after(0)), 'Needs water');
      final wet = plant.watered(mushroom, after(0));
      expect(soilNote(mushroom, wet, after(0.25)), 'Wet · Water again in 45m');
      expect(soilNote(mushroom, wet, after(2)), 'Needs water · Last one!');
      expect(
        soilNote(
          mushroom,
          const Plant('mushroom', plot: 'b', stage: 3),
          after(0),
        ),
        'Needs misting for nectar',
      );
    });

    test('each stage has a plain name', () {
      expect(
        [for (var i = 0; i < 4; i++) mushroom.stageLabel(i)],
        ['Nub', 'Button', 'Pin', 'Grown'],
      );
    });

    testWithGame<TerrariumGame>(
      'a tap on a plant finds it, and its plot names it',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(game.plantAt(sprite.foot.translate(0, -2)), sprite);
        expect(game.plantOnPlot(Garden.startingPlot), sprite);
        expect(game.plantOnPlot('nowhere'), isNull);
      },
    );
  });
}
