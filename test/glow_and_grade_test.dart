import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/glow_and_grade.dart';
import 'package:little_critters/scene/lighting.dart';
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

  test('the sunset grade is gentle: warm shadows, a little contrast', () {
    final m = Grade.sunset.matrix;
    // Every channel, not just brightness: a grade that pushes one channel
    // (red, say) turns a pink sky hot pink while its brightness barely moves.
    for (final c in const [
      (0.73, 0.43, 0.61), // the pink sky
      (0.53, 0.47, 0.09), // moss
      (0.70, 0.34, 0.19), // the wood frame
      (0.39, 0.19, 0.15), // soil
    ]) {
      final out = applyColor(m, c);
      expect(out.$1, closeTo(c.$1, 0.035), reason: 'red of $c');
      expect(out.$2, closeTo(c.$2, 0.035), reason: 'green of $c');
      expect(out.$3, closeTo(c.$3, 0.035), reason: 'blue of $c');
    }
    final black = applyColor(m, (0, 0, 0));
    expect(black.$3, greaterThan(black.$2), reason: 'shadows lift purple');
    final grey = applyColor(m, (0.5, 0.5, 0.5));
    expect(grey.$1, greaterThan(grey.$3), reason: 'mids lean warm');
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
    // Only the brightest things bloom.
    expect(Bloom.day.threshold, greaterThan(Bloom.sunset.threshold));
    expect(Bloom.day.strength, lessThan(Bloom.sunset.strength));
  });

  test('night is darker and cooler than sunset', () {
    const c = (0.6, 0.5, 0.4);
    final night = applyColor(Grade.night.matrix, c);
    final sunset = applyColor(Grade.sunset.matrix, c);
    expect(lum(night), lessThan(lum(sunset)));
    expect(night.$3 - night.$1, greaterThan(sunset.$3 - sunset.$1));
  });

  test('only bright things glow, not merely saturated ones', () {
    final pass = Bloom.sunset.brightPass;
    const sky = (0.73, 0.43, 0.61); // the pink sky: saturated, not bright
    const moss = (0.80, 0.72, 0.11); // a sunlit crest
    const window = (1.0, 0.85, 0.5); // a lit town window
    expect(lum(applyColor(pass, sky)), 0);
    expect(lum(applyColor(pass, window)), greaterThan(0.3));
    expect(
      lum(applyColor(pass, moss)),
      lessThan(lum(applyColor(pass, window)) / 2),
      reason: 'a sunlit crest glows a little, a lit window a lot',
    );
  });

  test('grade and bloom ease between times of day', () {
    final half = Lighting.lerp(Lighting.sunset, Lighting.night, 0.5);
    expect(
      half.grade.exposure,
      closeTo((Grade.sunset.exposure + Grade.night.exposure) / 2, 1e-9),
    );
    expect(
      half.bloom.threshold,
      closeTo((Bloom.sunset.threshold + Bloom.night.threshold) / 2, 1e-9),
    );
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
