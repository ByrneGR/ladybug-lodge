import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/garden_clock.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

final planted = DateTime.utc(2026, 12, 5, 9);
const bed = TerrariumMap.planter;

/// A clock tests can move on.
class FakeClock {
  FakeClock(this.time);
  DateTime time;
  DateTime call() => time;
  void wind(Duration by) => time = time.add(by);
}

PlantType? kindOf(String id) =>
    testContent.plants.where((p) => p.id == id).firstOrNull;

/// Waters every plant in [game] that wants it, then winds [clock] on until
/// they're all dry again and grows them: one watering's step each.
Future<void> soak(TerrariumGame game, FakeClock clock) async {
  var longest = Duration.zero;
  for (final s in game.plantSprites) {
    if (!s.plant.canWater(s.type, game.gardenTime)) continue;
    game.water(s);
    final wait = s.plant.dryIn(s.type, game.gardenTime)!;
    if (wait > longest) longest = wait;
  }
  clock.wind(longest);
  await game.grow();
  await settleGrowth(game);
}

/// How many pixels of the art's contact shadows are darker than painted.
Future<int> darkerThanPainted(TerrariumGame game) async {
  final file = await bytesOf(await decode(TerrariumArt.occlusionFile));
  final used = await bytesOf(game.litArt.occlusion);
  var n = 0;
  for (var i = 0; i < file.length; i += 4) {
    if (used[i] > file[i]) n++;
  }
  return n;
}

/// The plant's soil patch's contact shadows at its stage now.
Future<Uint8List> patchShade(TerrariumGame game) async {
  final patch = game.soilPatches.single;
  return (await patch.slot.batch.pixelsOf(patch.slot)).occlusion;
}

