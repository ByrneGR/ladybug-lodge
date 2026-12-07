import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/haze_shimmer.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';

final _w = TerrariumArt.size.width.toInt();
final _h = TerrariumArt.size.height.toInt();
final _wave = TerrariumArt.hazeShimmer;

/// [haze] drawn on its own at [scale] physical pixels per art pixel, so
/// every slide lands on whole pixels, as on a phone.
Future<(Uint8List, int)> _render(HazeShimmer haze, int scale) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(scale.toDouble());
  haze.render(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(_w * scale, _h * scale);
  picture.dispose();
  return ((await image.toByteData())!.buffer.asUint8List(), scale);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('shimmers at sunset, less at sunrise, not at night', () {
    expect(Lighting.sunset.shimmer, 1);
    expect(Lighting.sunrise.shimmer, inExclusiveRange(0, 1));
    expect(Lighting.night.shimmer, 0);
    expect(
      _wave.reach,
      lessThan(2),
      reason: 'very slight: under a coarse pixel',
    );
  });

  group('the shimmer', () {
    testWithGame<TerrariumGame>(
      'draws just over the art, under the clouds',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        expect(game.haze.priority, Depth.haze);
        expect(Depth.haze, greaterThan(Depth.art));
        expect(Depth.haze, lessThan(Depth.clouds));
      },
    );

    testWithGame<TerrariumGame>(
      'slides each row less than a pixel, by whole physical pixels, repeating',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        final scale = game.fit!.scale;
        final seen = <double>{};
        for (var t = 0.0; t < 2 * _wave.period; t += 0.37) {
          game.haze.time = t;
          for (var row = _wave.top - 2; row < _wave.bottom + 2; row++) {
            final s = game.haze.shiftOf(row);
            if (row < _wave.top || row >= _wave.bottom) {
              expect(s, 0);
              continue;
            }
            seen.add(s);
            expect(s.abs(), lessThanOrEqualTo(_wave.reach + 0.5 / scale));
            expect(s * scale, closeTo((s * scale).roundToDouble(), 1e-9));
            game.haze.time = t + _wave.period;
            expect(
              game.haze.shiftOf(row),
              closeTo(s, 1e-9),
              reason: 'it repeats',
            );
            game.haze.time = t;
          }
        }
        expect(seen.length, greaterThan(2), reason: 'it moves');
      },
    );

    testWithGame<TerrariumGame>(
      'holds still at night and with Reduce Motion',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        game.clock.change(TimeOfDay.night, seconds: 0);
        game.haze.time = 2;
        for (var row = _wave.top; row < _wave.bottom; row++) {
          expect(game.haze.shiftOf(row), 0);
        }
        game.clock.change(TimeOfDay.sunset, seconds: 0);
        game.reduceMotion = true;
        final before = game.haze.time;
        game.haze.update(5);
        expect(game.haze.time, before);
        for (var row = _wave.top; row < _wave.bottom; row++) {
          expect(game.haze.shiftOf(row), 0);
        }
        final (px, _) = await _render(game.haze, 1);
        expect(px.where((v) => v != 0), isEmpty, reason: 'as painted');
      },
    );
  });
}
