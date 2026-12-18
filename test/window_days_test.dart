import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/day_palettes.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';

Future<(Uint8List, int, int)> _pixels(String name) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$name').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  final size = (bytes, image.width, image.height);
  image.dispose();
  return size;
}

int _argb(Uint8List px, int i) =>
    (px[i + 3] << 24) | (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];

/// The world's components at [depth] drawn alone, one physical pixel per art
/// pixel, over the window's view.
Future<Uint8List> _render(TerrariumGame game, int depth) async {
  final view = TerrariumArt.view;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(-view.left, -view.top);
  for (final c in game.world.children.where((c) => c.priority == depth)) {
    c.render(canvas);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(view.width.toInt(), view.height.toInt());
  picture.dispose();
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return bytes;
}

/// A time [into] seconds into a day that shows [day].
DateTime _at(int day, double into) {
  const n = 1000000;
  final period = n * WindowDays.all.length + day;
  return DateTime.fromMillisecondsSinceEpoch(
    ((period * WindowDays.length + into) * 1000).round(),
    isUtc: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => WindowDays.enabled = true);
  tearDown(() => WindowDays.enabled = false);

  group('the pipeline', () {
    test(
      'writes each day\'s view whole over the opening, in its colors',
      () async {
        final colors = {for (final c in DuskPalette.all) c.toARGB32()};
        final (px, w, h) = await _pixels('days/dusk_view.png');
        expect(w, TerrariumArt.view.width);
        expect(h, TerrariumArt.view.height);
        for (var i = 0; i < px.length; i += 4) {
          expect(px[i + 3], 255);
          expect(colors, contains(_argb(px, i)), reason: 'pixel ${i ~/ 4}');
        }
      },
    );

    test('puts each day\'s clouds where the midday\'s are', () async {
      final colors = {for (final c in DuskPalette.all) c.toARGB32()};
      final (dusk, w, h) = await _pixels('days/dusk_clouds.png');
      final (midday, _, _) = await _pixels(TerrariumArt.cloudsFile);
      expect(w, TerrariumArt.size.width);
      expect(h, TerrariumArt.size.height);
      for (var i = 0; i < dusk.length; i += 4) {
        expect(dusk[i + 3], midday[i + 3], reason: 'pixel ${i ~/ 4}');
        if (dusk[i + 3] > 0) expect(colors, contains(_argb(dusk, i)));
      }
    });

    test('dusk glows warm low down, over a darker, backlit town', () async {
      final (px, w, h) = await _pixels('days/dusk_view.png');
      // The rows' average (red, green, blue), from column [from] on.
      List<double> mean(int y0, int y1, [int from = 0]) {
        final sum = [0.0, 0.0, 0.0];
        var n = 0;
        for (var y = y0; y < y1; y++) {
          for (var x = from; x < w; x++) {
            final i = (y * w + x) * 4;
            for (var k = 0; k < 3; k++) {
              sum[k] += px[i + k];
            }
            n++;
          }
        }
        return [for (final s in sum) s / n];
      }

      double lum(List<double> c) => c[0] * 0.299 + c[1] * 0.587 + c[2] * 0.114;
      final horizon = (TerrariumArt.sea.horizon - TerrariumArt.view.top)
          .round();
      final overhead = mean(0, 10);
      final low = mean(horizon - 6, horizon, w * 2 ~/ 3);
      final town = mean(h - 40, h);
      expect(overhead[2], greaterThan(overhead[0]), reason: 'blue overhead');
      expect(low[0], greaterThan(low[2]), reason: 'warm at the horizon');
      expect(lum(town), lessThan(lum(low) * 0.6), reason: 'backlit town');
    });

    test('what moves in the dusk view is in its colors', () {
      final sea = WindowDays.dusk.lighting.sea;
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
        WindowDays.dusk.lighting.bird,
      ]) {
        expect(DuskPalette.all, contains(c));
      }
    });
  });

  group('the days', () {
    test('take turns, each dissolving into the next', () {
      expect(WindowDays.at(_at(0, 60)), const DayShown(0, 0, 1));
      expect(WindowDays.at(_at(1, 60)), const DayShown(1, 1, 1));
      final mid = WindowDays.at(_at(1, WindowDays.fade / 2));
      expect((mid.from, mid.to), (0, 1));
      expect(mid.share, closeTo(0.5, 1e-6));
      expect(WindowDays.at(_at(0, 1)).from, 1, reason: 'back round');
    });

    test('cut at once with Reduce Motion', () {
      expect(WindowDays.at(_at(1, 1), cut: true), const DayShown(1, 1, 1));
    });

    test('an hour on is another day (the debug clock turns it)', () {
      final t = _at(0, 60);
      expect(
        WindowDays.at(t.add(const Duration(hours: 1))).to,
        isNot(WindowDays.at(t).to),
      );
    });

    test('stay the midday when off, as in tests', () {
      WindowDays.enabled = false;
      expect(WindowDays.at(_at(1, 60)), const DayShown(0, 0, 1));
    });

    test('dissolve a step of cells at a time, the two days between them', () {
      for (var level = 0; level <= Dissolve.levels; level++) {
        var covered = 0;
        for (var y = 0; y < Dissolve.side; y++) {
          for (var x = 0; x < Dissolve.side; x++) {
            if (Dissolve.covers(x, y, level)) covered++;
          }
        }
        expect(
          covered,
          level * Dissolve.side * Dissolve.side ~/ Dissolve.levels,
        );
      }
      final parts = const DayShown(0, 1, 0.5).parts;
      expect(parts, hasLength(2));
      expect(parts.first.$2!.covered, isFalse);
      expect(parts.last.$2!.covered, isTrue);
      expect(const DayShown(1, 1, 1).parts, [(1, null)]);
    });
  });

  group('in the jar', () {
    testWithGame<TerrariumGame>(
      'the midday shows the art\'s own view',
      () => TerrariumGame(now: () => _at(0, 60)),
      (game) async {
        await game.ready();
        expect(game.windowDay.to, 0);
        expect(game.lighting.sea, same(Lighting.day.sea));
        final drawn = await _render(game, Depth.view);
        for (var i = 3; i < drawn.length; i += 4) {
          expect(drawn[i], 0);
        }
      },
    );

    testWithGame<TerrariumGame>(
      'dusk shows its view and colors',
      () => TerrariumGame(now: () => _at(1, 60)),
      (game) async {
        await game.ready();
        expect(game.windowDay, const DayShown(1, 1, 1));
        expect(game.lighting.sea.foam, DuskPalette.foam);
        expect(game.lighting.bird, DuskPalette.bird);
        expect(game.lighting.scene, same(Lighting.day.scene), reason: 'room');
        final drawn = await _render(game, Depth.view);
        final (view, _, _) = await _pixels('days/dusk_view.png');
        expect(drawn, view);
      },
    );

    testWithGame<TerrariumGame>(
      'dissolves into dusk a coarse pixel at a time',
      () => TerrariumGame(now: () => _at(1, WindowDays.fade * 0.4)),
      (game) async {
        await game.ready();
        final level = game.windowDay.level;
        expect(level, inExclusiveRange(0, Dissolve.levels));
        final drawn = await _render(game, Depth.view);
        final (view, w, _) = await _pixels('days/dusk_view.png');
        final view0 = TerrariumArt.view.topLeft;
        for (var i = 0; i < drawn.length; i += 4) {
          final x = (i ~/ 4) % w + view0.dx.toInt();
          final y = (i ~/ 4) ~/ w + view0.dy.toInt();
          final c = TerrariumArt.coarse;
          final on = Dissolve.covers((x / c).floor(), (y / c).floor(), level);
          expect(drawn[i + 3], on ? 255 : 0, reason: '($x, $y)');
          if (on) expect(_argb(drawn, i), _argb(view, i));
        }
      },
    );
  });
}