void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  group('Garden', () {
    test('keeps the litter and when the next drifts in', () {
      final next = DateTime.utc(2026, 12, 6, 5);
      final g = Garden(
        const [],
        litter: LitterState(
          pieces: const [
            (kind: 'leaf', at: ui.Offset(90, 400), look: 1, flip: true),
          ],
          next: next,
        ),
      );
      final back = Garden.fromJson(g.toJson())!;
      expect(back.litter.next, next);
      expect(back.litter.pieces.single.at, const ui.Offset(90, 400));
      expect(
        back.settled(TerrariumMap.planter.bed, kindOf).litter.pieces,
        hasLength(1),
      );
      // None is left out.
      expect(const Garden([]).toJson().containsKey('litter'), isFalse);
      // A save from before litter drifted in keeps what the plants shed.
      final old = Garden.fromJson({
        'plants': const [],
        'overgrowth': {
          'shed': {'r3c2': 1},
          'debris': [
            {'kind': 'twig', 'x': 120, 'y': 450, 'by': 'r3c2'},
          ],
        },
        'cleared': {'r4c2': '2026-12-06T05:00:00.000Z'},
      })!;
      expect(old.litter.pieces.single.kind, 'twig');
      expect(old.litter.next, isNull);
    });

    test('a first jar is bare: everything in it the player plants', () {
      expect(Garden.starting.plants, isEmpty);
      expect(Garden.starting.things, isEmpty);
    });

    test('reads back what it wrote', () {
      final g = Garden([
        Plant('mushroom', plot: Garden.startingPlot, plantedAt: planted),
        const Plant('mushroom', plot: 'r3c1', stage: 2),
      ]);
      final back = Garden.fromJson(g.toJson())!;
      expect(back.plants, hasLength(2));
      expect(back.plants[0].plantedAt, planted);
      expect(back.plants[0].plot, Garden.startingPlot);
      expect(back.plants[1].plantedAt, isNull);
      expect(back.plants[1].stage, 2);
      expect(back.plants[1].plot, 'r3c1');
    });

    test('a missing or broken garden reads as none, never throws', () {
      for (final json in <Map<String, Object?>>[
        {},
        {'plants': 3},
        {'plants': 'mushroom'},
        {
          'plants': [1, null, 'x'],
        },
        {
          'plants': [
            {'kind': 'mushroom', 'plot': 3},
            {'kind': 4, 'plot': 'r3c2'},
            {'kind': 'mushroom', 'plot': 'r3c2', 'plantedAt': 'yesterday'},
            {'kind': 'mushroom', 'plot': 'r3c2', 'stage': -1},
            {'kind': 'mushroom', 'plot': 'r3c2', 'plantedAt': 12},
          ],
        },
      ]) {
        expect(Garden.fromJson(json), isNull, reason: '$json');
      }
    });

    test('keeps the plants it can read, and an empty garden is empty', () {
      final g = Garden.fromJson({
        'plants': [
          {'kind': 'mushroom', 'plot': 7},
          {
            'kind': 'mushroom',
            'plot': 'r3c2',
            'plantedAt': planted.toIso8601String(),
          },
        ],
      })!;
      expect(g.plants.single.plantedAt, planted);
      expect(g.plants.single.stage, 0);
      expect(Garden.fromJson({'plants': []})!.plants, isEmpty);
    });

    test('a plant saved before plots keeps its growth and finds a plot', () {
      final g = Garden.fromJson({
        'plants': [
          {
            'kind': 'mushroom',
            'level': 'centerBack',
            'column': 1,
            'plantedAt': planted.toIso8601String(),
            'stage': 2,
          },
        ],
      })!;
      final p = g.settled(bed.bed, kindOf).plants.single;
      expect(p.stage, 2);
      expect(p.plantedAt, planted);
      expect(bed.bed.plotOrNull(p.plot), isNotNull);
    });

    test('is saved in its own section, beside the others', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SaveStore(await SharedPreferences.getInstance());
      await store.write('settings', {'showMap': true});
      await store.write(
        Garden.section,
        Garden([Plant('fern', plot: Garden.startingPlot, plantedAt: planted)])
            .toJson(),
      );
      final back = Garden.fromJson(store.read(Garden.section))!;
      expect(back.plants.single.plantedAt, planted);
      expect(store.read('settings'), {'showMap': true});
    });

    test('settles plants onto the bed', () {
      // The planter with its front plot taking only short plants.
      final bed = TerrariumMap(
        nodes: TerrariumMap.planter.nodes,
        edges: TerrariumMap.planter.edges,
        plots: [
          for (final p in TerrariumMap.planter.plots)
            p.id == 'r6c2' ? Plot(p.id, foot: p.foot, maxHeight: 24) : p,
        ],
        occluders: TerrariumMap.planter.occluders,
      );
      final g = Garden([
        // Fine where it is.
        Plant('mushroom', plot: Garden.startingPlot, plantedAt: planted),
        // A kind there's no manifest for.
        const Plant('bamboo', plot: 'r3c1'),
        // Its plot is taken: the nearest open one.
        Plant('mushroom', plot: Garden.startingPlot),
        // A plot too low for it.
        const Plant('mushroom', plot: 'r6c2'),
        // A plot that's gone.
        const Plant('mushroom', plot: 'nowhere'),
        // A stage past its last.
        const Plant('mushroom', plot: 'r3c1', stage: 9),
      ]).settled(bed.bed, kindOf);
      final plants = g.plants;
      expect(plants, hasLength(5));
      expect(plants.map((p) => p.type).toSet(), {'mushroom'});
      expect(plants[0].plot, Garden.startingPlot);
      expect(plants[0].plantedAt, planted);
      expect(plants[1].plot, isNot(Garden.startingPlot));
      final first = bed.bed.footOf(Garden.startingPlot);
      final moved = bed.bed.footOf(plants[1].plot);
      expect((moved - first).distance, lessThan(80), reason: 'nearby');
      expect(plants[2].plot, isNot('r6c2'));
      expect(plants[3].plot, isNot('nowhere'));
      expect(plants[4].stage, mushroom.stages.length - 1);
      // Each on a plot of its own that takes it.
      final taken = <String>{};
      for (final p in plants) {
        expect(bed.bed.canPlace(mushroom, p.plot, taken), isTrue);
        taken.add(p.plot);
      }
    });
  });

  group('watering', () {
    final plant = Plant(
      'mushroom',
      plot: Garden.startingPlot,
      plantedAt: planted,
    );
    DateTime after(double hours) =>
        planted.add(Duration(minutes: (hours * 60).round()));

    test('each stage takes a few waterings, about its wet time each', () {
      expect(mushroom.wetTime, const Duration(hours: 4));
      // The nub is a seedling (two at least), the button takes one long
      // drink, the pin four.
      expect(
        [for (var i = 0; i < 4; i++) mushroom.wateringsAt(i)],
        [2, 1, 4, 0],
      );
      expect(mushroom.stepEnd(Duration.zero), const Duration(hours: 1));
      expect(mushroom.stepEnd(const Duration(hours: 1)), mushroom.growthTo(1));
      expect(mushroom.stepEnd(const Duration(hours: 2)), mushroom.growthTo(2));
      expect(
        mushroom.stepEnd(const Duration(hours: 9)),
        const Duration(hours: 12),
      );
      expect(mushroom.stepEnd(mushroom.growTime), mushroom.growTime);
    });

    test('a plant never watered never grows', () {
      expect(plant.canWater(mushroom, after(0)), isTrue);
      expect(plant.stageAt(mushroom, after(24 * 30)), 0);
      expect(plant.growthAt(mushroom, after(24 * 30)), Duration.zero);
    });

    test('a watering grows it one step, then the soil is dry', () {
      final wet = plant.watered(mushroom, after(0));
      expect(wet.canWater(mushroom, after(0.5)), isFalse);
      expect(wet.dryIn(mushroom, after(0.5)), const Duration(minutes: 30));
      expect(wet.growthAt(mushroom, after(0.5)), const Duration(minutes: 30));
      expect(wet.dryIn(mushroom, after(1)), isNull);
      expect(wet.canWater(mushroom, after(1)), isTrue);
      // Dry soil pauses it; nothing is undone.
      expect(wet.growthAt(mushroom, after(50)), const Duration(hours: 1));
      expect(wet.stageAt(mushroom, after(50)), 0);
      expect(wet.wateringNumber(mushroom, after(50)), 2);
      // The second watering of the nub grows it into a button as it dries.
      final again = wet.watered(mushroom, after(50));
      expect(again.stageAt(mushroom, after(50.9)), 0);
      expect(again.stageAt(mushroom, after(51)), 1);
      expect(again.canWater(mushroom, after(51)), isTrue);
    });

    test('seven waterings and a day of wet soil grow it', () {
      var p = plant;
      var t = planted;
      var waterings = 0;
      var wet = Duration.zero;
      while (p.needsGrowing(mushroom, t)) {
        p = p.watered(mushroom, t);
        waterings++;
        final wait = p.dryIn(mushroom, t)!;
        wet += wait;
        t = t.add(wait).add(const Duration(hours: 3));
      }
      expect(waterings, 7);
      expect(wet, const Duration(hours: 24));
      expect(p.stageAt(mushroom, t), 3);
      expect(p.needsGrowing(mushroom, t), isFalse, reason: 'grown');
      expect(p.wantsNectar(mushroom, t), isFalse, reason: 'not misted');
      expect(p.wantsMisting(mushroom, t), isTrue);
      final misted = p.misted(mushroom, t);
      expect(misted.wantsNectar(mushroom, t), isTrue, reason: 'water it');
    });

    test('never shrinks, even with the clock set backwards', () {
      final wet = plant.watered(mushroom, after(0));
      expect(wet.growthAt(mushroom, after(-5)), Duration.zero);
      expect(wet.dryIn(mushroom, after(-5)), const Duration(hours: 1));
      final grown = plant.copyWith(stage: 2);
      expect(grown.stageAt(mushroom, after(-48)), 2);
    });

    test('one saved before watering keeps what it grew, from there', () {
      final g = Garden([plant.copyWith(stage: 2)]).settled(bed.bed, kindOf);
      final p = g.plants.single;
      expect(p.growth, mushroom.growthTo(2));
      expect(p.stageAt(mushroom, after(0)), 2);
      expect(p.wateringNumber(mushroom, after(0)), 1);
    });

    test('its watering is saved and read back', () {
      final wet = plant.watered(mushroom, after(0)).watered(mushroom, after(2));
      final back = Garden.fromJson(Garden([wet]).toJson())!.plants.single;
      expect(back.growth, const Duration(hours: 1));
      expect(back.wateredAt, after(2));
      expect(back.dryIn(mushroom, after(2.5)), const Duration(minutes: 30));
      final bad = {
        'plants': [
          {'kind': 'mushroom', 'plot': 'r3c2', 'wateredAt': 'soon'},
          {'kind': 'mushroom', 'plot': 'r2c1', 'growth': -1},
          {'kind': 'mushroom', 'plot': 'r2c3'},
        ],
      };
      final read = Garden.fromJson(bad)!.plants;
      expect(read.single.plot, 'r2c3', reason: 'bad ones skipped');
      expect(read.single.growth, Duration.zero);
      expect(read.single.wateredAt, isNull);
    });
  });

  test('the pop squashes and stretches about the foot, on whole pixels', () {
    const scale = 8;
    const foot = ui.Offset(200.5, 320);
    for (final k in PlantSprite.pop) {
      final r = PlantSprite.popRect(
        size: mushroom.size,
        footOnCanvas: mushroom.foot,
        foot: foot,
        k: k,
        scale: scale,
      );
      for (final edge in [r.left, r.top, r.right, r.bottom]) {
        expect(edge * scale, closeTo((edge * scale).roundToDouble(), 1e-9));
      }
      expect(r.bottom, foot.dy, reason: 'its foot stays on the ground');
      expect(r.width / mushroom.size.width, closeTo(k.$1, 0.05));
      expect(r.height / mushroom.size.height, closeTo(k.$2, 0.05));
    }
    expect(PlantSprite.pop.last.$1, closeTo(1, 0.05), reason: 'settles');
  });

  group('play speed', () {
    late FakeClock clock;
    late List<Duration> aheads;

    TerrariumGame jar({double rate = 4, Duration ahead = Duration.zero}) {
      clock = FakeClock(planted);
      aheads = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [Plant('fern', plot: Garden.startingPlot, plantedAt: planted)],
        now: clock.call,
        ahead: ahead,
        playRate: rate,
        onClockChanged: aheads.add,
      );
    }

    testWithGame<TerrariumGame>(
      'the garden runs fast while open, the calendar doesn\'t, and it saves',
      jar,
      (game) async {
        await game.ready();
        for (var i = 0; i < 20; i++) {
          game.update(0.25);
          clock.wind(const Duration(milliseconds: 250));
        }
        // 5 seconds of play at 4x: 15 seconds ahead of the calendar.
        expect(game.ahead.inMilliseconds, closeTo(15000, 1));
        expect(game.calendarTime, planted.add(const Duration(seconds: 5)));
        expect(game.gardenTime, planted.add(const Duration(seconds: 20)));
        expect(game.litter.now(), game.calendarTime, reason: 'days are real');
        expect(aheads.last, game.ahead, reason: 'saved at the grow check');
        // A long stall counts as one short frame.
        final before = game.ahead;
        game.update(60);
        expect(
          (game.ahead - before).inMilliseconds,
          closeTo(TerrariumGame.clockFrameMost * 3000, 1),
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a watering grows the same step, only sooner',
      () => jar(rate: 10),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        game.water(sprite);
        final wet = sprite.plant.dryIn(sprite.type, game.gardenTime)!;
        final step = sprite.plant.wateredPosition(sprite.type);
        // Played through at 10x: a tenth of the time.
        var played = 0.0;
        while (game.plants.single.dryIn(sprite.type, game.gardenTime) != null) {
          game.update(0.25);
          clock.wind(const Duration(milliseconds: 250));
          played += 0.25;
        }
        expect(played, closeTo(wet.inSeconds / 10, 1));
        expect(
          sprite.plant.positionAt(sprite.type, game.gardenTime),
          closeTo(step, 1e-5),
          reason: 'it grew just the one step',
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a saved lead is kept, so the garden never runs back',
      () => jar(rate: 1, ahead: const Duration(hours: 3)),
      (game) async {
        await game.ready();
        expect(game.gardenTime, planted.add(const Duration(hours: 3)));
        game.update(TerrariumGame.growCheckEvery);
        expect(game.ahead, const Duration(hours: 3), reason: 'at 1x');
        expect(aheads, isEmpty, reason: 'nothing new to save');
      },
    );

    test('a lead it can\'t read is none', () {
      expect(GardenClock.read({}), Duration.zero);
      expect(GardenClock.read({'ahead': 'x'}), Duration.zero);
      expect(GardenClock.read({'ahead': -5}), Duration.zero);
      final ahead = const Duration(minutes: 90, milliseconds: 250);
      expect(GardenClock.read(GardenClock.toJson(ahead)), ahead);
    });

    test('when the jar was last open is kept beside the lead', () {
      final at = DateTime.utc(2026, 12, 19, 9);
      final json = GardenClock.withOpenAt(
        GardenClock.toJson(const Duration(minutes: 5)),
        at,
      );
      expect(GardenClock.lastOpen(json), at);
      expect(GardenClock.read(json), const Duration(minutes: 5));
      final later = GardenClock.withAhead(json, const Duration(minutes: 9));
      expect(GardenClock.lastOpen(later), at, reason: 'kept');
      expect(GardenClock.lastOpen({}), isNull);
      expect(GardenClock.lastOpen({'openAt': 'soon'}), isNull);
    });
  });

  group('growing in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;

    TerrariumGame jar({List<Plant>? plants}) {
      clock = FakeClock(planted);
      saved = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        // A fern just planted, as a first jar's used to be.
        plants:
            plants ??
            [Plant('fern', plot: Garden.startingPlot, plantedAt: planted)],
        now: clock.call,
        onGardenChanged: saved.add,
      );
    }

    testWithGame<TerrariumGame>(
      'a fern just planted shows at its start and is saved as planted',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 0);
        expect(sprite.slot.cell, 0);
        expect(game.soilPatches.single.slot.cell, 0);
        expect(saved.single.plants.single.plantedAt, planted);
        expect(saved.single.plants.single.plot, Garden.startingPlot);
      },
    );

    testWithGame<TerrariumGame>(
      'it grows while the jar is open, checked every few seconds',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        final patch = game.soilPatches.single;
        final groundBefore = await darkerThanPainted(game);
        final patchBefore = await patchShade(game);
        game.water(sprite);
        clock.wind(const Duration(hours: 1));
        // Not every frame...
        game.update(0.05);
        expect(sprite.stage, 0);
        // ...but within a few seconds (a check, then drawn growing through
        // the whole stage's frames and reaching it).
        for (var t = 0.0; t < 8 && sprite.stage == 0; t += 0.05) {
          game.update(0.05);
        }
        expect(sprite.stage, 1);
        expect(sprite.slot.cell, 1, reason: 'shows the button');
        expect(patch.slot.cell, 1, reason: 'its soil shows its shadow');
        expect(sprite.popping, isTrue);
        // It draws through the pop.
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder));
        recorder.endRecording().dispose();
        expect(saved.last.plants.single.stage, 1);
        // Its shadow on the ground and its soil grew with it.
        await game.growing;
        expect(await darkerThanPainted(game), greaterThan(groundBefore));
        final patchAfter = await patchShade(game);
        var darker = 0;
        for (var i = 0; i < patchAfter.length; i += 4) {
          expect(patchAfter[i], greaterThanOrEqualTo(patchBefore[i]));
          if (patchAfter[i] > patchBefore[i]) darker++;
        }
        expect(darker, greaterThan(4));
        // The pop settles after a few frames.
        for (var i = 0; i < PlantSprite.pop.length + 1; i++) {
          game.update(PlantSprite.popFrame);
        }
        expect(sprite.popping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'its shadow on the ground matches its stage',
      jar,
      (game) async {
        await game.ready();
        Future<int> shaded() async {
          final used = await bytesOf(game.litArt.occlusion);
          final file = await bytesOf(await decode(TerrariumArt.occlusionFile));
          final w = game.litArt.occlusion.width;
          final foot = game.plantFeet.single;
          final shadow = testContent
              .plant('fern')
              .shadowAt(game.plantSprites.single.stage);
          var n = 0;
          for (var i = 0; i < file.length; i += 4) {
            final x = (i ~/ 4) % w + 0.5, y = (i ~/ 4) ~/ w + 0.5;
            final inside = shadow.stepsAt(foot, ui.Offset(x, y)) > 0;
            if (used[i] > file[i]) {
              expect(inside, isTrue, reason: 'only under its shadow');
              n++;
            }
          }
          return n;
        }

        final counts = [await shaded()];
        for (var stage = 1; stage <= 3; stage++) {
          while (game.plantSprites.single.stage < stage) {
            await soak(game, clock);
          }
          counts.add(await shaded());
        }
        expect(game.plantSprites.single.stage, 3);
        for (var i = 1; i < counts.length; i++) {
          expect(counts[i], greaterThan(counts[i - 1]), reason: '$counts');
        }
      },
    );

    testWithGame<TerrariumGame>('a clock set backwards never shrinks it', jar, (
      game,
    ) async {
      await game.ready();
      final sprite = game.plantSprites.single;
      for (var i = 0; i < 2; i++) {
        await soak(game, clock);
      }
      expect(sprite.stage, 2);
      clock.wind(const Duration(days: -3));
      await game.grow();
      game.update(TerrariumGame.growCheckEvery);
      expect(sprite.stage, 2);
      expect(sprite.slot.cell, 2);
      expect(saved.last.plants.single.stage, 2);
    });

    testWithGame<TerrariumGame>(
      'with Reduce Motion it just changes, with no pop',
      jar,
      (game) async {
        game.reduceMotion = true;
        await game.ready();
        await soak(game, clock);
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 1);
        expect(sprite.slot.cell, 1);
        expect(sprite.popping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'the debug clock moves it on an hour a tap',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        game.water(sprite);
        await game.skipAhead(const Duration(hours: 1));
        await settleGrowth(game);
        expect(sprite.stage, 1);
        game.water(sprite);
        await game.skipAhead(const Duration(hours: 1));
        await settleGrowth(game);
        expect(sprite.stage, 2);
        expect(game.skipped, const Duration(hours: 2));
        expect(game.gardenTime, planted.add(const Duration(hours: 2)));
      },
    );

    testWithGame<TerrariumGame>(
      'a garden watered last visit opens as it was left, then grows',
      () => jar(
        plants: [
          Plant(
            'mushroom',
            plot: Garden.startingPlot,
            plantedAt: planted.subtract(const Duration(days: 3)),
            stage: 2,
            growth: const Duration(hours: 20),
            wateredAt: planted.subtract(const Duration(hours: 5)),
          ),
        ],
      ),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 2, reason: 'as the player last saw it');
        expect(sprite.slot.cell, 2);
        expect(saved.single.plants.single.stage, 2);
        await settleGrowth(game);
        expect(sprite.stage, 3);
        expect(sprite.slot.cell, 3);
        expect(saved.last.plants.single.stage, 3);
      },
    );

    testWithGame<TerrariumGame>(
      'a garden none of whose plants fit starts over, bare',
      () => jar(plants: const [Plant('bamboo', plot: 'nowhere')]),
      (game) async {
        await game.ready();
        expect(game.plants, isEmpty);
      },
    );

    testWithGame<TerrariumGame>('what it saves, the next visit loads', jar, (
      game,
    ) async {
      await game.ready();
      await soak(game, clock);
      game.water(game.plantSprites.single);
      SharedPreferences.setMockInitialValues({});
      final store = SaveStore(await SharedPreferences.getInstance());
      await store.write(Garden.section, saved.last.toJson());
      final back = Garden.fromJson(store.read(Garden.section))!;
      expect(back.plants.single.plantedAt, planted);
      expect(back.plants.single.stage, 1);
      expect(back.plants.single.plot, Garden.startingPlot);
      expect(back.plants.single.growth, kindOf('fern')!.growthTo(1));
      expect(back.plants.single.wateredAt, clock.time);
    });
  });
}
