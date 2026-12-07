import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/glow_and_grade.dart';
import 'package:little_critters/scene/terrarium_game.dart';

double lum((double, double, double) c) =>
    0.2126 * c.$1 + 0.7152 * c.$2 + 0.0722 * c.$3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the neutral grade changes nothing', () {
    final m = Grade.neutral.matrix;
    for (var i = 0; i < 20; i++) {
      final identity = (i % 6 == 0 && i < 19) ? 1.0 : 0.0;
      expect(m[i], closeTo(identity, 1e-9), reason: 'entry $i');
    }
  });

  test('the day grade keeps the painting as painted, a little crisper', () {
    final m = Grade.day.matrix;
    for (final c in const [
      (0.45, 0.72, 0.95), // the sky
      (0.55, 0.69, 0.13), // moss
      (0.66, 0.42, 0.23), // the planter's wood
      (0.95, 0.90, 0.84), // the paper
    ]) {
      final out = applyColor(m, c);
      expect(out.$1, closeTo(c.$1, 0.03), reason: 'red of $c');
      expect(out.$2, closeTo(c.$2, 0.03), reason: 'green of $c');
      expect(out.$3, closeTo(c.$3, 0.03), reason: 'blue of $c');
    }
    // No tinted lift: black stays black, grey stays grey.
    final black = applyColor(m, (0, 0, 0));
    expect(lum(black), closeTo(0, 0.02));
    final grey = applyColor(m, (0.5, 0.5, 0.5));
    expect(grey.$1, closeTo(grey.$3, 1e-6));
    // Every channel, not just brightness: a grade that pushes one channel
    // turns the sky off-color while its brightness barely moves.
  });

  test('only bright things glow, not merely saturated ones', () {
    final pass = Bloom.day.brightPass;
    const sky = (0.27, 0.62, 0.90); // the blue sky: saturated, not bright
    const moss = (0.55, 0.69, 0.13); // sunlit moss
    const cloud = (1.0, 1.0, 0.98); // a cloud, or the water's sparkle
    expect(lum(applyColor(pass, sky)), 0);
    expect(lum(applyColor(pass, moss)), 0);
    expect(lum(applyColor(pass, cloud)), greaterThan(0.3));
  });

  testWithGame<TerrariumGame>(
    'the camera grades the frame and adds the glow',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      game.setDevicePixelRatio(3);
      game.onGameResize(Vector2(402, 874));
      expect(game.camera.postProcess, isA<GlowAndGrade>());
      final rec = ui.PictureRecorder();
      game.render(ui.Canvas(rec));
      final image = rec.endRecording().toImageSync(402, 874);
      expect(image.width, 402);
    },
  );
}
