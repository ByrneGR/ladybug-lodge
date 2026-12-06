import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'clouds_test.dart' show pixelsOf;
import 'content_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  group('colors', () {
    test('the mushroom comes in a few colors, rose first as painted', () {
      expect(mushroom.colors.map((c) => c.name), [
        'Rose',
        'Red',
        'Amber',
        'Violet',
        'Cocoa',
      ]);
      expect(mushroom.colors.first.tones, isEmpty);
      final names = mushroom.colors.map((c) => c.name).toSet();
      expect(names, hasLength(mushroom.colors.length), reason: 'distinct');
    });

    test('a palette color is found by its name', () {
      expect(PlantColor.paletteColor('rose8'), Palette.rose8);
      expect(PlantColor.paletteColor('shell0'), Palette.shell0);
      expect(PlantColor.paletteColor('rose99'), isNull);
      expect(PlantColor.paletteColor('fern1'), isNull);
      expect(PlantColor.paletteColor('rose'), isNull);
    });

    test('a color whose tones are off the palette is refused', () {
      expect(
        () => PlantColor.fromJson({
          'name': 'Teal',
          'tones': {'rose8': 'teal3'},
        }),
        throwsFormatException,
      );
      expect(
        PlantColor.fromJson({
          'name': 'Red',
          'tones': {'rose8': 'shell4'},
        }).swaps,
        {0xF57B90: 0xFB6A3C},
      );
    });

    test('a kind with no colors listed comes only as painted', () {
      const type = PlantType(
        id: 'fern',
        size: ui.Size(4, 4),
        foot: ui.Offset(2, 4),
        stages: [PlantStage.named('fern')],
        shadow: FootShadow(halfWidth: 2),
        patch: SoilPatch(
          id: 'p',
          maps: PlantStage.named('p'),
          size: ui.Size(4, 2),
          foot: ui.Offset(2, 1),
        ),
      );
      expect(type.colors, hasLength(1));
      expect(type.colorIndex(3), 0);
      expect(type.cellOf(0, 3), 0);
    });

    test('each color swaps every one of the cap\'s colors, and only '
        'those, for a different one', () async {
      // The colors the stages are written in.
      final used = <int>{};
      for (final s in mushroom.stages) {
        final px = await pixelsOf(s.sprite);
        for (var i = 0; i < px.length; i += 4) {
          if (px[i + 3] == 0) continue;
          used.add((px[i] << 16) | (px[i + 1] << 8) | px[i + 2]);
        }
      }
      final cream = {for (final c in Palette.ramps['cream']!) c.toARGB32()};
      final cap = {
        for (final c in used)
          if (!cream.contains(0xFF000000 | c)) c,
      };
      for (final color in mushroom.colors.skip(1)) {
        final swaps = color.swaps;
        expect(swaps.keys.toSet(), cap, reason: color.name);
        expect(
          swaps.values.toSet(),
          hasLength(swaps.length),
          reason: '${color.name}: its shades stay apart',
        );
        expect(
          swaps.values.toSet().intersection(used),
          isEmpty,
          reason: '${color.name}: none of the painted colors',
        );
      }
    });

    test('recoloring swaps colors and leaves the rest', () {
      final rgba = Uint8List.fromList([
        0xF5, 0x7B, 0x90, 255, // rose8
        0xF5, 0x7B, 0x90, 0, // clear
        0xFC, 0xEB, 0xC8, 255, // cream3
      ]);
      expect(TerrariumGame.recolored(rgba, {0xF57B90: 0xFB6A3C}), [
        0xFB,
        0x6A,
        0x3C,
        255,
        0xF5,
        0x7B,
        0x90,
        0,
        0xFC,
        0xEB,
        0xC8,
        255,
      ]);
    });
  });

  group('saving', () {
    test('a plant\'s color is saved, and the first color is left out', () {
      const garden = Garden([
        Plant('mushroom', plot: 'bed1', stage: 3, color: 2),
        Plant('mushroom', plot: 'bed2', stage: 1),
      ]);
      final json = garden.toJson();
      final plants = json['plants']! as List;
      expect((plants[0] as Map)['color'], 2);
      expect((plants[1] as Map).containsKey('color'), isFalse);
      final back = Garden.fromJson(json)!.plants;
      expect(back.map((p) => p.color), [2, 0]);
    });

    test('a color that can\'t be read is the first, and the plant is kept', () {
      final back = Garden.fromJson({
        'plants': [
          {'kind': 'mushroom', 'plot': 'bed1', 'color': 'red'},
          {'kind': 'mushroom', 'plot': 'bed2', 'color': -1},
        ],
      })!.plants;
      expect(back.map((p) => p.color), [0, 0]);
    });

    test('settling turns a color the kind doesn\'t come in to its first', () {
      const garden = Garden([
        Plant('mushroom', plot: 'bed1', color: 99),
        Plant('mushroom', plot: 'bed2', color: 4),
      ]);
      final settled = garden.settled(
        TerrariumMap.sunsetJar.bed,
        (id) => id == 'mushroom' ? mushroom : null,
      );
      expect(settled.plants.map((p) => p.color), [0, 4]);
    });
  });

  group('painting', () {
    late List<Garden> saved;

    TerrariumGame jar({List<Plant> plants = grownMushroom}) {
      saved = [];
      return TerrariumGame(
        content: testContent,
        plants: plants,
        onGardenChanged: saved.add,
      );
    }

    ui.Offset onScreen(TerrariumGame game, ui.Offset art) =>
        game.fit!.artOrigin + art * game.fit!.zoom;

    testWithGame<TerrariumGame>(
      'a tap on a plant gives it its next color, saved at once',
      jar,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final plant = game.plantSprites.single;
        expect(plant.color, 0);
        expect(plant.colorName, 'Rose');
        final cells = mushroom.stages.length;
        expect(plant.slot.cell, 3);
        final batch = plant.slot.batch;
        expect(
          batch.sheet.size.height,
          mushroom.size.height * mushroom.colors.length,
          reason: 'a row of stages per color',
        );

        final cap = plant.foot - const ui.Offset(0, 20);
        final tapped = game.paintTap(onScreen(game, cap));
        expect(tapped, plant);
        expect(plant.color, 1);
        expect(plant.colorName, 'Red');
        expect(plant.slot.cell, cells + 3);
        expect(plant.popping, isTrue);
        expect(saved.last.plants.single.color, 1);

        // Round and round.
        for (var i = 0; i < mushroom.colors.length - 1; i++) {
          game.paintTap(onScreen(game, cap));
        }
        expect(plant.color, 0);
        expect(saved.last.plants.single.color, 0);
      },
    );

    testWithGame<TerrariumGame>(
      'a tap away from every plant paints nothing',
      jar,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final count = saved.length;
        expect(game.paintTap(onScreen(game, const ui.Offset(20, 40))), isNull);
        expect(game.plantSprites.single.color, 0);
        expect(saved, hasLength(count));
      },
    );

    testWithGame<TerrariumGame>(
      'a painted plant keeps its color as it grows, and loads in it',
      () => jar(
        plants: const [Plant('mushroom', plot: Garden.startingPlot, color: 3)],
      ),
      (game) async {
        await game.ready();
        final plant = game.plantSprites.single;
        final cells = mushroom.stages.length;
        expect(plant.colorName, 'Violet');
        expect(plant.slot.cell, 3 * cells);
        plant.growTo(2, animate: false);
        expect(plant.slot.cell, 3 * cells + 2);
        expect(plant.color, 3);
      },
    );

    testWithGame<TerrariumGame>(
      'a nub is easy to tap: at least a finger wide',
      () => jar(plants: const [Plant('mushroom', plot: Garden.startingPlot)]),
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final plant = game.plantSprites.single;
        final zoom = game.fit!.zoom;
        expect(game.plantAt(plant.foot), plant);
        final near =
            plant.foot + ui.Offset(PlantSprite.minTapSize / zoom / 2 - 1, 0);
        expect(game.plantAt(near), plant);
      },
    );

    testWithGame<TerrariumGame>(
      'a tap on a plant picks it, even where a neighbor in front reaches '
      'over it',
      () => jar(
        plants: const [
          Plant('mushroom', plot: 'bed1', stage: 3),
          Plant('mushroom', plot: 'bed4', stage: 3),
        ],
      ),
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final back = game.plantSprites.firstWhere(
          (p) => p.plant.plot == 'bed1',
        );
        final front = game.plantSprites.firstWhere(
          (p) => p.plant.plot == 'bed4',
        );
        expect(front.footY, greaterThan(back.footY));
        // The back one's cap, inside the front one's finger-sized box.
        final cap = back.foot - const ui.Offset(0, 22);
        expect(
          front.hitBox(ui.Offset.zero & mushroom.size).contains(cap),
          isTrue,
        );
        expect(game.plantAt(cap), back);
        expect(game.plantAt(front.foot - const ui.Offset(0, 10)), front);
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion a painted plant just changes',
      jar,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        game.reduceMotion = true;
        final plant = game.plantSprites.single;
        game.paintTap(onScreen(game, plant.foot - const ui.Offset(0, 20)));
        expect(plant.color, 1);
        expect(plant.popping, isFalse);
      },
    );
  });
}
