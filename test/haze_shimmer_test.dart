import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/haze_shimmer.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';

import 'art_helper.dart';

final _w = TerrariumArt.size.width.toInt();
final _h = TerrariumArt.size.height.toInt();
final _wave = TerrariumArt.hazeShimmer;

Future<Uint8List> _pixels(String name) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$name').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  return (await image.toByteData())!.buffer.asUint8List();
}

int _argb(Uint8List px, int i) =>
    (px[i + 3] << 24) | (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];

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

  group('the pipeline', () {
    test(
      'cuts only the far hills and sky, never the town or steeple',
      () async {
        final haze = await _pixels(TerrariumArt.hazeFile);
        final art = await artPixelsOf(TerrariumArt.artFile);
        // The hills' and sky's colors (`HAZE_COLORS`), never the town's.
        final allowed = {
          for (final c in [
            Palette.glow1, Palette.glow2, Palette.glow3, Palette.dusk4, //
            Palette.rose4, Palette.rose5, Palette.rose6, Palette.rose7,
            Palette.rose9,
          ])
            c.toARGB32(),
        };
        final steeple = TerrariumArt.townWindows.last;
        var count = 0;
        for (var i = 0; i < haze.length; i += 4) {
          if (haze[i + 3] == 0) continue;
          count++;
          final x = i ~/ 4 % _w, y = i ~/ 4 ~/ _w;
          final at = '($x, $y)';
          expect(haze[i + 3], 255, reason: at);
          expect(_argb(haze, i), _argb(art, i), reason: '$at is the art');
          expect(allowed, contains(_argb(haze, i)), reason: at);
          expect(y, inInclusiveRange(_wave.top, _wave.bottom - 1), reason: at);
          expect(
            HazeShimmer.panes.any(
              (p) => p.contains(ui.Offset(x + 0.5, y + 0.5)),
            ),
            isTrue,
            reason: at,
          );
          expect(
            (x + 0.5 - steeple.dx).abs() > 4 ||
                (y + 0.5 - steeple.dy).abs() > 9,
            isTrue,
            reason: '$at is on the steeple',
          );
        }
        expect(count, greaterThan(500));
      },
    );

    test('its rows match the pipeline\'s', () {
      final src = File('art/pipeline/build_background.py').readAsStringSync();
      expect(
        RegExp(
          r'^HAZE_ROWS = \((\d+), (\d+)\)',
          multiLine: true,
        ).firstMatch(src)!.groups([1, 2]),
        ['${_wave.top}', '${_wave.bottom}'],
      );
      expect(
        _wave.top,
        greaterThanOrEqualTo(TerrariumArt.cloudBands.last.bottom),
        reason: 'below the clouds',
      );
    });
  });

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

    testWithGame<TerrariumGame>(
      'lands only on hills and sky, in their own colors',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        final haze = await _pixels(TerrariumArt.hazeFile);
        final palette = {for (final c in Palette.all) c.toARGB32()};
        final scale = game.fit!.scale;
        var drawn = 0;
        for (final t in [1.0, 2.6, 4.1, 6.3]) {
          game.haze.time = t;
          final (px, s) = await _render(game.haze, scale);
          final w = _w * s;
          for (var i = 0; i < px.length; i += 4) {
            if (px[i + 3] == 0) continue;
            drawn++;
            final x = i ~/ 4 % w ~/ s, y = i ~/ 4 ~/ w ~/ s;
            final at = '($x, $y) at $t';
            expect(haze[(y * _w + x) * 4 + 3], 255, reason: '$at is the town');
            expect(px[i + 3], 255, reason: at);
            expect(palette, contains(_argb(px, i)), reason: at);
          }
        }
        expect(drawn, greaterThan(0));
      },
    );
  });
}
