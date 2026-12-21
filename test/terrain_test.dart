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
import 'package:little_critters/world/plants.dart';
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
    test('are picked from moss, sand, then pebbles', () {
      final round = testContent.terrains;
      expect(round.map((t) => t.id), ['moss', 'sand', 'pebbles']);
      expect(round.map((t) => t.name), ['Moss', 'Sand', 'Pebbles']);
      expect(round.first.base, isTrue);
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

    TerrariumGame jar({
      Map<String, String> terrain = const {},
      List<Plant> plants = const [],
    }) {
      saved = [];
      return TerrariumGame(
        content: testContent,
        plants: plants,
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
      'a tap lays the picked terrain, sand to begin, saved each time',
      jar,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        expect(game.hasTerrain, isTrue);
        expect(game.terrainPick.id, 'sand');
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
        // Again on sand, nothing changes, so a quick tapper can't undo it.
        final count = saved.length;
        expect(await tap(), isNull);
        expect(saved, hasLength(count));

        game.terrainPick = testContent.terrains[2];
        expect(await tap(), 'Pebbles');
        expect(saved.last.terrain, {'t0r3c5': 'pebbles'});
        game.terrainPick = testContent.terrains.first;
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
      'a swipe lays the picked terrain on every tile it crosses, saved once',
      jar,
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        saved.clear();
        final from = inPatch('t0r3c3'), to = inPatch('t0r3c7');
        expect(game.terrainStart(onScreen(game, from))?.kind?.name, 'Sand');
        // A quick swipe: one move all the way.
        game.terrainMove(onScreen(game, to));
        expect(saved, isEmpty, reason: 'saved as it lifts');
        game.terrainEnd();
        await game.groundLaid;
        for (var c = 3; c <= 7; c++) {
          expect(game.terrainOn('t0r3c$c').id, 'sand', reason: 'column $c');
        }
        expect(saved, hasLength(1));
        expect(saved.last.terrain, hasLength(5));

        // Pebbles picked, a swipe from sand lays pebbles over sand and moss.
        game.terrainPick = testContent.terrains[2];
        game.terrainStart(onScreen(game, from));
        game.terrainMove(onScreen(game, inPatch('t0r3c2')));
        game.terrainEnd();
        expect(game.terrainOn('t0r3c3').id, 'pebbles');
        expect(game.terrainOn('t0r3c2').id, 'pebbles');
        expect(game.terrainOn('t0r3c5').id, 'sand');
        expect(saved, hasLength(2));

        // A swipe over ground that's all the pick already saves nothing.
        game.terrainStart(onScreen(game, from));
        game.terrainMove(onScreen(game, inPatch('t0r3c2')));
        game.terrainEnd();
        expect(saved, hasLength(2));
      },
    );

    testWithGame<TerrariumGame>(
      'a tap on a plant\'s leaves lays the ground behind them',
      () => jar(plants: const [Plant('fern', plot: 'r7c2', stage: 4)]),
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final fern = game.plantSprites.single;
        final footTile = game.terrainTileAt(fern.foot)!;
        // A point on the fern, over a tile of moss that isn't its foot's.
        ui.Offset? over;
        TerrainTile? behind;
        for (var dy = 8; dy < 60 && over == null; dy += 2) {
          final p = fern.foot.translate(0, -dy.toDouble());
          final t = game.terrainTileAt(p);
          if (identical(game.plantAt(p), fern) &&
              t != null &&
              t.id != footTile.id) {
            over = p;
            behind = t;
          }
        }
        expect(over, isNotNull);
        final tap = game.terrainTap(onScreen(game, over!));
        expect(tap?.tile, behind!.id);
        expect(game.terrainOn(footTile.id).id, 'moss');
      },
    );

    testWithGame<TerrariumGame>(
      'the rake combs grooves into sand',
      () => jar(terrain: const {'t0r3c5': 'sand'}),
      (game) async {
        game.onGameResize(Vector2(402, 874));
        await game.ready();
        final at = inPatch('t0r3c5');
        expect(game.terrainKindAt(at)?.id, 'sand');
        expect(game.terrainKindAt(inPatch('t0r3c7')), isNull);
        expect(game.rake.sandAt(at), isTrue);
        expect(game.rake.sandAt(inPatch('t0r3c7')), isFalse);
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
