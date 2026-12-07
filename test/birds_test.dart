import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';

final _w = TerrariumArt.size.width.toInt();
final _h = TerrariumArt.size.height.toInt();

Future<Uint8List> _sky() async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/${TerrariumArt.skyFile}').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  return (await image.toByteData())!.buffer.asUint8List();
}

TerrariumGame _game() => TerrariumGame(random: math.Random(4));

/// Steps [game]'s birds (and its light, for the time of day) [seconds] in
/// frames of [dt], calling [each] after every one. Only the birds: the
/// whole scene relights as the beams drift, too slow for minutes of frames.
void _step(TerrariumGame game, double dt) {
  game.clock.update(dt);
  game.birds.update(dt);
}

void _run(
  TerrariumGame game,
  double seconds, {
  double dt = 0.05,
  void Function(double t)? each,
}) {
  for (var t = 0.0; t < seconds; t += dt) {
    _step(game, dt);
    each?.call(t);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a far bird', () {
    test('is two or three pixels in each of two frames', () {
      expect(TerrariumArt.birdFrames, hasLength(2));
      for (final frame in TerrariumArt.birdFrames) {
        final count = frame.join().split('').where((c) => c == '#').length;
        expect(count, inInclusiveRange(2, 3));
        final body = TerrariumArt.birdBody;
        expect(frame[body.dy.toInt()][body.dx.toInt()], '#');
      }
      expect(
        TerrariumArt.birdFrames.first,
        isNot(TerrariumArt.birdFrames.last),
      );
    });

    test('is a dusk or ink palette color at every time of day', () {
      final dark = [...Palette.ramps['dusk']!, ...Palette.ramps['ink']!];
      for (final time in TimeOfDay.values) {
        expect(dark, contains(Lighting.of(time).bird), reason: '$time');
      }
      // A change of time of day swaps it rather than mixing off-palette.
      for (var t = 0.0; t <= 1; t += 0.1) {
        final l = Lighting.lerp(Lighting.sunset, Lighting.night, t);
        expect([Lighting.sunset.bird, Lighting.night.bird], contains(l.bird));
      }
    });

    test('flies at sunset and sunrise, never at night', () {
      expect(Lighting.sunset.birdShare, 1);
      expect(Lighting.sunrise.birdShare, greaterThan(0));
      expect(Lighting.night.birdShare, 0);
    });

    test('flies across the window, in the clouds\' band', () {
      final sky = TerrariumArt.birds;
      expect(sky.area.left, TerrariumArt.windowPanes.first.left);
      expect(sky.area.right, TerrariumArt.windowPanes.last.right);
      final band = TerrariumArt.cloudBands.last;
      expect(sky.area.top, greaterThanOrEqualTo(band.top));
      expect(sky.area.bottom, lessThanOrEqualTo(band.bottom));
      expect(sky.every, (20, 60));
    });
  });

  group('the bird layer', () {
    testWithGame<TerrariumGame>(
      'draws over the clouds and under everything on the ground',
      _game,
      (game) async {
        await game.ready();
        expect(game.birds.priority, Depth.birds);
        expect(Depth.birds, greaterThan(Depth.clouds));
        expect(Depth.birds, lessThan(Depth.ground));
      },
    );

    testWithGame<TerrariumGame>(
      'sends a flight every 20 to 60 seconds, each crossing the window',
      _game,
      (game) async {
        await game.ready();
        final starts = <double>[];
        final ends = <double>[];
        var flying = false;
        _run(
          game,
          600,
          each: (t) {
            final now = game.birds.flight != null;
            if (now && !flying) {
              starts.add(t);
              final first = game.birds.flight!.birds.first.$1.dx;
              final sky = TerrariumArt.birds.area;
              expect(
                first < sky.left || first > sky.right,
                isTrue,
                reason: 'it comes in from behind the frame',
              );
            }
            if (!now && flying) ends.add(t);
            flying = now;
          },
        );
        expect(starts.length, greaterThanOrEqualTo(5));
        expect(starts.first, inInclusiveRange(20, 60.1));
        for (var i = 1; i < starts.length; i++) {
          expect(starts[i] - ends[i - 1], inInclusiveRange(19.9, 60.1));
        }
      },
    );

    testWithGame<TerrariumGame>(
      'keeps to whole pixels in its rows, flapping',
      _game,
      (game) async {
        await game.ready();
        final area = TerrariumArt.birds.area;
        final frames = <int>{};
        var seen = 0;
        _run(
          game,
          400,
          each: (_) {
            final flight = game.birds.flight;
            if (flight == null) return;
            for (final (_, frame) in flight.birds) {
              frames.add(frame);
            }
            for (final p in game.birds.pixels) {
              seen++;
              expect(p.dx, p.dx.roundToDouble());
              expect(p.dy, p.dy.roundToDouble());
              expect(p.dy, inInclusiveRange(area.top, area.bottom - 1));
            }
          },
        );
        expect(seen, greaterThan(0));
        expect(frames, {0, 1});
      },
    );

    testWithGame<TerrariumGame>(
      'is seen only through the glass, in its color',
      _game,
      (game) async {
        await game.ready();
        final sky = await _sky();
        var drawnAny = false;
        var checks = 0;
        for (var step = 0; step < 4000 && checks < 12; step++) {
          _step(game, 0.1);
          if (game.birds.pixels.isEmpty || step % 7 != 0) continue;
          checks++;
          final recorder = ui.PictureRecorder();
          game.birds.render(ui.Canvas(recorder));
          final picture = recorder.endRecording();
          final image = await picture.toImage(_w, _h);
          final px = (await image.toByteData())!.buffer.asUint8List();
          final color = game.lighting.bird;
          for (var i = 0; i < px.length; i += 4) {
            if (px[i + 3] == 0) continue;
            drawnAny = true;
            final at = '(${i ~/ 4 % _w}, ${i ~/ 4 ~/ _w})';
            expect(sky[i + 3], 255, reason: '$at is off the sky');
            expect(px[i + 3], 255, reason: at);
            expect(
              ui.Color.fromARGB(255, px[i], px[i + 1], px[i + 2]),
              color,
              reason: at,
            );
          }
        }
        expect(drawnAny, isTrue);
      },
    );

    testWithGame<TerrariumGame>('stays home at night', _game, (game) async {
      await game.ready();
      game.clock.change(TimeOfDay.night, seconds: 0);
      _run(game, 600, each: (_) => expect(game.birds.flight, isNull));
    });

    testWithGame<TerrariumGame>('none fly with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      _run(game, 200);
      for (var i = 0; game.birds.flight == null && i < 1000; i++) {
        _step(game, 0.1);
      }
      expect(game.birds.flight, isNotNull);
      game.reduceMotion = true;
      _step(game, 0.1);
      expect(game.birds.flight, isNull);
      expect(game.birds.pixels, isEmpty);
      _run(game, 600, each: (_) => expect(game.birds.flight, isNull));
    });
  });
}
