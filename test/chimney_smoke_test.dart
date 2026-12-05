import 'dart:io';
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

bool _inLowerPanes(ui.Offset p) =>
    ChimneySmoke.panes.any((r) => r.contains(p + const ui.Offset(0.5, 0.5)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the chimneys', () {
    test('sit on the town\'s roofs, with sky above them', () async {
      final codec = await ui.instantiateImageCodec(
        File('assets/images/${TerrariumArt.artFile}').readAsBytesSync(),
      );
      final image = (await codec.getNextFrame()).image;
      final px = (await image.toByteData())!.buffer.asUint8List();
      ui.Color at(double x, double y) {
        final i = (y.toInt() * image.width + x.toInt()) * 4;
        return ui.Color.fromARGB(px[i + 3], px[i], px[i + 1], px[i + 2]);
      }

      final sky = Palette.ramps['glow']!;
      final stack = [Palette.rose1, Palette.rose2, Palette.dusk0];
      for (final c in TerrariumArt.chimneys) {
        expect(c.dx, c.dx.roundToDouble());
        expect(c.dy, c.dy.roundToDouble());
        expect(_inLowerPanes(c), isTrue, reason: '$c');
        expect(sky, contains(at(c.dx, c.dy)), reason: 'sky at $c');
        expect(stack, contains(at(c.dx, c.dy + 1)), reason: 'a stack under $c');
      }
    });
  });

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

    testWithGame<TerrariumGame>(
      'is rising when the jar opens, and keeps rising',
      _game,
      (game) async {
        await game.ready();
        expect(game.smoke.puffs, isNotEmpty);
        for (var c = 0; c < TerrariumArt.chimneys.length; c++) {
          var since = 0.0;
          _run(
            game,
            60,
            each: () {
              final newest = game.smoke.puffs.where((p) => p.chimney == c);
              since = newest.isEmpty ? since + 0.05 : newest.last.age;
              expect(since, lessThan(TerrariumArt.smoke.every + 0.1));
            },
          );
        }
      },
    );

    testWithGame<TerrariumGame>(
      'rises a few whole pixels from its chimney, in the panes, fraying',
      _game,
      (game) async {
        await game.ready();
        final wisp = TerrariumArt.smoke;
        final low = <int>[0, 0];
        _run(
          game,
          120,
          each: () {
            for (final p in game.smoke.puffs) {
              final at = p.at;
              final from = TerrariumArt.chimneys[p.chimney];
              expect(at.dx, at.dx.roundToDouble());
              expect(at.dy, at.dy.roundToDouble());
              expect(_inLowerPanes(at), isTrue, reason: '$at');
              expect(at.dy, lessThanOrEqualTo(from.dy));
              final height = from.dy - at.dy;
              expect(height, lessThanOrEqualTo(wisp.rise * wisp.life.$2 + 1));
              expect((at.dx - from.dx).abs(), lessThanOrEqualTo(4));
              // Lower half and upper half of its greatest height.
              low[height < wisp.rise * wisp.life.$2 / 2 ? 0 : 1]++;
            }
          },
        );
        expect(
          low[1],
          lessThan(low[0] * 0.8),
          reason: 'fewer puffs higher up: it frays out',
        );
      },
    );

    testWithGame<TerrariumGame>(
      'draws only its colors, only in the lower panes',
      _game,
      (game) async {
        await game.ready();
        final colors = game.lighting.smoke;
        for (var k = 0; k < 6; k++) {
          _run(game, 1.3);
          final px = await _render(game.smoke);
          var drawn = 0;
          for (var i = 0; i < px.length; i += 4) {
            if (px[i + 3] == 0) continue;
            drawn++;
            final at = ui.Offset(
              (i ~/ 4 % _w).toDouble(),
              (i ~/ 4 ~/ _w) * 1.0,
            );
            expect(_inLowerPanes(at), isTrue, reason: '$at');
            expect(px[i + 3], 255);
            expect(
              colors,
              contains(ui.Color.fromARGB(255, px[i], px[i + 1], px[i + 2])),
              reason: '$at',
            );
          }
          expect(drawn, greaterThan(0));
        }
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
