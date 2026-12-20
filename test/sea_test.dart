import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/sea.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';

final _w = TerrariumArt.size.width.toInt();

Future<Uint8List> _pixels(String file) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$file').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  return (await image.toByteData())!.buffer.asUint8List();
}

bool _on(Uint8List rgba, ui.Offset p) =>
    rgba[(p.dy.toInt() * _w + p.dx.toInt()) * 4 + 3] > 0;

TerrariumGame _game() => TerrariumGame(random: math.Random(4));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the sea mask', () {
    test('is the open water, within its area and below the horizon', () async {
      final sea = await _pixels(TerrariumArt.seaFile);
      final area = TerrariumArt.sea.area;
      var count = 0;
      for (var i = 0; i < sea.length ~/ 4; i++) {
        if (sea[i * 4 + 3] == 0) continue;
        count++;
        final p = ui.Offset((i % _w).toDouble(), (i ~/ _w).toDouble());
        expect(area.contains(p), isTrue, reason: '$p');
        expect(p.dy, greaterThanOrEqualTo(TerrariumArt.sea.horizon));
      }
      expect(count, greaterThan(4000));
    });

    test('knows the shore: near the beach and far out at sea', () async {
      final cells = seaCellsOf(await _pixels(TerrariumArt.seaFile), _w);
      final shores = cells.map((c) => c.shore).toList();
      expect(shores.reduce(math.min), lessThanOrEqualTo(3));
      expect(shores.reduce(math.max), greaterThan(15));
      expect(
        cells.where((c) => c.shore >= TerrariumArt.sea.glintFrom),
        hasLength(greaterThan(500)),
      );
    });
  });

  group('a wave', () {
    test('rushes in, draws back and rests, never past its reach', () {
      final lap = ShoreLap(math.Random(1));
      final sea = TerrariumArt.sea;
      const x = 150.0;
      var most = 0.0;
      var rested = false;
      for (var t = 0.0; t < sea.lapEvery * 4; t += 0.05) {
        lap.update(0.05);
        final reach = lap.reachAt(x);
        most = math.max(most, reach);
        expect(reach, lessThanOrEqualTo(sea.lapReach.$2));
        if (lap.phaseAt(x) > sea.lapIn + sea.lapOut) {
          expect(reach, 0);
          rested = true;
        }
      }
      expect(most, greaterThanOrEqualTo(sea.lapReach.$1 - 0.1));
      expect(rested, isTrue);
    });

    test('rolls along the shore rather than lapping it all at once', () {
      final lap = ShoreLap(math.Random(1));
      final area = TerrariumArt.sea.area;
      var split = false;
      for (var t = 0.0; t < TerrariumArt.sea.lapEvery; t += 0.1) {
        lap.update(0.1);
        final left = lap.reachAt(area.left + 60) > 0;
        final right = lap.reachAt(area.right - 10) > 0;
        if (left != right) split = true;
      }
      expect(split, isTrue);
    });

    test('foams only the shore, its leading edge outermost', () {
      final lap = ShoreLap(math.Random(1))..update(TerrariumArt.sea.lapIn);
      final x = TerrariumArt.sea.area.left;
      final near = (at: ui.Offset(x, 80), shore: 1);
      final far = (at: ui.Offset(x, 80), shore: 30);
      expect(lap.foamAt(near).$1, isTrue);
      expect(lap.foamAt(far).$1, isFalse);
    });
  });

  group('a glint', () {
    test('twinkles up and back; only a sparkle flashes white', () {
      for (final sparkle in [false, true]) {
        final g = SeaGlint(at: ui.Offset.zero, life: 0.5, sparkle: sparkle);
        final stages = <int>[];
        while (!g.done) {
          stages.add(g.stage);
          g.update(0.01);
        }
        expect(stages.first, 1);
        expect(stages.last, 1);
        expect(stages.contains(3), sparkle);
        expect(g.stage, 0);
      }
    });
  });

  group('a sailboat', () {
    test('comes in from outside its lane and leaves it wholly', () {
      for (final rightward in [true, false]) {
        final boat = Sailboat(rightward: rightward, speed: 2);
        final lane = TerrariumArt.sea.boatLane;
        final start = boat.at.dx;
        expect(
          start + Sailboat.width <= lane.left || start >= lane.right,
          isTrue,
        );
        while (!boat.done) {
          boat.update(0.1);
          expect(boat.at.dx % TerrariumArt.coarse, 0);
        }
        final end = boat.at.dx;
        expect(
          end + Sailboat.width <= lane.left + 1 || end >= lane.right - 1,
          isTrue,
        );
      }
    });

    test('sails along the horizon, its sail over the sky', () {
      final lane = TerrariumArt.sea.boatLane;
      expect(lane.top, lessThan(TerrariumArt.sea.horizon));
      expect(lane.bottom, greaterThan(TerrariumArt.sea.horizon));
      expect(
        Sailboat.shape.length * TerrariumArt.coarse.toDouble(),
        lessThanOrEqualTo(lane.height),
      );
      expect(lane.right, TerrariumArt.windowPanes.first.right);
    });
  });

  group('the lighthouse lamp', () {
    test('is on the lighthouse', () async {
      final art = await _pixels(TerrariumArt.artFile);
      final sky = await _pixels(TerrariumArt.skyFile);
      final at = TerrariumArt.lamp.at;
      expect(_on(art, at), isTrue);
      expect(_on(sky, at), isFalse, reason: 'the tower, not the sky');
    });
  });

  group('the lighthouse beam at night', () {
    test('sweeps out one side, then the other, as its lens turns', () {
      final m = LighthouseLamp.middle;
      final turn = TerrariumArt.beam.turn;
      var left = 0, right = 0;
      for (var t = 0.0; t < turn; t += turn / 40) {
        final cells = LighthouseLamp.beamCells(t);
        final far = cells.where(
          (c) =>
              c.level != BeamLevel.sea &&
              (c.at.dx - m.dx).abs() > TerrariumArt.beam.reach / 3,
        );
        if (far.any((c) => c.at.dx < m.dx)) left++;
        if (far.any((c) => c.at.dx > m.dx)) right++;
      }
      expect(left, greaterThan(10), reason: 'out over the bay');
      expect(right, greaterThan(10), reason: 'out past the island');
    });

    test('flashes as a beam faces us, twice a turn, with its road on the '
        'sea', () {
      final turn = TerrariumArt.beam.turn;
      var flashes = 0, wasLit = false, lit = 0;
      const steps = 400;
      for (var k = 0; k < steps; k++) {
        final t = turn * k / steps;
        final on = LighthouseLamp.flareAt(t) > 0.5;
        if (on) lit++;
        if (on && !wasLit) flashes++;
        wasLit = on;
      }
      expect(flashes, inInclusiveRange(2, 3), reason: 'wrapping at the end');
      expect(lit, lessThan(steps / 4), reason: 'a flash, not a glow');
      final facing = LighthouseLamp.beamCells(0);
      expect(
        facing.where((c) => c.level == BeamLevel.sea),
        isNotEmpty,
        reason: 'its light glitters on the sea',
      );
      expect(
        facing.where((c) => c.level == BeamLevel.sea),
        everyElement(
          predicate<BeamCell>((c) => c.at.dy >= TerrariumArt.sea.horizon),
        ),
      );
    });

    test('is on whole coarse pixels, and only glows held still', () {
      for (final t in [0.0, 1.3, 2.9, 5.1]) {
        for (final c in LighthouseLamp.beamCells(t)) {
          expect(c.at.dx % TerrariumArt.coarse, 0);
          expect(c.at.dy % TerrariumArt.coarse, 0);
        }
      }
      final still = LighthouseLamp.beamCells(2.9, still: true);
      expect(still, isNotEmpty, reason: 'the lantern glows');
      for (final c in still) {
        expect((c.at - LighthouseLamp.middle).distance, lessThan(6));
      }
    });
  });

  group('the sea layer', () {
    testWithGame<TerrariumGame>(
      'draws over the art and under the clouds',
      _game,
      (game) async {
        await game.ready();
        expect(game.sea.priority, Depth.sea);
        expect(game.lamp.priority, Depth.sea);
        expect(Depth.sea, greaterThan(Depth.art));
        expect(Depth.sea, lessThan(Depth.clouds));
      },
    );

    testWithGame<TerrariumGame>(
      'twinkles glints out at sea and sends a boat every so often',
      _game,
      (game) async {
        await game.ready();
        final cells = {for (final c in game.sea.cells) c.at: c.shore};
        var boats = 0;
        var sailing = false;
        var lit = 0;
        var glinting = 0;
        var white = 0;
        for (var t = 0.0; t < 180; t += 0.05) {
          game.sea.update(0.05);
          game.lamp.update(0.05);
          if (game.lamp.stage > 0) lit++;
          final glints = game.sea.glints;
          expect(glints.length, lessThanOrEqualTo(TerrariumArt.sea.glintsMost));
          if (glints.isNotEmpty) glinting++;
          if (glints.any((g) => g.stage == 3)) white++;
          for (final g in glints) {
            expect(
              cells[g.at],
              greaterThanOrEqualTo(TerrariumArt.sea.glintFrom),
            );
          }
          final now = game.sea.boat != null;
          if (now && !sailing) boats++;
          sailing = now;
        }
        const frames = 180 / 0.05;
        expect(glinting, greaterThan(frames / 10), reason: 'it twinkles');
        expect(glinting, lessThan(frames / 2), reason: 'now and then');
        expect(white, greaterThan(0));
        expect(white, lessThan(frames / 50), reason: 'white only briefly');
        expect(boats, greaterThanOrEqualTo(1));
        expect(lit, greaterThan(0));
        expect(lit, lessThan(180 / 0.05 / 4), reason: 'a flash, not a glow');
      },
    );

    testWithGame<TerrariumGame>('holds still with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      game.reduceMotion = true;
      for (var t = 0.0; t < 120; t += 0.1) {
        game.sea.update(0.1);
        game.lamp.update(0.1);
      }
      expect(game.sea.boat, isNull);
      expect(game.sea.lap.time, 0);
      expect(game.lamp.time, 0);
    });
  });

  test('its colors are the palette\'s', () {
    final sea = Lighting.day.sea;
    for (final c in [
      sea.foam,
      sea.foamEdge,
      sea.glint,
      sea.glintDim,
      sea.glintPeak,
      sea.sail,
      sea.sailShade,
      sea.hull,
      sea.lamp,
      sea.lampRay,
    ]) {
      expect(Palette.all, contains(c));
    }
  });
}
