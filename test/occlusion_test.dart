import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/terrarium_game.dart';

Future<Uint8List> bytesOf(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shadeSteps = SceneLight.day.shadeSteps;

  testWithGame<TerrariumGame>(
    'contact shadows sit where the pebble walls meet the moss',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      final map = lit.occlusion;
      expect(map.width, lit.albedo.width);
      expect(map.height, lit.albedo.height);
      final px = await bytesOf(map);
      final w = map.width;
      // Steps darker at pixel (x, y).
      double at(int x, int y) => px[(y * w + x) * 4] / 255 * shadeSteps;
      // The most in a column two pixels wide, rows [y0] to [y1].
      double most(int x, int y0, int y1) => [
        for (var y = y0; y < y1; y++) ...[at(x, y), at(x + 1, y)],
      ].reduce((a, b) => a > b ? a : b);

      // The moss right at each wall's foot, darkest where it touches, then
      // a cast shadow a few rows long.
      for (final x in [100, 180, 250]) {
        expect(most(x, 290, 300), greaterThanOrEqualTo(2.5), reason: 'upper');
        expect(most(x, 414, 424), greaterThanOrEqualTo(2.5), reason: 'lower');
        expect(at(x, 306), lessThan(0.1), reason: 'short');
      }
      // The cast shadow's edge is hard: from shadow to sun in one row.
      for (final x in [180, 250]) {
        final edge = [
          for (var y = 290; y < 306; y++)
            if (at(x, y) >= 1.9 && at(x, y + 1) < 0.1) y,
        ];
        expect(edge, isNotEmpty, reason: 'hard edge at $x');
      }
      // Open moss, the wall behind the planter and the sky: untouched.
      expect(at(200, 350), lessThan(0.5));
      expect(at(176, 150), 0);
      expect(at(80, 40), 0);

      // Only along the seams: never more than a few steps, and most of the
      // planter not at all.
      var shaded = 0;
      for (var i = 0; i < px.length; i += 4) {
        expect(px[i + 3], 255, reason: 'opaque (Flutter premultiplies)');
        final steps = px[i] / 255 * shadeSteps;
        expect(steps, lessThanOrEqualTo(shadeSteps + 0.01));
        if (steps >= 0.5) shaded++;
      }
      expect(shaded, greaterThan(2000));
      expect(shaded, lessThan(px.length ~/ 4 ~/ 8));
    },
  );
}
