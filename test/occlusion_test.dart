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
  final shadeSteps = SceneLight.sunset.shadeSteps;

  testWithGame<TerrariumGame>(
    'contact shadows sit where hills, rocks and pebbles meet the ground',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final lit = game.litArt;
      final map = lit.occlusion;
      expect(map.width, lit.albedo.width);
      expect(map.height, lit.albedo.height);
      final px = await bytesOf(map);
      final w = map.width, d = lit.density;
      // Steps darker at art pixel (x, y): the most of its own pixels.
      double at(int x, int y) => [
        for (var j = 0; j < d; j++)
          for (var i = 0; i < d; i++)
            px[((y * d + j) * w + x * d + i) * 4] / 255 * shadeSteps,
      ].reduce((a, b) => a > b ? a : b);
      double most(int x, int y0, int y1) =>
          [for (var y = y0; y < y1; y++) at(x, y)]
              .reduce((a, b) => a > b ? a : b);

      // The ground right under the rocks.
      expect(most(130, 184, 189), greaterThanOrEqualTo(1.5), reason: 'big');
      expect(most(27, 162, 166), greaterThanOrEqualTo(1.5), reason: 'left');
      // The soil under the moss lip, and a gap between the pebbles.
      expect(most(88, 210, 222), greaterThanOrEqualTo(1.5), reason: 'soil');
      expect(most(88, 236, 258), greaterThanOrEqualTo(1.5), reason: 'gap');
      // Open path, the wall behind the hills and the sky: untouched.
      expect(at(100, 183), lessThan(0.5));
      expect(at(40, 125), 0);
      expect(at(40, 20), 0);

      // Soft, and only along the seams: never more than a few steps, and
      // most of the jar not at all.
      var shaded = 0;
      for (var i = 0; i < px.length; i += 4) {
        expect(px[i + 3], 255, reason: 'opaque (Flutter premultiplies)');
        final steps = px[i] / 255 * shadeSteps;
        expect(steps, lessThanOrEqualTo(2.5));
        if (steps >= 0.5) shaded++;
      }
      expect(shaded, greaterThan(500));
      expect(shaded, lessThan(px.length ~/ 4 ~/ 8));
    },
  );
}
