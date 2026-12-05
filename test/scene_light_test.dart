import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/terrarium_game.dart';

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
  TestWidgetsFlutterBinding.ensureInitialized();
  const sunset = SceneLight.sunset;
  const steps = SceneLight.rampSteps;

  test('a flat surface in the middle keeps its painted colors', () {
    const p = SceneLight.neutralAt;
    expect(lum(sunset.relativeAt(p, (0, 0, 1))), closeTo(1, 0.07));
    expect(sunset.rampShiftAt(p, (0, 0, 1)), 0);
  });

  test('surfaces turned toward the sun step up, away step down', () {
    const p = ui.Offset(88, 170);
    expect(sunset.rampShiftAt(p, unit(-0.6, -0.2, 0.75)), greaterThan(0));
    expect(sunset.rampShiftAt(p, unit(0.6, 0.4, 0.7)), lessThan(0));
    // Less response, smaller steps.
    expect(sunset.rampShiftAt(p, unit(-0.6, -0.2, 0.75), response: 0), 0);
  });

  test('edges turned up toward the window catch a warm rim', () {
    const p = ui.Offset(120, 160);
    final up = unit(0, -0.9, 0.4), down = unit(0, 0.9, 0.4);
    expect(sunset.rampShiftAt(p, up), greaterThan(sunset.rampShiftAt(p, down)));
    final (r, _, b) = sunset.at(p, up);
    expect(r, greaterThan(b), reason: 'warm: more red than blue');
  });

  test('ramp steps stay within the ramps', () {
    for (final n in [unit(0, 0, 1), unit(-1, -1, 0.2), unit(1, 1, 0.1)]) {
      for (final p in const [ui.Offset(0, 120), ui.Offset(170, 250)]) {
        expect(sunset.rampShiftAt(p, n), inInclusiveRange(-steps, steps));
      }
    }
  });

  test('night is darker than sunset; the rig eases between them', () {
    const n = (0.0, 0.0, 1.0);
    const p = SceneLight.neutralAt;
    expect(
      lum(SceneLight.night.relativeAt(p, n)),
      lessThan(lum(sunset.relativeAt(p, n))),
    );
    expect(SceneLight.night.rampShiftAt(p, n), lessThan(0));
    final half = SceneLight.lerp(sunset, SceneLight.night, 0.5);
    expect(half.sunStrength, closeTo(0.525, 1e-9));
    expect(
      Lighting.lerp(Lighting.sunset, Lighting.night, 1).scene.ambient,
      SceneLight.night.ambient,
    );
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
    'the shader lights the art as the rig works it out',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      expect(lit.program, isNotNull, reason: 'the light shader loads');
      expect(lit.relights, 1);
      game.update(0.1);
      expect(lit.relights, 1, reason: 'unchanged light: no relight');

      final w = lit.albedo.width;
      final art = await bytesOf(lit.albedo);
      final map = await bytesOf(lit.normal);
      final ramps = await bytesOf(lit.ramps);
      final out = await bytesOf(lit.image);
      final palette = {
        for (var c = 0; c < Palette.all.length; c++)
          Palette.all[c].toARGB32() & 0xFFFFFF: c,
      };
      List<int> rampColor(int col, int shift) {
        final i = ((steps + shift) * Palette.all.length + col) * 4;
        return ramps.sublist(i, i + 3);
      }

      var checked = 0, stepped = 0;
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
          final shift = sunset.rampShiftAt(p, n, response: response);
          final t = sunset.tintAt(p, n, response: response);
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

      // The sky glows on its own: untouched.
      final sky = (20 * w + 40) * 4;
      expect(out.sublist(sky, sky + 4), art.sublist(sky, sky + 4));
    },
  );

  testWithGame<TerrariumGame>(
    'a new time of day relights the art',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      game.clock.change(TimeOfDay.night, seconds: 1);
      game.update(0.5);
      expect(game.litArt.relights, greaterThan(1));
    },
  );
}
