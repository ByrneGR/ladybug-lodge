import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/chimney_smoke.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';

final _w = TerrariumArt.size.width.toInt();
final _h = TerrariumArt.size.height.toInt();

TerrariumGame _game() => TerrariumGame(random: math.Random(9));

/// Steps only the smoke (and the light): the whole scene relights as the
/// beams drift, too slow for minutes of frames.
void _run(
  TerrariumGame game,
  double seconds, {
  double dt = 0.05,
  void Function()? each,
}) {
  for (var t = 0.0; t < seconds; t += dt) {
    game.clock.update(dt);
    game.smoke.update(dt);
    each?.call();
  }
}

Future<Uint8List> _render(ChimneySmoke smoke) async {
  final recorder = ui.PictureRecorder();
  smoke.render(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(_w, _h);
  picture.dispose();
  return (await image.toByteData())!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the chimneys', () {});

  group('the smoke', () {
    test('is palette colors at every time of day, swapped not mixed', () {
      for (final time in TimeOfDay.values) {
        final smoke = Lighting.of(time).smoke;
        expect(smoke, hasLength(2));
        for (final c in smoke) {
          expect(Palette.all, contains(c), reason: '$time');
        }
      }
      for (var t = 0.0; t <= 1; t += 0.1) {
        final l = Lighting.lerp(Lighting.sunset, Lighting.night, t);
        expect([
          Lighting.sunset.smoke,
          Lighting.night.smoke,
        ], contains(l.smoke));
      }
    });

    testWithGame<TerrariumGame>(
      'draws over the clouds and birds, under everything on the ground',
      _game,
      (game) async {
        await game.ready();
        expect(game.smoke.priority, Depth.smoke);
        expect(Depth.smoke, greaterThan(Depth.birds));
        expect(Depth.smoke, lessThan(Depth.ground));
      },
    );

    testWithGame<TerrariumGame>('none rises with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      game.reduceMotion = true;
      final px = await _render(game.smoke);
      expect(px.where((v) => v != 0), isEmpty, reason: 'not even at load');
      _run(game, 30, each: () => expect(game.smoke.puffs, isEmpty));
    });
  });
}
