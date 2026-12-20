import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/terrain_ground.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/terrain.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';

/// [path]'s raw RGBA bytes and width.
Future<(Uint8List, int)> _rgba(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final width = image.width;
  image.dispose();
  return (data!.buffer.asUint8List(), width);
}

Future<Uint8List> _bytesOf(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.planter;

  group('the terrains', () {
    test('go round moss, sand, pebbles, then moss again', () {
      final round = testContent.terrains;
      expect(round.map((t) => t.id), ['moss', 'sand', 'pebbles']);
      expect(round.map((t) => t.name), ['Moss', 'Sand', 'Pebbles']);
      expect(round.first.base, isTrue);
      expect(nextTerrain(round, 'moss').id, 'sand');
      expect(nextTerrain(round, 'sand').id, 'pebbles');
      expect(nextTerrain(round, 'pebbles').id, 'moss');
      expect(nextTerrain(round, 'lava').id, 'sand', reason: 'unknown is moss');
    });

    test('a jar saves its ground, and settling drops what it can\'t lay', () {
      const garden = Garden([], terrain: {'r5c1': 'sand', 'r6c2': 'pebbles'});
      final back = Garden.fromJson(garden.toJson())!;
      expect(back.terrain, {'r5c1': 'sand', 'r6c2': 'pebbles'});
      expect(Garden.fromJson(const Garden([]).toJson())!.terrain, isEmpty);
      expect(
        Garden.fromJson({
          'plants': [],
          'terrain': {'r5c1': 3, 'r6c2': 'sand'},
        })!.terrain,
        {'r6c2': 'sand'},
        reason: 'one it can\'t read is moss',
      );
      final settled = const Garden(
        [],
        terrain: {'r5c1': 'sand', 'gone': 'sand', 'r6c2': 'lava'},
      ).settled(map.bed, (_) => null, terrainOf: (id) => id == 'sand');
      expect(settled.terrain, {'r5c1': 'sand'});
    });
  });

  group('the patches', () {
    late TerrainPatches patches;
    late Uint8List art;
    late int width;
    setUpAll(() async {
      final (bytes, w) = await _rgba(
        'assets/images/${TerrainGround.patchFile}',
      );
      patches = TerrainPatches(bytes, w);
      (art, width) = await _rgba('assets/images/terrarium.png');
    });

    test('every moss pixel is in a patch, and nothing else is', () {
      final turf = {
        for (final c in Palette.all)
          if (Palette.ramps['turf']!.contains(c)) c.toARGB32() & 0xFFFFFF,
      };
      var moss = 0;
      for (var i = 0; i < art.length ~/ 4; i++) {
        final rgb = (art[i * 4] << 16) | (art[i * 4 + 1] << 8) | art[i * 4 + 2];
        final x = i % width, y = i ~/ width;
        final plot = patches.plotAt(x, y);
        if (turf.contains(rgb)) {
          moss++;
          expect(plot, isNotNull, reason: 'moss at ($x, $y)');
        } else {
          expect(plot, isNull, reason: 'no moss at ($x, $y)');
        }
      }
      expect(moss, greaterThan(100000));
    });

    test('each plot\'s patch is under its plant, on its own terrace', () {
      for (var p = 0; p < map.plots.length; p++) {
        final plot = map.plots[p];
        expect(
          patches.plotAt(plot.foot.dx.floor(), plot.foot.dy.floor() + 2),
          p,
          reason: '${plot.id}\'s foot',
        );
      }
      // Down any column, the terraces come front to back in order, never
      // back again: no patch reaches past a wall.
      for (var x = 0; x < patches.width; x += 3) {
        var last = 2;
        for (var y = 0; y < patches.height; y++) {
          final p = patches.plotAt(x, y);
          if (p == null) continue;
          final terrace = map.plots[p].terrace;
          expect(terrace, lessThanOrEqualTo(last), reason: 'at ($x, $y)');
          last = terrace;
        }
      }
    });
  });

  group('the tool', () {
    late List<Garden> saved;

    TerrariumGame jar({Map<String, String> terrain = const {}}) {
      saved = [];
      return TerrariumGame(
        content: testContent,
        plants: const [],
        terrain: terrain,
        onGardenChanged: saved.add,
      )..reduceMotion = true;
    }

    ui.Offset onScreen(TerrariumGame game, ui.Offset art) =>
        game.fit!.artOrigin + art * game.fit!.zoom;

    /// A pixel in the middle of [plot]'s patch, just in front of its foot.
    ui.Offset inPatch(String plot) =>
        map.plots.firstWhere((p) => p.id == plot).foot + const ui.Offset(0, 4);

    Future<int> indexAt(TerrariumGame game, ui.Offset at) async {
      final bytes = await _bytesOf(game.litArt.index);
      final w = game.litArt.index.width;
      return bytes[(at.dy.floor() * w + at.dx.floor()) * 4];
    }

    bool inFamily(int index, List<ui.Color> family) =>
        family.contains(Palette.all[index]);

    testWithGame<
      TerrariumGame
    >('a tap turns a patch to sand, pebbles, then moss, saved each time', jar, (
      game,
    ) async {
      game.onGameResize(Vector2(402, 874));
      await game.ready();
      expect(game.hasTerrain, isTrue);
      final at = inPatch('r6c2');
      expect(inFamily(await indexAt(game, at), Palette.ramps['turf']!), isTrue);

      Future<String?> tap() async {
        final t = game.terrainTap(onScreen(game, at));
        await game.groundLaid;
        await game.ready();
        return t?.kind?.name;
      }

      expect(await tap(), 'Sand');
      expect(game.terrainOn('r6c2').id, 'sand');
      expect(saved.last.terrain, {'r6c2': 'sand'});
      // The rake and a missed seek kick up sand there now.
      expect(game.specksAt(at), TerrariumGame.terrainSpecks['sand']);
      expect(inFamily(await indexAt(game, at), Palette.ramps['dirt']!), isTrue);
      // Its neighbor along the row is still moss.
      expect(
        inFamily(await indexAt(game, inPatch('r6c3')), Palette.ramps['turf']!),
        isTrue,
      );

      expect(await tap(), 'Pebbles');
      expect(saved.last.terrain, {'r6c2': 'pebbles'});
      expect(await tap(), 'Moss');
      expect(saved.last.terrain, isEmpty);
      expect(game.specksAt(at), isNull);
      expect(inFamily(await indexAt(game, at), Palette.ramps['turf']!), isTrue);
    });

    testWithGame<TerrariumGame>(
      'a jar opens with its ground as saved',
      () => jar(terrain: const {'r6c2': 'sand', 'gone': 'sand'}),
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        expect(game.terrainOn('r6c2').id, 'sand');
        expect(game.gardenNow.terrain, {'r6c2': 'sand'});
        expect(
          inFamily(
            await indexAt(game, inPatch('r6c2')),
            Palette.ramps['dirt']!,
          ),
          isTrue,
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a closed terrace says why, and off the moss nothing changes',
      () => jar()..openTerraces = 1,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final back = game.terrainTap(onScreen(game, inPatch('r3c1')));
        expect(back?.why, 'Opens at Caretaker level 3');
        expect(game.gardenNow.terrain, isEmpty);
        expect(
          game.terrainTap(onScreen(game, const ui.Offset(40, 60))),
          isNull,
        );
        expect(saved.where((g) => g.terrain.isNotEmpty), isEmpty);
      },
    );

    test('comes up once a plant\'s all grown', () {
      bool wanted({required bool grown}) => toolWanted(
        JarTool.terrain,
        reached: (_) => false,
        toWater: false,
        sprouted: 1,
        toRake: false,
        hatched: false,
        toMist: false,
        toTrim: false,
        grown: grown,
      );
      expect(wanted(grown: false), isFalse);
      expect(wanted(grown: true), isTrue);
      expect(
        toolWanted(
          JarTool.terrain,
          reached: (m) => m == Milestone.terrain,
          toWater: false,
          sprouted: 1,
          toRake: false,
          hatched: false,
          toMist: false,
          toTrim: false,
        ),
        isTrue,
        reason: 'and at its quest',
      );
    });

    test('its quest is done once a patch is laid', () {
      Set<Milestone> done({required bool terrained}) => Milestone.trueIn(
        content: testContent,
        plants: const [],
        nursery: null,
        built: false,
        terrained: terrained,
      );
      expect(done(terrained: true), contains(Milestone.terrain));
      expect(done(terrained: false), isNot(contains(Milestone.terrain)));
    });
  });
}
