import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/terrarium_game.dart';

Future<Uint8List> bytesOf(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

/// The art lit with [light] through [depth] (the game's maps otherwise),
/// as the light shader draws it.
Future<Uint8List> litWith(
  TerrariumGame game,
  SceneLight light,
  ui.Image depth,
) async {
  final lit = game.litArt;
  final shader = lit.program!.fragmentShader();
  final w = lit.albedo.width, h = lit.albedo.height;
  final size = ui.Size(w.toDouble(), h.toDouble());
  light.apply(
    shader,
    size: size,
    albedo: lit.index,
    normal: lit.normal,
    ramps: lit.ramps,
    occlusion: lit.occlusion,
    depth: depth,
  );
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
      .drawRect(ui.Offset.zero & size, ui.Paint()..shader = shader);
  final image = recorder.endRecording().toImageSync(w, h);
  shader.dispose();
  return bytesOf(image);
}

/// A depth map with nothing far back: no haze anywhere.
ui.Image noDepth(int w, int h) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF000000),
  );
  return recorder.endRecording().toImageSync(w, h);
}

/// Mean luminance, its spread, and mean red, green and blue (0..255) of
/// [px] over the pixels [where] picks.
({double lum, double spread, double r, double g, double b}) stats(
  Uint8List px,
  bool Function(int i) where,
) {
  var n = 0;
  var sl = 0.0, sll = 0.0, sr = 0.0, sg = 0.0, sb = 0.0;
  for (var i = 0; i < px.length; i += 4) {
    if (!where(i)) continue;
    final l = 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
    n++;
    sl += l;
    sll += l * l;
    sr += px[i];
    sg += px[i + 1];
    sb += px[i + 2];
  }
  final mean = sl / n;
  return (
    lum: mean,
    spread: math.sqrt(sll / n - mean * mean),
    r: sr / n,
    g: sg / n,
    b: sb / n,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sunset = SceneLight.sunset;
  const p = SceneLight.neutralAt, flat = (0.0, 0.0, 1.0);

  test('no depth, no haze', () {
    for (final light in [sunset, SceneLight.sunrise, SceneLight.night]) {
      expect(light.hazeStepsAt(0, 0.2), 0);
      expect(
        light.rampShiftAt(p, flat, depth: 0, painted: 0.2),
        light.rampShiftAt(p, flat),
      );
      expect(light.tintAt(p, flat, depth: 0), light.tintAt(p, flat));
    }
  });

  test('far off, colors step lighter and closer together', () {
    // Lighter on the whole...
    expect(sunset.hazeStepsAt(1, SceneLight.hazePivot), sunset.hazeLift);
    expect(sunset.rampShiftAt(p, flat, depth: 1), greaterThan(0));
    // ...and dark colors more than light ones: lower contrast.
    final dark = sunset.hazeStepsAt(1, 0.35);
    final light = sunset.hazeStepsAt(1, 0.7);
    expect(dark, greaterThan(light + 0.5));
    // Gentle: never more than a couple of steps.
    for (final painted in [0.2, 0.4, 0.6, 0.8]) {
      expect(sunset.hazeStepsAt(1, painted).abs(), lessThanOrEqualTo(2.5));
    }
  });

  test('far off, the light models the hills more softly', () {
    (double, double, double) unit(double x, double y, double z) {
      final l = math.sqrt(x * x + y * y + z * z);
      return (x / l, y / l, z / l);
    }

    final toSun = unit(-0.8, -0.5, 0.35), away = unit(0.8, 0.6, 0.2);
    int spread(double depth) =>
        sunset.rampShiftAt(p, toSun, depth: depth) -
        sunset.rampShiftAt(p, away, depth: depth);
    expect(spread(1), lessThan(spread(0)));
    // And contact shadows are softer there too.
    expect(
      sunset.rampShiftAt(p, flat, shade: 2 / 3, depth: 1),
      greaterThan(sunset.rampShiftAt(p, flat, shade: 2 / 3)),
    );
  });

  test('the haze follows the time of day', () {
    double coolness((double, double, double) t) => t.$3 / t.$1;
    final near = sunset.tintAt(p, flat);
    final far = sunset.tintAt(p, flat, depth: 1);
    expect(coolness(far), greaterThan(coolness(near)), reason: 'cooler');
    // Night's haze is bluer, and hardly lightens.
    const night = SceneLight.night;
    expect(
      coolness(night.hazeTintFull),
      greaterThan(coolness(sunset.hazeTintFull)),
    );
    expect(night.hazeLift, lessThan(sunset.hazeLift));
    // Lighting eases the haze between times of day.
    final half = Lighting.lerp(Lighting.sunset, Lighting.night, 0.5).scene;
    expect(
      half.hazeLift,
      closeTo((sunset.hazeLift + night.hazeLift) / 2, 1e-9),
    );
    expect(half.hazeColor.$1, lessThan(sunset.hazeColor.$1));
  });

  testWithGame<TerrariumGame>(
    'the depth map puts the back hills far off and the front ones near',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      final map = lit.depth;
      expect(map.width, lit.albedo.width);
      expect(map.height, lit.albedo.height);
      final px = await bytesOf(map);
      final w = map.width, d = lit.density;
      // At art pixel (x, y) (each hill is one depth all over).
      double at(int x, int y) => px[(y * d * w + x * d) * 4] / 255;
      for (var i = 0; i < px.length; i += 4) {
        expect(px[i + 3], 255, reason: 'opaque (Flutter premultiplies)');
      }

      final back = at(112, 145); // backCenterHill
      final backLeft = at(30, 145); // backLeftHill
      final center = at(100, 168); // centerHill
      expect(back, closeTo(1, 0.02));
      expect(backLeft, greaterThan(0.6));
      expect(center, inExclusiveRange(0.1, backLeft));
      // Each hill is one distance, all over.
      expect(at(96, 165), closeTo(center, 0.01));
      expect(at(130, 162), closeTo(center, 0.01));
      // The front hills, the soil, the wall and the sky: none.
      expect(at(36, 200), 0, reason: 'frontLeftHill');
      expect(at(140, 202), 0, reason: 'frontRightHill');
      expect(at(28, 182), 0, reason: 'leftMidHill');
      expect(at(88, 225), 0, reason: 'soil');
      expect(at(40, 125), 0, reason: 'the wall behind');
      expect(at(40, 20), 0, reason: 'sky');
    },
  );

  testWithGame<TerrariumGame>(
    'the shader hazes the back hills and leaves the front ones as they were',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      expect(lit.program, isNotNull);
      final w = lit.albedo.width, h = lit.albedo.height;
      final depth = await bytesOf(lit.depth);
      final normal = await bytesOf(lit.normal);
      final none = noDepth(w, h);
      bool far(int i) => depth[i] >= 0.7 * 255 && normal[i + 2] > 0;
      bool near(int i) {
        final y = i ~/ 4 ~/ w ~/ lit.density;
        return depth[i] == 0 && normal[i + 2] > 0 && y >= 190 && y < 214;
      }

      for (final light in [sunset, SceneLight.night, SceneLight.sunrise]) {
        final clear = await litWith(game, light, none);
        final hazed = await litWith(game, light, lit.depth);
        final before = stats(clear, far), after = stats(hazed, far);
        expect(after.lum, greaterThan(before.lum), reason: 'lighter');
        // Flatter. Night's haze hardly lightens, and the back hills are
        // drawn in a few bands (`floor_polish.py`), so at night its lift
        // rounds to the same ramp steps: there it only mustn't add contrast.
        final slack = light == SceneLight.night ? 1.01 : 1.0;
        expect(
          after.spread,
          lessThan(before.spread * slack),
          reason: 'flatter',
        );
        expect(
          after.b / after.r,
          greaterThan(before.b / before.r),
          reason: 'cooler',
        );
        // Gentle: still moss, green over blue, not washed out.
        expect(after.g, greaterThan(after.b + 40), reason: 'still moss');
        expect(after.lum - before.lum, lessThan(40), reason: 'gentle');

        // The front hills: exactly as they were.
        for (var i = 0; i < clear.length; i += 4) {
          if (!near(i)) continue;
          expect(hazed.sublist(i, i + 4), clear.sublist(i, i + 4));
        }
      }

      // Night's haze lightens less than sunset's.
      double lift(Uint8List a, Uint8List b) =>
          stats(b, far).lum - stats(a, far).lum;
      final sunsetLift = lift(
        await litWith(game, sunset, none),
        await litWith(game, sunset, lit.depth),
      );
      final nightLift = lift(
        await litWith(game, SceneLight.night, none),
        await litWith(game, SceneLight.night, lit.depth),
      );
      expect(nightLift, lessThan(sunsetLift));
    },
  );
}
