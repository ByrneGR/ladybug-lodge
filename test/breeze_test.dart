import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/breeze.dart';
import 'package:little_critters/scene/layers/light_beams.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/terrarium_game.dart';

import 'content_helper.dart';

TerrariumGame _game() =>
    TerrariumGame(random: math.Random(4), plants: const [starterFern]);

Future<Uint8List> _bytes(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

/// The art lit as the shader draws it, with the [breeze].
Future<Uint8List> _lit(TerrariumGame game, BreezeLight breeze) async {
  final lit = game.litArt;
  final shader = lit.program!.fragmentShader();
  final w = lit.albedo.width, h = lit.albedo.height;
  final size = ui.Size(w.toDouble(), h.toDouble());
  SceneLight.day.apply(
    shader,
    size: size,
    albedo: lit.index,
    normal: lit.normal,
    ramps: lit.ramps,
    occlusion: lit.occlusion,
    depth: lit.depth,
    beams: game.beamLights,
    breeze: breeze,
  );
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
      .drawRect(ui.Offset.zero & size, ui.Paint()..shader = shader);
  final image = recorder.endRecording().toImageSync(w, h);
  shader.dispose();
  return _bytes(image);
}

double _lum(Uint8List px, int i) =>
    0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the shader and Breeze work out the leaves and gusts alike', () {
    // The shader's numbers are Breeze's: a change to one is a change to
    // both.
    final source = File('shaders/light.frag').readAsStringSync();
    expect(source, contains('2.4 * sin(t * 1.5 + q.y * 0.045)'));
    expect(source, contains('1.0 * sin(t * 1.1 + q.x * 0.04)'));
    expect(source, contains('(s - 0.3) / 0.3 + 0.5'));
    expect(source, contains('p.x * 0.42 + p.y * 0.907'));
    expect(Breeze.leafEdge, 0.3);
    expect(Breeze.leafSoft, 0.3);
    expect(Breeze.direction, const ui.Offset(0.42, 0.907));
  });

  group('a gust', () {
    test('is strongest at its front and gone past its reach', () {
      const front = 400.0;
      final at = Breeze.direction * front;
      expect(Breeze.strengthAt(at, front), closeTo(1, 0.01));
      final past = Breeze.direction * (front + Breeze.gustReach + 1);
      expect(Breeze.strengthAt(past, front), 0);
      expect(Breeze.strengthAt(at, null), 0);
    });

    test('rustles only the moss, and only some of it', () {
      const front = 400.0;
      final (first, last) = Breeze.rustling;
      expect(Palette.all[first], Palette.ramps['turf']!.first);
      expect(Palette.all[last], Palette.ramps['turf']!.last);
      var rustled = 0, n = 0;
      for (var x = 0; x < 200; x++) {
        for (var y = 0; y < 200; y++) {
          // Points on the front's line, spread along it.
          final p =
              Breeze.direction * front +
              ui.Offset(-Breeze.direction.dy, Breeze.direction.dx) *
                  (x - 100.0) +
              ui.Offset(0, y / 100);
          n++;
          rustled += Breeze.rustleAt(p, first + 3, front).toInt();
          expect(Breeze.rustleAt(p, first - 1, front), 0, reason: 'not moss');
          expect(Breeze.rustleAt(p, last + 1, front), 0, reason: 'not moss');
        }
      }
      expect(rustled / n, closeTo(Breeze.rustleShare, 0.1));
    });

    testWithGame<TerrariumGame>(
      'rolls in now and then from the window, across the planter',
      _game,
      (game) async {
        await game.ready();
        final breeze = game.breeze;
        var gusts = 0;
        double? last;
        var firstAt = double.nan;
        for (var t = 0.0; t < 120; t += 0.05) {
          breeze.update(0.05);
          final f = breeze.front;
          if (f != null && last == null) {
            gusts++;
            if (gusts == 1) firstAt = t;
            expect(f, lessThan(Breeze.gustFrom + 10), reason: 'from the back');
          }
          if (f != null && last != null) {
            expect(f, greaterThan(last), reason: 'it rolls forward');
          }
          last = f;
        }
        expect(firstAt, inInclusiveRange(Breeze.firstGust.$1, 5.1));
        // A crossing takes about ten seconds, then six to fifteen still.
        expect(gusts, inInclusiveRange(5, 9));
      },
    );

    testWithGame<TerrariumGame>(
      'steps the moss under it a ramp step lighter, nowhere else',
      _game,
      (game) async {
        await game.ready();
        const front = 420.0;
        final still = await _lit(game, BreezeLight.still);
        final gust = await _lit(
          game,
          const BreezeLight(leafClock: 0, front: front),
        );
        final w = game.litArt.albedo.width;
        var changed = 0;
        for (var i = 0; i < still.length; i += 4) {
          if (still[i] == gust[i] &&
              still[i + 1] == gust[i + 1] &&
              still[i + 2] == gust[i + 2]) {
            continue;
          }
          changed++;
          final p = ui.Offset(i ~/ 4 % w + 0.5, i ~/ 4 ~/ w + 0.5);
          expect(
            (Breeze.along(p) - front).abs(),
            lessThan(Breeze.gustReach + 1),
            reason: 'only under the gust: $p',
          );
          expect(_lum(gust, i), greaterThan(_lum(still, i)), reason: '$p');
        }
        expect(changed, greaterThan(2000));
      },
    );

    testWithGame<TerrariumGame>('none blow with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      game.breeze.gust();
      game.reduceMotion = true;
      game.breeze.update(0.1);
      expect(game.breeze.front, isNull);
      final before = game.breeze.light;
      for (var i = 0; i < 600; i++) {
        game.breeze.update(0.1);
        expect(game.breeze.front, isNull);
      }
      expect(game.breeze.light, before, reason: 'the leaves hold still');
    });
  });

  group('the leaves', () {
    test('shade part of the window\'s light, in dapples', () {
      final lights = [
        for (final b in LightBeams.beams) BeamLight(b.x, b.halfWidth, 1),
      ];
      var lit = 0, shaded = 0;
      for (var y = 250; y < 430; y++) {
        for (var x = 0; x < 352; x++) {
          final p = ui.Offset(x + 0.5, y + 0.5);
          if (LightBeams.poolAt(p, lights) == 0) continue;
          lit++;
          shaded += Breeze.leafAt(p, 0).toInt();
        }
      }
      expect(shaded / lit, inInclusiveRange(0.15, 0.45));
    });

    test('sway a little from moment to moment, never drifting off', () {
      int differing(double a, double b) {
        var n = 0;
        for (var y = 260; y < 420; y++) {
          for (var x = 40; x < 330; x++) {
            final p = ui.Offset(x + 0.5, y + 0.5);
            if (Breeze.leafAt(p, a) != Breeze.leafAt(p, b)) n++;
          }
        }
        return n;
      }

      const area = 160 * 290;
      final step = differing(10, 10 + Breeze.leafTick);
      expect(step, greaterThan(0), reason: 'they move');
      expect(step / area, lessThan(0.06), reason: 'a little at a time');
    });
  });

  group('a plant', () {
    test('bends from its foot: none there, the most at its top', () {
      double at(double row) =>
          PlantSprite.leanOfRow(row: row, footRow: 32, lean: 1.6, scale: 3);
      expect(at(32), 0);
      expect(at(0), closeTo(1.6, 1 / 6));
      for (var r = 0.0; r < 32; r++) {
        expect(at(r), greaterThanOrEqualTo(at(r + 1)));
        expect((at(r) * 3) % 1, 0, reason: 'whole physical pixels');
      }
    });

    testWithGame<TerrariumGame>(
      'leans as a gust passes and settles back',
      _game,
      (game) async {
        await game.ready();
        final plant = game.plantSprites.first;
        game.breeze.gust();
        var most = 0.0;
        for (var t = 0.0; t < 14; t += 1 / 60) {
          game.breeze.update(1 / 60);
          plant.update(1 / 60);
          most = math.max(most, plant.lean);
          if (game.breeze.front == null) break;
        }
        expect(most, greaterThan(PlantSprite.leanMax * 0.6));
        expect(most, lessThan(PlantSprite.leanMax * 1.4));
        for (var t = 0.0; t < 4; t += 1 / 60) {
          plant.update(1 / 60);
        }
        // Back to the breeze's steady breath, no more.
        expect(
          plant.lean.abs(),
          lessThan(PlantSprite.leanMax * Breeze.breathMost + 0.05),
          reason: 'settled',
        );
      },
    );
  });
}
