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
    'the depth map hazes the planter\'s back a little and its front none',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      final map = lit.depth;
      expect(map.width, lit.albedo.width);
      expect(map.height, lit.albedo.height);
      final px = await bytesOf(map);
      final w = map.width;
      double at(int x, int y) => px[(y * w + x) * 4] / 255;
      for (var i = 0; i < px.length; i += 4) {
        expect(px[i + 3], 255, reason: 'opaque (Flutter premultiplies)');
      }
      // The moss by its row: the back row a little hazed, the front none.
      final back = at(180, 176), middle = at(180, 380), front = at(180, 568);
      expect(back, closeTo(SceneLight.depthOfRow(176.5), 0.01));
      expect(back, inInclusiveRange(0.2, 0.45), reason: 'gentle: it\'s close');
      expect(middle, inExclusiveRange(front, back));
      expect(front, lessThan(0.02));
      // One depth across a row.
      expect(at(60, 380), closeTo(middle, 0.01));
      expect(at(300, 380), closeTo(middle, 0.01));
      // A prop is as far back as its foot, all over.
      final log = game.map.occluder('log');
      final logDepth = SceneLight.depthOfRow(log.baseY);
      expect(at(40, 200), closeTo(logDepth, 0.01), reason: 'the log');
      // The room and the window: none.
      expect(at(176, 150), 0, reason: 'the wall');
      expect(at(120, 60), 0, reason: 'sky');
      expect(at(176, 600), 0, reason: 'the front board');
    },
  );

  testWithGame<TerrariumGame>(
    'the shader hazes the planter\'s back and leaves its front as it was',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      expect(lit.program, isNotNull);
      final w = lit.albedo.width, h = lit.albedo.height;
      final depth = await bytesOf(lit.depth);
      final normal = await bytesOf(lit.normal);
      final none = noDepth(w, h);
      // The moss at the back, between the log and the waterfall.
      bool far(int i) {
        final x = i ~/ 4 % w;
        return depth[i] >= 0.25 * 255 &&
            normal[i + 2] > 0 &&
            x > 120 &&
            x < 190;
      }

      bool near(int i) {
        final y = i ~/ 4 ~/ w;
        return depth[i] == 0 && normal[i + 2] > 0 && y >= 572 && y < 612;
      }

      for (final light in [sunset, SceneLight.night, SceneLight.sunrise]) {
        final clear = await litWith(game, light, none);
        final hazed = await litWith(game, light, lit.depth);
        final before = stats(clear, far), after = stats(hazed, far);
        expect(after.lum, greaterThan(before.lum), reason: 'lighter');
        // Flatter, or at least no more contrasty: the planter is close, so
        // its haze is slight and often rounds to the same ramp steps.
        const slack = 1.01;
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

        // The front board: exactly as it was.
        for (var i = 0; i < clear.length; i += 4) {
          if (!near(i)) continue;
          expect(hazed.sublist(i, i + 4), clear.sublist(i, i + 4));
        }
      }
    },
  );
}
