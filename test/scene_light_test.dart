import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/layers/light_beams.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/terrarium_game.dart';

import 'flutter_test_config.dart';

double lum((double, double, double) c) =>
    0.2126 * c.$1 + 0.7152 * c.$2 + 0.0722 * c.$3;

(double, double, double) unit(double x, double y, double z) {
  final l = math.sqrt(x * x + y * y + z * z);
  return (x / l, y / l, z / l);
}

Future<Uint8List> bytesOf(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

void main() {
  lightEveryFrame();
  TestWidgetsFlutterBinding.ensureInitialized();
  const day = SceneLight.day;
  const steps = SceneLight.rampSteps;

  test('the light shader fits in Metal\'s 31 uniform slots', () {
    // Impeller on Metal gives each uniform declaration (samplers aside) its
    // own buffer slot, 0 to 30; past that the shader fails to build on iOS
    // and the art isn't drawn. Tests run on Skia, which has no such limit.
    final source = File('shaders/light.frag').readAsLinesSync();
    final uniforms = source
        .map((l) => l.trim())
        .where((l) => l.startsWith('uniform ') && !l.contains('sampler2D'));
    expect(uniforms.length, lessThanOrEqualTo(31));
  });

  test('a batch finds its slot and its cell\'s row half a step in', () {
    // A GPU's quick division can make 66 / 66 0.9999999: floored, the
    // first cell of a sheet's second row (a critter resting facing left)
    // read off the end of the first, and it vanished, shadow and all
    // left behind. Tests run on Skia, which divides exactly.
    final source = File('shaders/light.frag').readAsStringSync();
    expect(source, contains('floor((pixel.x + 0.5) / uBatch.x)'));
    expect(source, contains('floor((s.x + 0.5) / uBatch.w)'));
    expect(
      RegExp(r'floor\([\w.]+ / u\w+\.\w\)').hasMatch(source),
      isFalse,
      reason: 'a whole number floored over a uniform, with nothing to spare',
    );
  });

  test('a flat surface in the middle keeps its painted colors', () {
    const p = SceneLight.neutralAt;
    expect(lum(day.relativeAt(p, (0, 0, 1))), closeTo(1, 0.07));
    expect(day.rampShiftAt(p, (0, 0, 1)), 0);
  });

  test('surfaces turned toward the sun step up, away step down', () {
    const p = ui.Offset(176, 340);
    expect(day.rampShiftAt(p, unit(-0.6, -0.2, 0.75)), greaterThan(0));
    expect(day.rampShiftAt(p, unit(0.6, 0.4, 0.7)), lessThan(0));
    // Less response, smaller steps.
    expect(day.rampShiftAt(p, unit(-0.6, -0.2, 0.75), response: 0), 0);
  });

  test('edges turned up toward the window catch a warm rim', () {
    const p = ui.Offset(240, 320);
    final up = unit(0, -0.9, 0.4), down = unit(0, 0.9, 0.4);
    expect(day.rampShiftAt(p, up), greaterThan(day.rampShiftAt(p, down)));
    final (r, _, b) = day.at(p, up);
    expect(r, greaterThan(b), reason: 'warm: more red than blue');
  });

  test('the occlusion map steps a color darker, on its ramp', () {
    const p = SceneLight.neutralAt, n = (0.0, 0.0, 1.0);
    expect(day.rampShiftAt(p, n), 0);
    expect(day.rampShiftAt(p, n, shade: 1 / 3), -1);
    expect(day.rampShiftAt(p, n, shade: 2 / 3), -2);
    expect(day.rampShiftAt(p, n, shade: 1), -day.shadeSteps.round());
    // Shade doesn't care how much the light changes a surface: the soil and
    // the wall (low response) sit in contact shadow too.
    expect(day.rampShiftAt(p, n, response: 0.45, shade: 1 / 3), -1);
    // It still can't step off the ramps.
    final dark = day.rampShiftAt(p, unit(1, 1, 0.2), shade: 1);
    expect(dark, greaterThanOrEqualTo(-steps));
  });

  test('ramp steps stay within the ramps', () {
    for (final n in [unit(0, 0, 1), unit(-1, -1, 0.2), unit(1, 1, 0.1)]) {
      for (final p in const [ui.Offset(0, 240), ui.Offset(340, 500)]) {
        expect(day.rampShiftAt(p, n), inInclusiveRange(-steps, steps));
      }
    }
  });

  testWithGame<TerrariumGame>(
    'the light ramps step each palette color lighter and darker',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final ramps = game.litArt.ramps;
      expect(ramps.width, Palette.all.length);
      expect(ramps.height, 2 * steps + 1);
      final px = await bytesOf(ramps);
      double l(int col, int row) {
        final i = (row * ramps.width + col) * 4;
        return 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
      }

      for (var c = 0; c < ramps.width; c++) {
        final i = (steps * ramps.width + c) * 4;
        expect(
          (px[i] << 16) | (px[i + 1] << 8) | px[i + 2],
          Palette.all[c].toARGB32() & 0xFFFFFF,
          reason: 'the middle row is the palette',
        );
        for (var r = 1; r < ramps.height; r++) {
          expect(l(c, r), greaterThanOrEqualTo(l(c, r - 1)), reason: '$c');
        }
      }
    },
  );

  testWithGame<TerrariumGame>(
    'the background colors never light into the sprite-only cream ramp',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final ramps = game.litArt.ramps;
      final px = await bytesOf(ramps);
      final cream = {
        for (final c in Palette.ramps['cream']!) c.toARGB32() & 0xFFFFFF,
      };
      expect(cream, hasLength(4));
      // The other sprite-only ramps may light into cream (the ants' pale
      // sage suits and the Roly Poly's slate and skin, too).
      final spriteOnly = {
        ...cream,
        for (final f in [
          'blush',
          'coral',
          'shell',
          'chitin',
          'sage',
          'slate',
          'iris',
          'peach',
        ])
          for (final c in Palette.ramps[f]!) c.toARGB32() & 0xFFFFFF,
      };
      for (var c = 0; c < ramps.width; c++) {
        final own = Palette.all[c].toARGB32() & 0xFFFFFF;
        for (var r = 0; r < ramps.height; r++) {
          final i = (r * ramps.width + c) * 4;
          final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
          if (!spriteOnly.contains(own)) {
            expect(cream, isNot(contains(rgb)), reason: 'column $c, row $r');
          }
        }
      }
      // Cream lights up to its palest and shades down into the browns.
      final palest = Palette.ramps['cream']!.last.toARGB32() & 0xFFFFFF;
      final first = Palette.all.indexOf(Palette.ramps['cream']!.first);
      final top = ((ramps.height - 1) * ramps.width + first) * 4;
      expect((px[top] << 16) | (px[top + 1] << 8) | px[top + 2], palest);
    },
  );

  testWithGame<TerrariumGame>(
    'nothing in the art lights into a bug\'s shell or chitin',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final ramps = game.litArt.ramps;
      final px = await bytesOf(ramps);
      int hex(ui.Color c) => c.toARGB32() & 0xFFFFFF;
      final bug = {
        for (final f in ['shell', 'chitin'])
          for (final c in Palette.ramps[f]!) hex(c),
      };
      expect(bug, hasLength(9));
      // The background's own colors and the town's ink, placed by the
      // pipeline, never step into a sprite's colors. (Sprites are lit by
      // the sprite ramps, which keep each family to itself.)
      final sprite = {
        for (final f in [
          'cream',
          'blush',
          'coral',
          'shell',
          'chitin',
          'fern',
          'nerve',
          'sage',
          'lacquer',
          'slate',
          'iris',
          'peach',
        ])
          for (final c in Palette.ramps[f]!) hex(c),
      };
      for (var c = 0; c < ramps.width; c++) {
        if (sprite.contains(hex(Palette.all[c]))) continue;
        for (var r = 0; r < ramps.height; r++) {
          final i = (r * ramps.width + c) * 4;
          final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
          expect(bug, isNot(contains(rgb)), reason: 'column $c, row $r');
        }
      }
      // The shell stays red as it shades: its darkest steps down into the
      // chitin, never into the background's browns.
      final shell0 = Palette.all.indexOf(Palette.shell0);
      for (var r = 0; r < ramps.height ~/ 2; r++) {
        final i = (r * ramps.width + shell0) * 4;
        final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
        expect(bug, contains(rgb), reason: 'row $r');
      }
    },
  );

  testWithGame<TerrariumGame>(
    'the shader lights the art as the rig works it out',
    TerrariumGame.new,
    (game) async {
      game.reduceMotion = true;
      await game.ready();
      final lit = game.litArt;
      expect(lit.program, isNotNull, reason: 'the light shader loads');
      game.update(0.1);
      final relights = lit.relights;
      game.update(0.1);
      expect(lit.relights, relights, reason: 'still light: no relight');

      final w = lit.albedo.width;
      final art = await bytesOf(lit.albedo);
      final map = await bytesOf(lit.normal);
      final ramps = await bytesOf(lit.ramps);
      final occlusion = await bytesOf(lit.shadows);
      final depth = await bytesOf(lit.depth);
      final out = await bytesOf(lit.image);
      final palette = {
        for (var c = 0; c < Palette.all.length; c++)
          Palette.all[c].toARGB32() & 0xFFFFFF: c,
      };
      List<int> rampColor(int col, int shift) {
        final i = ((steps + shift) * Palette.all.length + col) * 4;
        return ramps.sublist(i, i + 3);
      }

      var checked = 0, stepped = 0, inBeams = 0, shaded = 0, hazed = 0;
      for (var y = 2; y < lit.albedo.height; y += 5) {
        for (var x = 3; x < w; x += 4) {
          final i = (y * w + x) * 4;
          final rgb = (art[i] << 16) | (art[i + 1] << 8) | art[i + 2];
          final col = palette[rgb];
          final response = map[i + 2] / 255;
          if (art[i + 3] != 255 || col == null || response == 0) continue;
          final nx = map[i] / 255 * 2 - 1, ny = map[i + 1] / 255 * 2 - 1;
          final n = (nx, ny, math.sqrt(math.max(0, 1 - nx * nx - ny * ny)));
          final p = ui.Offset(x + 0.5, y + 0.5);
          final beam = game.beams.intensityAt(p);
          if (beam > 0) inBeams++;
          final shade = occlusion[i] / 255;
          if (shade * day.shadeSteps >= 1) shaded++;
          final far = depth[i] / 255;
          if (far >= 0.2) hazed++;
          final painted =
              (0.2126 * art[i] + 0.7152 * art[i + 1] + 0.0722 * art[i + 2]) /
              255;
          final shift = day.rampShiftAt(
            p,
            n,
            response: response,
            beam: beam,
            shade: shade,
            depth: far,
            painted: painted,
          );
          final t = day.tintAt(
            p,
            n,
            response: response,
            beam: beam,
            depth: far,
          );
          final tint = [t.$1, t.$2, t.$3];
          bool matches(int s) {
            final want = rampColor(col, s.clamp(-steps, steps));
            for (var c = 0; c < 3; c++) {
              if ((out[i + c] - (want[c] * tint[c]).clamp(0, 255)).abs() > 3) {
                return false;
              }
            }
            return true;
          }

          // A step can round either way between Dart and the GPU.
          expect(
            matches(shift) || matches(shift - 1) || matches(shift + 1),
            isTrue,
            reason: '($x, $y) shift $shift: ${out.sublist(i, i + 3)}',
          );
          if (shift != 0) stepped++;
          checked++;
        }
      }
      expect(checked, greaterThan(400));
      expect(stepped, greaterThan(checked ~/ 4), reason: 'the light shows');
      expect(inBeams, greaterThan(20), reason: 'some lie in the beams');
      expect(shaded, greaterThan(10), reason: 'some sit in contact shadow');
      expect(hazed, greaterThan(20), reason: 'some lie far back, in haze');

      // The sky glows on its own: untouched.
      final sky = (40 * w + 120) * 4;
      expect(out.sublist(sky, sky + 4), art.sublist(sky, sky + 4));
    },
  );

  test('the window\'s light lands as a pool its shape', () {
    final lights = [
      for (final b in LightBeams.beams) BeamLight(b.x, b.halfWidth, 1),
    ];
    final row = (LightBeams.nearRow + LightBeams.farRow) / 2;
    final shift = LightBeams.shiftAt(row);
    final panes = TerrariumArt.windowPanes;
    for (final pane in panes) {
      expect(
        LightBeams.poolAt(ui.Offset(pane.center.dx + shift, row), lights),
        greaterThan(0.9),
      );
    }
    // None past its sides, nor before or past its ends.
    for (final x in [panes.first.left - 8, panes.last.right + 8]) {
      expect(LightBeams.poolAt(ui.Offset(x + shift, row), lights), 0);
    }
    final x = panes.first.center.dx;
    expect(LightBeams.poolAt(ui.Offset(x, LightBeams.wallRow), lights), 0);
    expect(LightBeams.poolAt(ui.Offset(x, LightBeams.farRow + 20), lights), 0);
    // Light through a pane's top lands further forward than its bottom.
    expect(LightBeams.farRow, greaterThan(LightBeams.nearRow));
    expect(LightBeams.nearRow, greaterThan(LightBeams.wallRow));
  });

  test('a pool\'s edges are dithered, not faded', () {
    final lights = [
      for (final b in LightBeams.beams) BeamLight(b.x, b.halfWidth, 1),
    ];
    final pane = TerrariumArt.windowPanes.first;
    final y = ((LightBeams.nearRow + LightBeams.farRow) / 2).floorToDouble();
    // Every pixel is lit all the way or not at all.
    final edge = pane.left + LightBeams.shiftAt(y + 0.5);
    var lit = 0, dark = 0;
    for (var dy = 0; dy < 2; dy++) {
      for (var x = (edge - 3).floor(); x <= (edge + 3).ceil(); x++) {
        final v = LightBeams.poolAt(ui.Offset(x + 0.5, y + dy + 0.5), lights);
        expect(v == 0 || v == 1, isTrue, reason: '($x, ${y + dy}): $v');
        v == 1 ? lit++ : dark++;
      }
    }
    // Across its edge, some of each.
    expect(lit, greaterThan(2));
    expect(dark, greaterThan(2));
    // Mid-edge, half the pixels: the dither's checker.
    final mid = [
      for (var dy = 0; dy < 2; dy++)
        for (var dx = 0; dx < 2; dx++)
          LightBeams.poolAt(
            ui.Offset(edge.floor() + dx + 0.5, y + dy + 0.5),
            lights,
          ),
    ];
    expect(mid.where((v) => v == 1).length, inInclusiveRange(1, 3));
  });

  test('an upright sprite takes the light where its feet are', () {
    const p = ui.Offset(120.5, 300.5);
    expect(LightBeams.lightPointFor(p, 290, null), p);
    expect(LightBeams.lightPointFor(p, 290, 32), const ui.Offset(120.5, 321.5));
  });

  test('in a pool, an edge turned up toward the window catches a rim', () {
    final up = unit(0, -0.8, 0.6);
    expect(day.poolRimAt(up), greaterThan(0.2));
    expect(day.poolRimAt((0.0, 0.0, 1.0)), 0, reason: 'not a flat face');
    expect(day.poolRimAt(unit(0, 0.8, 0.6)), 0, reason: 'nor turned down');
    // And the shader's steps take it.
    const p = ui.Offset(176, 340);
    final withRim = day.rampShiftAt(p, up, response: 0, beam: 1);
    final without = day.rampShiftAt(p, up, response: 0);
    final facing = day.facingBeams(up) * day.poolSteps;
    expect(withRim - without, (facing + day.poolRimAt(up) + 0.5).floor());
  });

  test('moss in a pool steps up past the light\'s range', () {
    const p = ui.Offset(176, 340);
    const flat = (0.0, 0.0, 1.0);
    final shade = day.rampShiftAt(p, flat, response: 0.5);
    final lit = day.rampShiftAt(p, flat, response: 0.5, beam: 1);
    expect(lit - shade, greaterThanOrEqualTo(1));
    expect(lit, greaterThanOrEqualTo(1), reason: 'sun on the floor shows');
  });

  test('a surface in a sunbeam, facing it, is lit brighter', () {
    const p = ui.Offset(120, 300);
    final facing = SceneLight.day.beamFrom;
    final n = unit(facing.$1, facing.$2, facing.$3);
    expect(lum(day.at(p, n, beam: 1)), greaterThan(lum(day.at(p, n)) + 0.1));
    // Turned away from the beams, it gets none of them.
    final away = unit(-facing.$1, -facing.$2, 0.2);
    expect(
      lum(day.relativeAt(p, away, beam: 1)),
      closeTo(lum(day.relativeAt(p, away)), 1e-9),
    );
  });

  testWithGame<TerrariumGame>(
    'the art is relit as the beams drift, and not with Reduce Motion',
    // No critters: their shadows relight the art as they walk.
    () => TerrariumGame(critters: const []),
    (game) async {
      await game.ready();
      final lit = game.litArt;
      game.update(0.1);
      final before = lit.relights;
      for (var i = 0; i < 20; i++) {
        game.update(0.25);
      }
      expect(lit.relights, greaterThan(before));

      game.reduceMotion = true;
      game.update(0.1);
      final held = lit.relights;
      for (var i = 0; i < 20; i++) {
        game.update(0.25);
      }
      expect(lit.relights, held);
    },
  );
}
