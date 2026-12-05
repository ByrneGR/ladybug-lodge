import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

final planted = DateTime.utc(2026, 12, 5, 9);
const bed = TerrariumMap.sunsetJar;

/// A clock tests can move on.
class FakeClock {
  FakeClock(this.time);
  DateTime time;
  DateTime call() => time;
  void wind(Duration by) => time = time.add(by);
}

PlantType? kindOf(String id) =>
    testContent.plants.where((p) => p.id == id).firstOrNull;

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
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  group('Garden', () {
    test('a first jar is one mushroom planted just now, at its start', () {
      final g = Garden.starting(planted);
      final p = g.plants.single;
      expect(p.type, 'mushroom');
      expect(p.cell, Garden.startingCell);
      expect(p.plantedAt, planted);
      expect(p.stage, 0);
    });

    test('reads back what it wrote', () {
      final g = Garden([
        Plant('mushroom', cell: Garden.startingCell, plantedAt: planted),
        const Plant(
          'mushroom',
          cell: (level: 'centerFront', column: 0),
          stage: 2,
        ),
      ]);
      final back = Garden.fromJson(g.toJson())!;
      expect(back.plants, hasLength(2));
      expect(back.plants[0].plantedAt, planted);
      expect(back.plants[0].cell, Garden.startingCell);
      expect(back.plants[1].plantedAt, isNull);
      expect(back.plants[1].stage, 2);
      expect(back.plants[1].cell, (level: 'centerFront', column: 0));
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
            {'kind': 'mushroom', 'level': 'centerBack'},
            {'kind': 4, 'level': 'centerBack', 'column': 1},
            {
              'kind': 'mushroom',
              'level': 'centerBack',
              'column': 1,
              'plantedAt': 'yesterday',
            },
            {
              'kind': 'mushroom',
              'level': 'centerBack',
              'column': 1,
              'stage': -1,
            },
            {
              'kind': 'mushroom',
              'level': 'centerBack',
              'column': '1',
              'plantedAt': 12,
            },
          ],
        },
      ]) {
        expect(Garden.fromJson(json), isNull, reason: '$json');
      }
    });

    test('keeps the plants it can read, and an empty garden is empty', () {
      final g = Garden.fromJson({
        'plants': [
          {'kind': 'mushroom', 'level': 'centerBack'},
          {
            'kind': 'mushroom',
            'level': 'centerBack',
            'column': 1,
            'plantedAt': planted.toIso8601String(),
          },
        ],
      })!;
      expect(g.plants.single.plantedAt, planted);
      expect(g.plants.single.stage, 0);
      expect(Garden.fromJson({'plants': []})!.plants, isEmpty);
    });

    test('is saved in its own section, beside the others', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SaveStore(await SharedPreferences.getInstance());
      await store.write('settings', {'showMap': true});
      await store.write(Garden.section, Garden.starting(planted).toJson());
      final back = Garden.fromJson(store.read(Garden.section))!;
      expect(back.plants.single.plantedAt, planted);
      expect(store.read('settings'), {'showMap': true});
    });

    test('settles plants onto the bed', () {
      final g = Garden([
        // Fine where it is.
        Plant('mushroom', cell: Garden.startingCell, plantedAt: planted),
        // A kind there's no manifest for.
        Plant('fern', cell: (level: 'centerFront', column: 0)),
        // Its square is taken: the nearest open one.
        Plant('mushroom', cell: Garden.startingCell),
        // A square past the level's end.
        Plant('mushroom', cell: (level: 'centerFront', column: 99)),
        // A level that's gone.
        Plant('mushroom', cell: (level: 'nowhere', column: 0)),
        // A stage past its last.
        Plant('mushroom', cell: (level: 'centerFront', column: 0), stage: 9),
      ]).settled(bed.bed, kindOf);
      final plants = g.plants;
      expect(plants, hasLength(5));
      expect(plants.map((p) => p.type).toSet(), {'mushroom'});
      expect(plants[0].cell, Garden.startingCell);
      expect(plants[0].plantedAt, planted);
      expect(plants[1].cell, isNot(Garden.startingCell));
      final first = bed.bed.footOf(mushroom, Garden.startingCell);
      final moved = bed.bed.footOf(mushroom, plants[1].cell);
      expect((moved - first).distance, lessThan(40), reason: 'nearby');
      final level = bed.bed.level(plants[2].cell.level);
      expect(
        plants[2].cell.column + mushroom.span,
        lessThanOrEqualTo(level.columns),
      );
      expect(plants[3].cell.level, isNot('nowhere'));
      expect(plants[4].stage, mushroom.stages.length - 1);
      // Nothing overlaps.
      final taken = <PlotCell>{};
      for (final p in plants) {
        expect(bed.bed.canPlace(mushroom, p.cell, taken), isTrue);
        taken.addAll([
          for (var i = 0; i < mushroom.span; i++)
            (level: p.cell.level, column: p.cell.column + i),
        ]);
      }
    });
  });

  group('Plant.stageAt', () {
    final plant = Plant(
      'mushroom',
      cell: Garden.startingCell,
      plantedAt: planted,
    );
    DateTime after(double hours) =>
        planted.add(Duration(minutes: (hours * 60).round()));

    test('grows through its stages over about a day', () {
      expect(plant.stageAt(mushroom, after(0)), 0);
      expect(plant.stageAt(mushroom, after(1.9)), 0);
      expect(plant.stageAt(mushroom, after(2)), 1);
      expect(plant.stageAt(mushroom, after(7.9)), 1);
      expect(plant.stageAt(mushroom, after(8)), 2);
      expect(plant.stageAt(mushroom, after(23.9)), 2);
      expect(plant.stageAt(mushroom, after(24)), 3);
      expect(plant.stageAt(mushroom, after(24 * 30)), 3);
    });

    test('never shrinks, even with the clock set backwards', () {
      expect(plant.stageAt(mushroom, after(-5)), 0);
      final grown = plant.copyWith(stage: 2);
      expect(grown.stageAt(mushroom, after(1)), 2);
      expect(grown.stageAt(mushroom, after(-48)), 2);
      expect(grown.stageAt(mushroom, after(30)), 3);
    });

    test('one with no planting time stays as it is', () {
      const p = Plant('mushroom', cell: Garden.startingCell, stage: 3);
      expect(p.stageAt(mushroom, after(1)), 3);
    });
  });

  test('the pop squashes and stretches about the foot, on whole pixels', () {
    const scale = 8;
    const foot = ui.Offset(100.25, 160);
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

  group('growing in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;

    TerrariumGame jar({List<Plant>? plants}) {
      clock = FakeClock(planted);
      saved = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: plants,
        now: clock.call,
        onGardenChanged: saved.add,
      );
    }

    testWithGame<TerrariumGame>(
      'a first jar plants a mushroom now and saves when it was planted',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 0);
        expect(sprite.slot.cell, 0);
        expect(game.soilPatches.single.slot.cell, 0);
        expect(saved.single.plants.single.plantedAt, planted);
        expect(saved.single.plants.single.cell, Garden.startingCell);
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
        clock.wind(const Duration(hours: 2));
        // Not every frame...
        game.update(1);
        expect(sprite.stage, 0);
        // ...but within a few seconds.
        for (var i = 0; i < 4; i++) {
          game.update(1);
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
          final shadow = mushroom.shadowAt(game.plantSprites.single.stage);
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
        for (final hours in [2, 6, 16]) {
          clock.wind(Duration(hours: hours));
          await game.grow();
          counts.add(await shaded());
        }
        expect(game.plantSprites.single.stage, 3);
        for (var i = 1; i < counts.length; i++) {
          expect(counts[i], greaterThan(counts[i - 1]));
        }
      },
    );

    testWithGame<TerrariumGame>('a clock set backwards never shrinks it', jar, (
      game,
    ) async {
      await game.ready();
      clock.wind(const Duration(hours: 9));
      await game.grow();
      final sprite = game.plantSprites.single;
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
        clock.wind(const Duration(hours: 2));
        await game.grow();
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
        await game.skipAhead(const Duration(hours: 1));
        expect(sprite.stage, 0);
        await game.skipAhead(const Duration(hours: 1));
        expect(sprite.stage, 1);
        expect(game.skipped, const Duration(hours: 2));
        expect(game.gardenTime, planted.add(const Duration(hours: 2)));
      },
    );

    testWithGame<TerrariumGame>(
      'a garden planted a day ago opens grown, with no pop',
      () => jar(
        plants: [
          Plant(
            'mushroom',
            cell: Garden.startingCell,
            plantedAt: planted.subtract(const Duration(hours: 25)),
          ),
        ],
      ),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 3);
        expect(sprite.slot.cell, 3);
        expect(sprite.popping, isFalse);
        expect(saved.single.plants.single.stage, 3);
      },
    );

    testWithGame<TerrariumGame>(
      'a garden none of whose plants fit starts over',
      () => jar(
        plants: const [Plant('fern', cell: (level: 'nowhere', column: 0))],
      ),
      (game) async {
        await game.ready();
        final p = game.plants.single;
        expect(p.type, 'mushroom');
        expect(p.cell, Garden.startingCell);
        expect(p.plantedAt, planted);
      },
    );

    testWithGame<TerrariumGame>('what it saves, the next visit loads', jar, (
      game,
    ) async {
      await game.ready();
      clock.wind(const Duration(hours: 3));
      await game.grow();
      SharedPreferences.setMockInitialValues({});
      final store = SaveStore(await SharedPreferences.getInstance());
      await store.write(Garden.section, saved.last.toJson());
      final back = Garden.fromJson(store.read(Garden.section))!;
      expect(back.plants.single.plantedAt, planted);
      expect(back.plants.single.stage, 1);
      expect(back.plants.single.cell, Garden.startingCell);
    });
  });
}
