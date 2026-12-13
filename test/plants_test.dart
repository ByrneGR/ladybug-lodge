import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/foot_shadows.dart';
import 'package:little_critters/scene/layers/light_beams.dart';
import 'package:little_critters/scene/light_pass.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/sprite_batch.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';

import 'flutter_test_config.dart';

Future<Uint8List> bytesOf(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

Future<ui.Image> decode(String asset) async {
  final bytes = File('assets/images/$asset').readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

/// Checks every pixel of a sprite's lit slot ([SpriteBatch.pixelsOf]), set
/// at [topLeft] in the jar with [hazeDepth] its full haze, against the rig
/// ([SceneLight.forSprites] by day): a palette color from its own sprite
/// ramp, tinted by the light. Returns how many pixels it checked, stepped,
/// sat in contact shadow and took less than the full haze.
Future<({int checked, int stepped, int shaded, int lessHaze})> checkLit(
  TerrariumGame game,
  SlotPixels px,
  ui.Offset topLeft,
  double hazeDepth,
) async {
  const steps = SceneLight.rampSteps;
  final day = SceneLight.day.forSprites;
  final w = px.width;
  final art = px.colors;
  final normal = px.normal;
  final ramps = px.ramps;
  final occlusion = px.occlusion;
  final depth = px.depth;
  expect(px.lit, isNotNull, reason: 'lit');
  final out = px.lit!;
  final palette = {
    for (var c = 0; c < Palette.all.length; c++)
      Palette.all[c].toARGB32() & 0xFFFFFF: c,
  };
  List<int> rampColor(int col, int shift) {
    final i = ((steps + shift) * Palette.all.length + col) * 4;
    return ramps.sublist(i, i + 3);
  }

  var shaded = 0, lessHaze = 0;
  var checked = 0, stepped = 0;
  for (var y = 0; y < px.height; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      if (art[i + 3] == 0) {
        expect(out[i + 3], 0, reason: 'clear stays clear');
        continue;
      }
      final col = palette[(art[i] << 16) | (art[i + 1] << 8) | art[i + 2]]!;
      final response = normal[i + 2] / 255;
      final nx = normal[i] / 255 * 2 - 1, ny = normal[i + 1] / 255 * 2 - 1;
      final n = (nx, ny, math.sqrt(math.max(0, 1 - nx * nx - ny * ny)));
      final p = ui.Offset(topLeft.dx + x + 0.5, topLeft.dy + y + 0.5);
      // Upright, it takes the window's light where its feet are.
      final beam = game.beams.intensityAt(
        LightBeams.lightPointFor(p, topLeft.dy, px.footRow),
        shadedAt: p,
      );
      final shade = occlusion[i] / 255;
      final far = depth[i] / 255;
      if (shade > 0) shaded++;
      if (far < hazeDepth - 0.05) lessHaze++;
      final painted =
          (0.2126 * art[i] + 0.7152 * art[i + 1] + 0.0722 * art[i + 2]) / 255;
      final shift = day.rampShiftAt(
        p,
        n,
        response: response,
        beam: beam,
        shade: shade,
        depth: far,
        painted: painted,
      );
      final t = day.tintAt(p, n, response: response, beam: beam, depth: far);
      final tint = [t.$1, t.$2, t.$3];
      // A palette color from its own ramp, tinted by the light: the
      // same as the jar's art.
      bool matches(int s) {
        final want = rampColor(col, s.clamp(-steps, steps));
        for (var c = 0; c < 3; c++) {
          if ((out[i + c] - (want[c] * tint[c]).clamp(0, 255)).abs() > 3) {
            return false;
          }
        }
        return true;
      }

      expect(
        matches(shift) || matches(shift - 1) || matches(shift + 1),
        isTrue,
        reason: '($x, $y) shift $shift: ${out.sublist(i, i + 3)}',
      );
      if (shift != 0) stepped++;
      checked++;
    }
  }
  return (
    checked: checked,
    stepped: stepped,
    shaded: shaded,
    lessHaze: lessHaze,
  );
}

void main() {
  lightEveryFrame();
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.planter;
  const steps = SceneLight.rampSteps;

  test('every stage of a plant shares one canvas and one foot', () async {
    for (final type in testContent.plants) {
      expect(type.stages, isNotEmpty, reason: type.id);
      expect(type.foot.dx, inInclusiveRange(0, type.size.width));
      // The foot is on the canvas; leaves may hang a little way below it
      // (the fern's front fronds lie forward onto the moss).
      expect(
        type.foot.dy,
        inInclusiveRange(type.size.height - 12, type.size.height),
        reason: '${type.id}: foot on the canvas, near its bottom',
      );
      for (final stage in type.stages) {
        final sprite = await decode(stage.sprite);
        final maps = [
          await decode(stage.normal),
          await decode(stage.occlusion),
          await decode(stage.haze),
        ];
        for (final image in [sprite, ...maps]) {
          expect(image.width, type.size.width, reason: stage.sprite);
          expect(image.height, type.size.height, reason: stage.sprite);
        }
        // Something stands on the foot: the row above it is opaque there.
        final px = await bytesOf(sprite);
        final x = type.foot.dx.floor().clamp(0, sprite.width - 1);
        final bottom = (type.foot.dy.ceil() - 1) * sprite.width;
        final near = [
          for (var dx = -3; dx <= 3; dx++)
            if (x + dx >= 0 && x + dx < sprite.width)
              px[(bottom + x + dx) * 4 + 3],
        ];
        expect(near.any((a) => a == 255), isTrue, reason: stage.sprite);
      }
    }
  });

  test(
    'plant sprites are on the palette; their normal maps fit them',
    () async {
      final palette = {for (final c in Palette.all) c.toARGB32() & 0xFFFFFF};
      for (final type in testContent.plants) {
        for (final stage in type.stages) {
          final px = await bytesOf(await decode(stage.sprite));
          final map = await bytesOf(await decode(stage.normal));
          for (var i = 0; i < px.length; i += 4) {
            expect(map[i + 3], 255, reason: 'normal maps are opaque');
            if (px[i + 3] == 0) {
              expect(map[i + 2], 0, reason: 'clear pixels take no light');
              continue;
            }
            expect(px[i + 3], 255, reason: 'no half-clear pixels');
            final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
            expect(
              palette,
              contains(rgb),
              reason: '${stage.sprite} @ ${i ~/ 4}',
            );
            expect(map[i + 2], greaterThan(0), reason: 'opaque pixels are lit');
          }
        }
      }
    },
  );

  group('the mushroom grows', () {
    final mushroom = testContent.plant('mushroom');

    test('from a nub to grown, in four stages on one canvas', () async {
      expect(mushroom.stages.length, 4);
      for (final s in mushroom.stages) {
        final image = await decode(s.sprite);
        expect(image.width, mushroom.size.width, reason: s.sprite);
        expect(image.height, mushroom.size.height, reason: s.sprite);
      }
      // Each stage stands taller than the one before.
      Future<int> top(PlantStage s) async {
        final px = await bytesOf(await decode(s.sprite));
        final w = mushroom.size.width.toInt();
        for (var i = 3; i < px.length; i += 4) {
          if (px[i] > 0) return (i ~/ 4) ~/ w;
        }
        return mushroom.size.height.toInt();
      }

      final tops = [for (final s in mushroom.stages) await top(s)];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], lessThan(tops[i - 1]), reason: 'stage $i');
      }
      // Grown, it's about as tall as the ladybug.
      expect(mushroom.size.height - tops.last, inInclusiveRange(56, 64));
    });

    test('over about a day, never shrinking', () {
      expect(mushroom.stageAt(Duration.zero), 0);
      expect(mushroom.stageAt(const Duration(hours: 1)), 0);
      expect(mushroom.stageAt(const Duration(hours: 2)), 1);
      expect(mushroom.stageAt(const Duration(hours: 8)), 2);
      expect(mushroom.stageAt(const Duration(hours: 24)), 3);
      expect(mushroom.stageAt(const Duration(days: 300)), 3);
      expect(mushroom.growTime, const Duration(hours: 24));
      var last = 0;
      for (var m = 0; m < 30 * 60; m += 7) {
        final s = mushroom.stageAt(Duration(minutes: m));
        expect(s, greaterThanOrEqualTo(last));
        last = s;
      }
      expect(mushroom.stages.last.growTime, isNull);
    });

    test('casting a shadow that grows with it', () {
      final widths = [
        for (var i = 0; i < mushroom.stages.length; i++)
          mushroom.shadowAt(i).halfWidth,
      ];
      for (var i = 1; i < widths.length; i++) {
        expect(widths[i], greaterThan(widths[i - 1]));
      }
      expect(mushroom.shadowAt(3), same(mushroom.shadow));
    });
  });

  test(
    'the fern grows in its own greens, taller and wider each stage',
    () async {
      final fern = testContent.plant('fern');
      expect(fern.stages, hasLength(5));
      expect(fern.height, lessThanOrEqualTo(80), reason: 'fits every plot');
      final greens = {
        for (final c in Palette.ramps['fern']!) c.toARGB32() & 0xFFFFFF,
      };
      var last = ui.Rect.zero;
      for (final stage in fern.stages) {
        final px = await bytesOf(await decode(stage.sprite));
        final w = fern.size.width.toInt();
        ui.Rect? box;
        for (var i = 0; i < px.length; i += 4) {
          if (px[i + 3] == 0) continue;
          final rgb = px[i] << 16 | px[i + 1] << 8 | px[i + 2];
          expect(greens, contains(rgb), reason: '${stage.sprite} at ${i ~/ 4}');
          final p = ui.Rect.fromLTWH(
            (i ~/ 4 % w).toDouble(),
            (i ~/ 4 ~/ w).toDouble(),
            1,
            1,
          );
          box = box == null ? p : box.expandToInclude(p);
        }
        expect(box!.width, greaterThan(last.width), reason: stage.sprite);
        if (last != ui.Rect.zero) {
          expect(box.top, lessThan(last.top), reason: stage.sprite);
        }
        last = box;
      }
    },
  );

  test('the mushroom\'s normal map follows its shapes', () async {
    const stage = 'plants/mushroom_grown_normal.png';
    final n = await bytesOf(await decode(stage));
    final mushroom = testContent.plant('mushroom');
    final w = mushroom.size.width.toInt();
    // At pixel (x, y).
    (double, double) at(int x, int y) {
      final i = (y * w + x) * 4;
      return (n[i] / 255 * 2 - 1, n[i + 1] / 255 * 2 - 1);
    }

    // The cap: its top faces up, its sides face out.
    expect(at(26, 6).$2, lessThan(-0.3), reason: 'cap top faces up');
    expect(at(2, 20).$1, lessThan(-0.3), reason: 'left of the cap faces left');
    expect(at(48, 20).$1, greaterThan(0.3), reason: 'and right, right');
    // Its gills face down; its stem is a cylinder, flat at the middle.
    expect(at(26, 30).$2, greaterThan(0.5), reason: 'gills face down');
    expect(at(20, 52).$1, lessThan(at(30, 52).$1), reason: 'stem is round');
    expect(at(24, 52).$2.abs(), lessThan(0.05), reason: 'stems stand upright');
  });

  test('a point on a wall stands on that wall', () {
    final wall = map.occluder('upperWall');
    final top = wall.bounds.center; // on the wall's stones
    expect(map.standingOn(top)?.id, 'upperWall');
    expect(map.groundRowAt(top), wall.baseY);
    // On the open floor, a point stands on its own row.
    final floor = map.node('middle').at;
    expect(map.standingOn(floor), isNull);
    expect(map.groundRowAt(floor), floor.dy);
  });

  test('the haze depth and sprite tint match the pipeline', () {
    final src = File('art/pipeline/lighting.py').readAsStringSync();
    final m = RegExp(
      r'DEPTH_FRONT, DEPTH_BACK, DEPTH_EASE = (-?[\d.]+), (-?[\d.]+), ([\d.]+)',
    ).firstMatch(src)!;
    expect(double.parse(m[1]!), SceneLight.depthFront);
    expect(double.parse(m[2]!), SceneLight.depthBack);
    expect(double.parse(m[3]!), SceneLight.depthEase);
    expect(SceneLight.depthOfRow(SceneLight.depthFront), 0);
    expect(SceneLight.depthOfRow(SceneLight.depthBack), 1);
    expect(SceneLight.depthOfRow(800), 0);
    final model = File('art/pipeline/light_model.py').readAsStringSync();
    final tint = RegExp(r'SPRITE_HAZE_TINT = ([\d.]+)').firstMatch(model)!;
    expect(double.parse(tint[1]!), SceneLight.spriteHazeTint);
  });

  testWithGame<TerrariumGame>(
    'the mushroom stands on its squares, sorted with the walls',
    () => TerrariumGame(content: testContent, plants: youngMushroom),
    (game) async {
      await game.ready();
      final plant = game.plantSprites.single;
      final mushroom = testContent.plant('mushroom');
      final foot = map.bed.footOf(Garden.startingPlot);
      // On its own, nothing nestles it: its foot is on its squares.
      expect(game.plantFeet.single, foot);
      expect(plant.foot, foot);
      expect(plant.position.x + mushroom.foot.dx, foot.dx);
      expect(plant.position.y + mushroom.foot.dy, foot.dy);
      // Sorted by its own foot.
      expect(plant.priority, Depth.of(plant.footY));

      int prop(String id) =>
          game.occluderSprites.firstWhere((o) => o.occluder.id == id).priority;
      // On the middle terrace: in front of the wall behind it, behind the
      // one in front.
      expect(plant.priority, greaterThan(prop('upperWall')));
      expect(plant.priority, lessThan(prop('lowerWall')));
      // It hazes like the ground under it.
      expect(plant.hazeDepth, SceneLight.depthOfRow(foot.dy));
    },
  );

  testWithGame<TerrariumGame>(
    'the lit mushroom steps along its light ramps, as the rig works it out',
    () => TerrariumGame(content: testContent, plants: grownMushroom),
    (game) async {
      game.reduceMotion = true;
      await game.ready();
      final plant = game.plantSprites.single;
      final batch = plant.slot.batch;
      expect(batch.hasShader, isTrue);
      game.update(0.1);
      final relights = batch.relights;
      game.update(0.1);
      expect(batch.relights, relights, reason: 'still light: no relight');
      expect(plant.slot.offset, ui.Offset(plant.x, plant.y));
      expect(plant.slot.depth, plant.hazeDepth);
      final lit = await checkLit(
        game,
        await batch.pixelsOf(plant.slot),
        ui.Offset(plant.x, plant.y),
        plant.hazeDepth,
      );
      expect(lit.checked, greaterThan(250));
      expect(lit.stepped, greaterThan(lit.checked ~/ 4), reason: 'lit');
      expect(lit.shaded, greaterThan(8), reason: 'stems in contact shadow');
      expect(lit.lessHaze, greaterThan(40), reason: 'the outline hazes less');
    },
  );

  testWithGame<TerrariumGame>(
    'the mushroom stands in a lit soil patch, its shadow falling on it',
    () => TerrariumGame(content: testContent, plants: youngMushroom),
    (game) async {
      game.reduceMotion = true;
      await game.ready();
      final plant = game.plantSprites.single;
      final patch = game.soilPatches.single;
      final soil = testContent.plant('mushroom').patch;
      // The plant's foot lands on the patch's foot.
      expect(patch.position.x + soil.foot.dx, plant.foot.dx);
      expect(patch.position.y + soil.foot.dy, plant.foot.dy);
      expect(patch.size.x, soil.size.width);
      // Wider than the plant, and mostly in front of its foot.
      expect(patch.x, lessThanOrEqualTo(plant.x));
      expect(
        patch.x + patch.width,
        greaterThanOrEqualTo(plant.x + plant.width),
      );
      expect(soil.size.height - soil.foot.dy, greaterThan(soil.foot.dy));

      // Just behind the plant, in front of the props further back.
      int prop(String id) =>
          game.occluderSprites.firstWhere((o) => o.occluder.id == id).priority;
      expect(patch.priority, lessThan(plant.priority));
      expect(patch.priority, greaterThan(prop('upperWall')));

      // The plant's shadow falls on it, most under the foot.
      game.update(0.1);
      final px = await patch.slot.batch.pixelsOf(patch.slot);
      final shade = px.occlusion;
      final w = px.width;
      int at(int x, int y) => shade[(y * w + x) * 4];
      final fx = soil.foot.dx.floor(), fy = soil.foot.dy.floor();
      expect(at(fx + 2, fy), greaterThan(at(2, fy)));
      expect(at(fx + 2, fy), greaterThan(100));

      final lit = await checkLit(
        game,
        px,
        ui.Offset(patch.x, patch.y),
        plant.hazeDepth,
      );
      expect(lit.checked, greaterThan(120));
      expect(lit.stepped, greaterThan(lit.checked ~/ 4), reason: 'lit');
      expect(lit.shaded, greaterThan(20), reason: 'in the plant\'s shadow');
      expect(lit.lessHaze, 0, reason: 'one haze for the whole patch');
    },
  );

  test('the mushroom\'s cap is toned a step darker than painted', () async {
    final asset = await bytesOf(await decode('plants/mushroom_grown.png'));
    final codec = await ui.instantiateImageCodec(
      File('art/source/mushroom_grown.png').readAsBytesSync(),
    );
    final source = await bytesOf((await codec.getNextFrame()).image);
    expect(asset.length, source.length);
    int hex(ui.Color c) => c.toARGB32() & 0xFFFFFF;
    // TONES in build_plants.py.
    final tone = {
      hex(Palette.rose9): hex(Palette.rose8),
      hex(Palette.rose8): hex(Palette.coral1),
      hex(Palette.rose7): hex(Palette.coral0),
    };
    double lum(Uint8List px, int i) =>
        0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
    var before = 0.0, after = 0.0, toned = 0;
    for (var i = 0; i < asset.length; i += 4) {
      expect(asset[i + 3], source[i + 3], reason: 'the same shape');
      if (source[i + 3] == 0) continue;
      final was = (source[i] << 16) | (source[i + 1] << 8) | source[i + 2];
      final now = (asset[i] << 16) | (asset[i + 1] << 8) | asset[i + 2];
      expect(now, tone[was] ?? was, reason: 'pixel ${i ~/ 4}');
      if (tone.containsKey(was)) {
        toned++;
        before += lum(source, i);
        after += lum(asset, i);
      }
    }
    expect(toned, greaterThan(100));
    expect(after / toned, lessThan(before / toned - 10), reason: 'darker');
    // Still pink: the coral keeps red well above blue.
    for (final c in Palette.ramps['coral']!) {
      expect(c.r - c.b, greaterThan(0.1));
    }
  });

  test('the soil patch is fresh turned earth in the jar\'s browns', () async {
    final soil = testContent.patch('soil_patch');
    final sprite = await decode(soil.maps.sprite);
    expect(sprite.width, soil.size.width);
    expect(sprite.height, soil.size.height);
    for (final file in [
      soil.maps.normal,
      soil.maps.occlusion,
      soil.maps.haze,
    ]) {
      final image = await decode(file);
      expect([image.width, image.height], [sprite.width, sprite.height]);
    }
    final px = await bytesOf(sprite);
    final wood = {
      for (final c in Palette.ramps['wood']!) c.toARGB32() & 0xFFFFFF,
    };
    final used = <int>{};
    var opaque = 0;
    for (var i = 0; i < px.length; i += 4) {
      if (px[i + 3] == 0) continue;
      expect(px[i + 3], 255);
      final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
      expect(wood, contains(rgb));
      used.add(rgb);
      opaque++;
    }
    expect(used.length, greaterThanOrEqualTo(4), reason: 'crumbs and clods');
    expect(opaque, greaterThan(sprite.width * sprite.height * 0.6));
    // Fresh earth, not a hole: on average no darker than the middle of the
    // wood ramp, and lit on its back (top) half more than down its front.
    double lum(int i) =>
        0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
    final ramp = Palette.ramps['wood']!;
    final mid = ramp[ramp.length ~/ 3];
    final midLum = 255 * (0.2126 * mid.r + 0.7152 * mid.g + 0.0722 * mid.b);
    var sum = 0.0, back = 0.0, front = 0.0;
    var backN = 0, frontN = 0;
    for (var i = 0; i < px.length; i += 4) {
      if (px[i + 3] == 0) continue;
      sum += lum(i);
      final y = i ~/ 4 ~/ sprite.width;
      if (y < sprite.height ~/ 2) {
        back += lum(i);
        backN++;
      } else {
        front += lum(i);
        frontN++;
      }
    }
    expect(sum / opaque, greaterThanOrEqualTo(midLum), reason: 'not a hole');
    expect(back / backN, greaterThan(front / frontN), reason: 'lit on top');
    // An oval: its corners are clear.
    expect(px[3], 0);
    expect(px[(sprite.width - 1) * 4 + 3], 0);
  });

  test(
    'sprite ramps step up within a color\'s family or its highlights',
    () async {
      final sprite = await decode(LightPass.spriteRampsFile);
      final art = await decode(TerrariumArt.rampsFile);
      expect(sprite.width, art.width);
      expect(sprite.height, art.height);
      final s = await bytesOf(sprite), a = await bytesOf(art);
      // Each family's own ramp and the ramps it steps up into (HIGHLIGHTS
      // in build_plants.py).
      const highlights = {
        'rose': ['rose', 'blush'],
        'coral': ['coral', 'rose', 'blush'],
      };
      final family = <int, String>{
        for (final e in Palette.ramps.entries)
          for (final c in e.value) c.toARGB32() & 0xFFFFFF: e.key,
      };
      int rgb(Uint8List px, int col, int row) {
        final i = (row * sprite.width + col) * 4;
        return (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
      }

      var held = 0;
      for (var c = 0; c < sprite.width; c++) {
        final own = family[Palette.all[c].toARGB32() & 0xFFFFFF];
        for (var r = 0; r <= steps; r++) {
          expect(rgb(s, c, r), rgb(a, c, r), reason: 'steps down are the same');
        }
        for (var r = steps + 1; r <= 2 * steps; r++) {
          expect(
            family[rgb(s, c, r)],
            isIn(highlights[own] ?? [own]),
            reason: 'column $c, row $r',
          );
          if (rgb(s, c, r) != rgb(a, c, r)) held++;
        }
      }
      expect(held, greaterThan(0), reason: 'some colors hold instead');
      // The palest roses hold for a step, then go pale pink, never orange.
      final rose8 = Palette.all.indexOf(Palette.rose8);
      int hex(ui.Color c) => c.toARGB32() & 0xFFFFFF;
      expect(rgb(a, rose8, steps + 1), isNot(hex(Palette.rose8)));
      expect(family[rgb(a, rose8, steps + 1)], 'glow');
      expect(rgb(s, rose8, steps + 1), hex(Palette.rose8));
      expect(rgb(s, rose8, steps + 2), hex(Palette.blush0));
      // The cap's deep coral holds a step too, then goes back up into rose.
      final coral1 = Palette.all.indexOf(Palette.coral1);
      expect(rgb(s, coral1, steps + 1), hex(Palette.coral1));
      expect(family[rgb(s, coral1, steps + 2)], 'rose');
      // The rest of the palette has no highlights: no color steps into blush.
      // (Coral steps up into rose, and rose into blush.)
      for (var c = 0; c < sprite.width; c++) {
        final own = family[hex(Palette.all[c])];
        if (highlights.containsKey(own) || own == 'blush') continue;
        for (var r = 0; r < sprite.height; r++) {
          expect(family[rgb(s, c, r)], isNot('blush'), reason: 'column $c');
        }
      }
    },
  );

  test(
    'the mushroom\'s stems are shaded under their caps and at their feet',
    () async {
      const name = 'plants/mushroom_grown';
      final shade = await bytesOf(await decode('${name}_occlusion.png'));
      final haze = await bytesOf(await decode('${name}_haze.png'));
      final art = await bytesOf(await decode('$name.png'));
      final mushroom = testContent.plant('mushroom');
      final w = mushroom.size.width.toInt();
      // At pixel (x, y).
      int at(Uint8List px, int x, int y) => px[(y * w + x) * 4];
      // The stem: under its gills, then lighter, then none mid-stem.
      expect(at(shade, 24, 32), greaterThan(at(shade, 24, 34)));
      expect(at(shade, 24, 34), greaterThan(0));
      expect(at(shade, 24, 52), 0);
      // Its foot, on the bottom row.
      expect(at(shade, 24, 62), greaterThan(at(shade, 24, 60)));
      // Gently: about a step at the seam, never more than two.
      for (var i = 0; i < shade.length; i += 4) {
        expect(shade[i] / 255 * SceneLight.day.shadeSteps, lessThan(2));
      }
      // The outline takes no contact shadow and less haze.
      final outline = Palette.rose2.toARGB32() & 0xFFFFFF;
      for (var i = 0; i < art.length; i += 4) {
        if (art[i + 3] == 0) continue;
        final rgb = (art[i] << 16) | (art[i + 1] << 8) | art[i + 2];
        if (rgb == outline) {
          expect(shade[i], 0);
          expect(haze[i], lessThan(255));
        } else {
          expect(haze[i], 255);
        }
      }
    },
  );

  test('a foot shadow darkens the ground most in its middle', () {
    const shadow = FootShadow(halfWidth: 20);
    const foot = ui.Offset(200, 332);
    final middle = foot + shadow.offset;
    expect(shadow.stepsAt(foot, middle), shadow.steps);
    expect(shadow.stepsAt(foot, middle + const ui.Offset(10, 0)), lessThan(2));
    expect(shadow.stepsAt(foot, middle + const ui.Offset(20, 0)), 0);
    expect(shadow.stepsAt(foot, middle + const ui.Offset(0, 6)), 0);

    const w = 400, h = 400;
    final px = Uint8List(w * h * 4);
    // A pixel already in deeper contact shadow keeps it.
    final deep = ((foot.dy.floor() - 1) * w + foot.dx.floor() + 8) * 4;
    px[deep] = 250;
    addFootShadows(px, w, [(shadow, foot)]);
    int at(double x, double y) => px[(y.floor() * w + x.floor()) * 4];
    expect(at(middle.dx, middle.dy), closeTo(shadow.steps / 3 * 255, 3));
    expect(px[deep], 250);
    expect(at(foot.dx + 60, foot.dy), 0, reason: 'untouched outside');
  });

  testWithGame<TerrariumGame>(
    'the mushroom\'s shadow is drawn into the art\'s contact shadows',
    () => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: grownMushroom,
    ),
    (game) async {
      await game.ready();
      final file = await bytesOf(await decode(TerrariumArt.occlusionFile));
      final used = await bytesOf(game.litArt.occlusion);
      final w = game.litArt.occlusion.width;
      final spot = game.plantFeet.single;
      final shadow = testContent.plant('mushroom').shadow;
      var darker = 0;
      for (var i = 0; i < file.length; i += 4) {
        expect(used[i], greaterThanOrEqualTo(file[i]));
        if (used[i] > file[i]) {
          darker++;
          final x = (i ~/ 4) % w + 0.5, y = (i ~/ 4) ~/ w + 0.5;
          expect(shadow.stepsAt(spot, ui.Offset(x, y)), greaterThan(0));
        }
      }
      expect(darker, greaterThan(30));
    },
  );

  test('sprites take less of the haze\'s cool tint and the pools\' steps', () {
    const light = SceneLight.day;
    final sprite = light.forSprites;
    expect(sprite.hazeTint, light.hazeTint * SceneLight.spriteHazeTint);
    expect(sprite.poolSteps, light.poolSteps * SceneLight.spritePoolShare);
    expect(
      sprite.poolRimSteps,
      light.poolRimSteps * SceneLight.spritePoolShare,
    );
    expect(sprite.hazeLift, light.hazeLift);
    expect(sprite.hazeStrength, light.hazeStrength);
    expect(sprite.sunPos, light.sunPos);
    const p = ui.Offset(200, 304), n = (0.0, -0.3, 0.95);
    final d = SceneLight.depthOfRow(358);
    // The same steps along the ramps...
    expect(
      sprite.rampShiftAt(p, n, depth: d, painted: 0.6),
      light.rampShiftAt(p, n, depth: d, painted: 0.6),
    );
    // ...but a warmer tint far off: less blue, more red than the ground's.
    final (r, _, b) = sprite.tintAt(p, n, depth: d);
    final (gr, _, gb) = light.tintAt(p, n, depth: d);
    expect(b, lessThan(gb));
    expect(r, greaterThan(gr));
    expect(b - r, lessThan(0.06), reason: 'hardly cooler than its own light');
  });

  testWithGame<TerrariumGame>(
    'the mushroom\'s canvas, top and tap bounds are its own pixels',
    () => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: const [Plant('mushroom', plot: Garden.startingPlot, stage: 3)],
    ),
    (game) async {
      await game.ready();
      final mushroom = testContent.plant('mushroom');
      final plant = game.plantSprites.single;
      expect(plant.size.x, mushroom.size.width);
      expect(plant.slot.batch.sheet.cell, mushroom.size);
      // Grown, its cap's top is about the ladybug's height over its foot.
      final top = game.topOf(plant);
      expect(plant.foot.dy - top.dy, inInclusiveRange(56, 64));
      // A tap on its cap finds it.
      expect(game.plantAt(plant.foot - const ui.Offset(0, 40)), plant);
    },
  );
}
