import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/cloud_layer.dart';
import 'package:little_critters/scene/terrarium_game.dart';

import 'art_helper.dart';

/// An asset's pixels, RGBA.
Future<Uint8List> pixelsOf(String name) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$name').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

final _w = TerrariumArt.size.width.toInt();
final _h = TerrariumArt.size.height.toInt();

int _argb(Uint8List px, int i) =>
    (px[i + 3] << 24) | (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];

final _palette = {for (final c in Palette.all) c.toARGB32()};

bool _inBands(int x, int y) => TerrariumArt.cloudBands.any(
  (b) =>
      [for (var i = 0; i < b.panes.length; i++) b.rect(i)]
          .any((r) => r.contains(ui.Offset(x + 0.5, y + 0.5))),
);

/// The cloud layer drawn on its own at one physical pixel per art pixel.
Future<Uint8List> render(CloudLayer layer) async {
  final recorder = ui.PictureRecorder();
  layer.render(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(_w, _h);
  picture.dispose();
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pipeline', () {
    test('writes the clouds and their sky the art\'s size', () async {
      for (final name in [TerrariumArt.cloudsFile, TerrariumArt.skyFile]) {
        final codec = await ui.instantiateImageCodec(
          File('assets/images/$name').readAsBytesSync(),
        );
        final image = (await codec.getNextFrame()).image;
        expect(image.width, _w, reason: name);
        expect(image.height, _h, reason: name);
      }
    });

    test('clouds are on the palette, solid, and only on the sky', () async {
      final clouds = await pixelsOf(TerrariumArt.cloudsFile);
      final sky = await pixelsOf(TerrariumArt.skyFile);
      var count = 0;
      for (var i = 0; i < clouds.length; i += 4) {
        if (clouds[i + 3] == 0) continue;
        count++;
        final at = '(${i ~/ 4 % _w}, ${i ~/ 4 ~/ _w})';
        expect(clouds[i + 3], 255, reason: at);
        expect(_palette, contains(_argb(clouds, i)), reason: at);
        expect(sky[i + 3], 255, reason: '$at is off the sky');
      }
      expect(count, greaterThan(1000), reason: 'the painting has clouds');
    });

    test('the sky the clouds cover is inside the bands\' panes', () async {
      final sky = await pixelsOf(TerrariumArt.skyFile);
      for (var y = 0; y < _h; y++) {
        for (var x = 0; x < _w; x++) {
          if (sky[(y * _w + x) * 4 + 3] == 0) continue;
          expect(_inBands(x, y), isTrue, reason: '($x, $y)');
        }
      }
    });

    test('the art\'s sky under the clouds is on the palette', () async {
      final art = await artPixelsOf(TerrariumArt.artFile);
      final sky = await pixelsOf(TerrariumArt.skyFile);
      for (var i = 0; i < sky.length; i += 4) {
        if (sky[i + 3] == 0) continue;
        expect(art[i + 3], 255);
        expect(_palette, contains(_argb(art, i)));
      }
    });

    test('the sky is unlit, so clouds drawn as painted match it', () async {
      // The light shader leaves a pixel as painted where its normal map's
      // response (blue) is 0: the panes, which glow on their own.
      final normal = await artPixelsOf(TerrariumArt.normalFile);
      final sky = await pixelsOf(TerrariumArt.skyFile);
      for (var i = 0; i < sky.length; i += 4) {
        if (sky[i + 3] == 0) continue;
        expect(normal[i + 2], 0, reason: '(${i ~/ 4 % _w}, ${i ~/ 4 ~/ _w})');
      }
    });
  });

  test('the panes and bands match the pipeline\'s', () {
    final src = File('art/pipeline/build_planter.py').readAsStringSync();
    String line(String name) =>
        RegExp('^$name = (.*)\$', multiLine: true).firstMatch(src)![1]!;
    // The window's one wide view.
    final view = TerrariumArt.windowPanes.single;
    expect(
      line('VIEW'),
      '(${view.left.toInt()}, ${view.top.toInt()}, ${view.right.toInt()}, ${view.bottom.toInt()})',
    );
    // One band across every pane, in the pipeline's cloud rows.
    expect(TerrariumArt.cloudBands, hasLength(1));
    final band = TerrariumArt.cloudBands.single;
    expect(band.panes, [
      for (var i = 0; i < TerrariumArt.windowPanes.length; i++) i,
    ]);
    expect(line('CLOUD_ROWS'), '(${band.top.toInt()}, ${band.bottom.toInt()})');
  });

  group('the bands', () {
    test('lie inside the window panes', () {
      for (final band in TerrariumArt.cloudBands) {
        for (var i = 0; i < band.panes.length; i++) {
          final pane = TerrariumArt.windowPanes[band.panes[i]];
          expect(pane.intersect(band.rect(i)), band.rect(i));
        }
      }
    });

    test('wrap after every pane\'s width', () {
      for (final band in TerrariumArt.cloudBands) {
        final widths = [
          for (var i = 0; i < band.panes.length; i++) band.rect(i).width,
        ];
        expect(band.period, widths.reduce((a, b) => a + b));
        expect(band.start(0), 0);
      }
    });

    test('drift plainly but calmly: a pixel or so a second', () {
      for (final band in TerrariumArt.cloudBands) {
        expect(band.speed, inInclusiveRange(0.8, 2));
      }
    });
  });

  group('the cloud layer', () {
    testWithGame<TerrariumGame>(
      'draws over the art and under everything on the ground',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        expect(game.clouds.priority, greaterThan(Depth.art));
        expect(game.clouds.priority, lessThan(Depth.ground));
        expect(game.clouds.parent, game.world);
      },
    );

    testWithGame<TerrariumGame>(
      'drifts by whole physical pixels and wraps round',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        final scale = game.fit!.scale;
        for (final band in TerrariumArt.cloudBands) {
          for (var t = 0.0; t < 2 * band.period / band.speed; t += 0.77) {
            game.clouds.time = t;
            final shift = game.clouds.shiftOf(band);
            expect(shift, inInclusiveRange(0, band.period));
            expect(shift, lessThan(band.period));
            final physical = shift * scale;
            expect(physical, closeTo(physical.roundToDouble(), 1e-9));
          }
          game.clouds.time = band.period / band.speed;
          expect(game.clouds.shiftOf(band), 0, reason: 'once round');
          game.clouds.time = 4 / band.speed;
          expect(game.clouds.shiftOf(band), closeTo(4, 1e-9));
        }
      },
    );

    testWithGame<TerrariumGame>(
      'drifts with time and holds still with Reduce Motion',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        game.clouds.time = 0;
        game.update(10);
        expect(game.clouds.time, closeTo(10, 1e-9));
        game.reduceMotion = true;
        final before = [
          for (final b in TerrariumArt.cloudBands) game.clouds.shiftOf(b),
        ];
        game.update(10);
        expect(game.clouds.time, closeTo(10, 1e-9));
        expect([
          for (final b in TerrariumArt.cloudBands) game.clouds.shiftOf(b),
        ], before);
      },
    );

    testWithGame<TerrariumGame>('starts as painted', TerrariumGame.new, (
      game,
    ) async {
      await game.ready();
      game.clouds.time = 0;
      final drawn = await render(game.clouds);
      final clouds = await pixelsOf(TerrariumArt.cloudsFile);
      for (var i = 0; i < clouds.length; i += 4) {
        expect(drawn[i + 3], clouds[i + 3]);
        if (clouds[i + 3] > 0) expect(_argb(drawn, i), _argb(clouds, i));
      }
    });

    testWithGame<TerrariumGame>(
      'stays on the sky and the palette as it drifts, losing none',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        final sky = await pixelsOf(TerrariumArt.skyFile);
        final clouds = await pixelsOf(TerrariumArt.cloudsFile);
        var painted = 0;
        for (var i = 3; i < clouds.length; i += 4) {
          if (clouds[i] > 0) painted++;
        }
        // Whole art pixels apart, so each lands on one art pixel here.
        final band = TerrariumArt.cloudBands.first;
        for (final steps in [3, 17, 40, 77, 101]) {
          game.clouds.time = steps / band.speed;
          final drawn = await render(game.clouds);
          var count = 0;
          for (var i = 0; i < drawn.length; i += 4) {
            if (drawn[i + 3] == 0) continue;
            count++;
            final at = '(${i ~/ 4 % _w}, ${i ~/ 4 ~/ _w}) at $steps';
            expect(sky[i + 3], 255, reason: '$at is off the sky');
            expect(drawn[i + 3], 255, reason: at);
            expect(_palette, contains(_argb(drawn, i)), reason: at);
          }
          // Only what drifts behind the frame's corners and the steeple
          // is hidden: the strip wraps, so none slides away for good.
          expect(count, greaterThan(painted * 0.85), reason: '$steps');
        }
      },
    );
  });
}
