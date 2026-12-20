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
      const garden = Garden(
        [],
        terrain: {'t0r2c4': 'sand', 't0r3c5': 'pebbles'},
      );
      final back = Garden.fromJson(garden.toJson())!;
      expect(back.terrain, {'t0r2c4': 'sand', 't0r3c5': 'pebbles'});
      expect(Garden.fromJson(const Garden([]).toJson())!.terrain, isEmpty);
      expect(
        Garden.fromJson({
          'plants': [],
          'terrain': {'t0r2c4': 3, 't0r3c5': 'sand'},
        })!.terrain,
        {'t0r3c5': 'sand'},
        reason: 'one it can\'t read is moss',
      );
      final settled = const Garden(
        [],
        terrain: {'t0r2c4': 'sand', 'gone': 'sand', 't0r3c5': 'lava'},
      ).settled(map.bed, (_) => null, terrainOf: (id) => id == 'sand');
      expect(settled.terrain, {'t0r2c4': 'sand'});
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

    test('every moss pixel is in a tile, and nothing else is', () {
      final turf = {
        for (final c in Palette.all)
          if (Palette.ramps['turf']!.contains(c)) c.toARGB32() & 0xFFFFFF,
      };
      var moss = 0;
      for (var i = 0; i < art.length ~/ 4; i++) {
        final rgb = (art[i * 4] << 16) | (art[i * 4 + 1] << 8) | art[i * 4 + 2];
        final x = i % width, y = i ~/ width;
        final plot = patches.tileAt(x, y);
        if (turf.contains(rgb)) {
          moss++;
          expect(plot, isNotNull, reason: 'moss at ($x, $y)');
        } else {
          expect(plot, isNull, reason: 'no moss at ($x, $y)');
        }
      }
      expect(moss, greaterThan(100000));
    });

    test('the tiles are the list\'s, and each plot stands in the middle of '
        'one on its own terrace', () {
      final ids = {for (final t in terrainTiles) t.id};
      expect(ids, hasLength(terrainTiles.length), reason: 'ids are unique');
      final used = <int>{};
      for (var i = 0; i < patches.width * patches.height; i++) {
        if (patches.tileAt(i % patches.width, i ~/ patches.width)
            case final t?) {
          used.add(t);
        }
      }
      expect(used, {for (var i = 0; i < terrainTiles.length; i++) i});
      for (final plot in map.plots) {
        final i = patches.tileAt(plot.foot.dx.floor(), plot.foot.dy.floor());
        expect(i, isNotNull, reason: '${plot.id}\'s foot');
        final tile = terrainTiles[i!];
        expect(tile.terrace, plot.terrace, reason: plot.id);
        expect(
          (tile.middle.dx - plot.foot.dx).abs(),
          lessThan(3),
          reason: '${plot.id} is in the middle of ${tile.id}',
        );
      }
      // Down any column, the terraces come front to back in order, never
      // back again: no patch reaches past a wall.
      for (var x = 0; x < patches.width; x += 3) {
        var last = 2;
        for (var y = 0; y < patches.height; y++) {
          final p = patches.tileAt(x, y);
          if (p == null) continue;
          final terrace = terrainTiles[p].terrace;
          expect(terrace, lessThanOrEqualTo(last), reason: 'at ($x, $y)');
          last = terrace;
        }
      }
    });

    test('are rectangles on one grid, so a path can be laid straight', () {
      // Where a tile meets another (not the moss's edge), its side is at
      // one column all the way down and its top and bottom at one row all
      // the way across; and the columns are one grid: a tile's sides are
      // where every other tile's in its column on its terrace are, so a
      // path runs straight down a terrace.
      final w = patches.width, h = patches.height;
      final sides = <(int, String), Set<int>>{};
      void meet(int p, String side, int at) =>
          (sides[(p, side)] ??= {}).add(at);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x + 1 < w; x++) {
          final a = patches.tileAt(x, y), b = patches.tileAt(x + 1, y);
          if (a == null || b == null || a == b) continue;
          meet(a, 'right', x);
          meet(b, 'left', x + 1);
        }
      }
      for (var x = 0; x < w; x++) {
        for (var y = 0; y + 1 < h; y++) {
          final a = patches.tileAt(x, y), b = patches.tileAt(x, y + 1);
          if (a == null || b == null || a == b) continue;
          meet(a, 'bottom', y);
          meet(b, 'top', y + 1);
        }
      }
      expect(sides, isNotEmpty);
      for (final MapEntry(:key, :value) in sides.entries) {
        expect(
          value,
          hasLength(1),
          reason: '${terrainTiles[key.$1].id}\'s ${key.$2}: $value',
        );
      }
      final columns = <(int, String, String), Set<int>>{};
      for (final MapEntry(:key, :value) in sides.entries) {
        if (key.$2 != 'left' && key.$2 != 'right') continue;
        final tile = terrainTiles[key.$1];
        final column = tile.id.substring(tile.id.indexOf('c'));
        (columns[(tile.terrace, column, key.$2)] ??= {}).addAll(value);
      }
      for (final MapEntry(:key, :value) in columns.entries) {
        expect(value, hasLength(1), reason: '$key: $value');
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

    /// A pixel in the middle of [tile].
    ui.Offset inPatch(String tile) =>
        terrainTiles.firstWhere((t) => t.id == tile).middle;

    Future<int> indexAt(TerrariumGame game, ui.Offset at) async {
      final bytes = await _bytesOf(game.litArt.index);
      final w = game.litArt.index.width;
      return bytes[(at.dy.floor() * w + at.dx.floor()) * 4];
    }

    bool inFamily(int index, List<ui.Color> family) =>
        family.contains(Palette.all[index]);

    testWithGame<TerrariumGame>(
      'a tap turns a tile to sand, pebbles, then moss, saved each time',
      jar,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        expect(game.hasTerrain, isTrue);
        final at = inPatch('t0r3c5');
        expect(
          inFamily(await indexAt(game, at), Palette.ramps['turf']!),
          isTrue,
        );

        Future<String?> tap() async {
          final t = game.terrainTap(onScreen(game, at));
          await game.groundLaid;
          await game.ready();
          return t?.kind?.name;
        }

        expect(await tap(), 'Sand');
        expect(game.terrainOn('t0r3c5').id, 'sand');
        expect(saved.last.terrain, {'t0r3c5': 'sand'});
        // The rake and a missed seek kick up sand there now.
        expect(game.specksAt(at), TerrariumGame.terrainSpecks['sand']);
        expect(
          inFamily(await indexAt(game, at), Palette.ramps['dirt']!),
          isTrue,
        );
        // The tile beyond its neighbor along the row is still moss.
        expect(
          inFamily(
            await indexAt(game, inPatch('t0r3c7')),
            Palette.ramps['turf']!,
          ),
          isTrue,
        );

        expect(await tap(), 'Pebbles');
        expect(saved.last.terrain, {'t0r3c5': 'pebbles'});
        expect(await tap(), 'Moss');
        expect(saved.last.terrain, isEmpty);
        expect(game.specksAt(at), isNull);
        expect(
          inFamily(await indexAt(game, at), Palette.ramps['turf']!),
          isTrue,
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a jar opens with its ground as saved',
      () => jar(terrain: const {'t0r3c5': 'sand', 'gone': 'sand'}),
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        expect(game.terrainOn('t0r3c5').id, 'sand');
        expect(game.gardenNow.terrain, {'t0r3c5': 'sand'});
        expect(
          inFamily(
            await indexAt(game, inPatch('t0r3c5')),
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
        final back = game.terrainTap(onScreen(game, inPatch('t1r2c3')));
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

    test('its quest is done once a tile is laid', () {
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
