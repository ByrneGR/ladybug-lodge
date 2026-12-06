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
      final w = map.width;
      // Steps darker at pixel (x, y).
      double at(int x, int y) => px[(y * w + x) * 4] / 255 * shadeSteps;
      // The most in a column two pixels wide, rows [y0] to [y1].
      double most(int x, int y0, int y1) => [
        for (var y = y0; y < y1; y++) ...[at(x, y), at(x + 1, y)],
      ].reduce((a, b) => a > b ? a : b);

      // The ground right under the rocks.
      expect(most(260, 368, 378), greaterThanOrEqualTo(1.5), reason: 'big');
      expect(most(54, 324, 332), greaterThanOrEqualTo(1.5), reason: 'left');
      // The soil under the moss lip, and a gap between the pebbles.
      expect(most(176, 420, 444), greaterThanOrEqualTo(1.5), reason: 'soil');
      expect(most(176, 472, 516), greaterThanOrEqualTo(1.5), reason: 'gap');
      // Open path, the wall behind the hills and the sky: untouched.
      expect(at(200, 366), lessThan(0.5));
      expect(at(80, 250), 0);
      expect(at(80, 40), 0);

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
