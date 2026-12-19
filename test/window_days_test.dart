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

/// A time [into] seconds after the local midnight of a calendar day that
/// shows [day].
DateTime _at(int day, double into) {
  for (var k = 0; ; k++) {
    final t = DateTime(
      2026,
      12,
      1 + k,
    ).add(Duration(milliseconds: (into * 1000).round()));
    if (WindowDays.indexOn(WindowDays.dateOf(t)) == day) return t;
  }
}

const _snow = 1;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => WindowDays.enabled = true);
  tearDown(() => WindowDays.enabled = false);

  group('the pipeline', () {
    test(
      'writes each day\'s view whole over the opening, in its colors',
      () async {
        final colors = {for (final c in SnowPalette.all) c.toARGB32()};
        final (px, w, h) = await _pixels('days/snow_view.png');
        expect(w, TerrariumArt.view.width);
        expect(h, TerrariumArt.view.height);
        for (var i = 0; i < px.length; i += 4) {
          expect(px[i + 3], 255);
          expect(colors, contains(_argb(px, i)), reason: 'pixel ${i ~/ 4}');
        }
      },
    );

    test('puts each day\'s clouds where the midday\'s are', () async {
      final colors = {for (final c in SnowPalette.all) c.toARGB32()};
      final (snow, w, h) = await _pixels('days/snow_clouds.png');
      final (midday, _, _) = await _pixels(TerrariumArt.cloudsFile);
      expect(w, TerrariumArt.size.width);
      expect(h, TerrariumArt.size.height);
      for (var i = 0; i < snow.length; i += 4) {
        expect(snow[i + 3], midday[i + 3], reason: 'pixel ${i ~/ 4}');
        if (snow[i + 3] > 0) expect(colors, contains(_argb(snow, i)));
      }
    });

    test('snow lies white on the town under a clear blue sky', () async {
      final (px, w, h) = await _pixels('days/snow_view.png');
      // The rows' average (red, green, blue).
      List<double> mean(int y0, int y1) {
        final sum = [0.0, 0.0, 0.0];
        var n = 0;
        for (var y = y0; y < y1; y++) {
          for (var x = 0; x < w; x++) {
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
      final overhead = mean(0, 10);
      final town = mean(h - 50, h);
      expect(overhead[2], greaterThan(overhead[0] + 60), reason: 'blue sky');
      expect(town[2], greaterThanOrEqualTo(town[0]), reason: 'cold light');
      expect(lum(town), greaterThan(140), reason: 'a snowy town');
    });

    test('what moves in the snow view is in its colors', () {
      final sea = WindowDays.snow.lighting.sea;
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
        WindowDays.snow.lighting.bird,
        SnowPalette.flake,
        SnowPalette.flakeShade,
        SnowPalette.flakeFar,
        SnowPalette.sparkle,
        SnowPalette.sparkleDim,
      ]) {
        expect(SnowPalette.all, contains(c));
      }
    });

    test('its snow sparkles on roofs and slides off eaves in the view', () {
      expect(SnowPalette.sparkles, isNotEmpty);
      expect(SnowPalette.eaves, isNotEmpty);
      for (final s in SnowPalette.sparkles) {
        expect(TerrariumArt.view.contains(s), isTrue, reason: '$s');
        expect(s.dx % TerrariumArt.coarse, 0, reason: 'whole coarse pixels');
        expect(s.dy % TerrariumArt.coarse, 0, reason: 'whole coarse pixels');
      }
      for (final e in SnowPalette.eaves) {
        expect(e.right, greaterThan(e.left));
        final at = ui.Offset(e.left.toDouble(), e.row.toDouble());
        expect(TerrariumArt.view.contains(at), isTrue, reason: '$e');
      }
    });
  });

  group('the days', () {
    test('turn at local midnight, dissolving into the next', () {
      expect(WindowDays.at(_at(0, 60)), const DayShown(0, 0, 1));
      expect(WindowDays.at(_at(_snow, 60)), const DayShown(1, 1, 1));
      final mid = WindowDays.at(_at(_snow, WindowDays.fade / 2));
      expect((mid.from, mid.to), (0, 1));
      expect(mid.share, closeTo(0.5, 1e-6));
      expect(
        WindowDays.at(_at(_snow, 60).add(const Duration(hours: 5))).to,
        _snow,
        reason: 'all day long',
      );
    });

    test('never show the same day twice running', () {
      final start = WindowDays.dateOf(DateTime(2026, 1, 1));
      for (var d = start; d < start + 400; d++) {
        expect(
          WindowDays.indexOn(d),
          isNot(WindowDays.indexOn(d - 1)),
          reason: 'day $d',
        );
      }
    });

    test('with ten days, show each once a round, shuffled', () {
      final start = WindowDays.dateOf(DateTime(2026, 1, 1));
      final first = start - start % 10;
      for (var d = first; d < first + 1000; d++) {
        expect(
          WindowDays.indexOn(d, count: 10),
          isNot(WindowDays.indexOn(d - 1, count: 10)),
          reason: 'day $d',
        );
      }
      final round = {
        for (var d = first; d < first + 10; d++)
          WindowDays.indexOn(d, count: 10),
      };
      expect(round, hasLength(10));
      final next = [
        for (var d = first + 10; d < first + 20; d++)
          WindowDays.indexOn(d, count: 10),
      ];
      expect(next, isNot([for (final d in round) d]), reason: 'shuffled');
    });

    test('cut at once with Reduce Motion', () {
      expect(WindowDays.at(_at(_snow, 1), cut: true), const DayShown(1, 1, 1));
    });

    test('step on to the next day for the debug button, dissolving', () {
      final t = _at(0, 600);
      final shifted = WindowDays.at(
        t.add(const Duration(seconds: 2)),
        shift: 1,
        shiftedAt: t,
      );
      expect((shifted.from, shifted.to), (0, 1));
      expect(shifted.share, closeTo(2 / WindowDays.fade, 1e-6));
      expect(
        WindowDays.at(
          t.add(const Duration(minutes: 1)),
          shift: 1,
          shiftedAt: t,
        ),
        const DayShown(1, 1, 1),
      );
    });

    test('stay the midday when off, as in tests', () {
      WindowDays.enabled = false;
      expect(WindowDays.at(_at(_snow, 60)), const DayShown(0, 0, 1));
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
      expect(const DayShown(0, 1, 0.25).showing(1), 0.25);
      expect(const DayShown(0, 1, 0.25).showing(0), 0.75);
    });
  });

  group('in the jar', () {
    testWithGame<TerrariumGame>(
      'the midday shows the art\'s own view, and no snow',
      () => TerrariumGame(now: () => _at(0, 60)),
      (game) async {
        await game.ready();
        expect(game.windowDay.to, 0);
        expect(game.lighting.sea, same(Lighting.day.sea));
        expect(game.snowfall.falling, isFalse);
        final drawn = await _render(game, Depth.view);
        for (var i = 3; i < drawn.length; i += 4) {
          expect(drawn[i], 0);
        }
      },
    );

    testWithGame<TerrariumGame>(
      'the snow day shows its view and colors',
      () => TerrariumGame(now: () => _at(_snow, 60)),
      (game) async {
        await game.ready();
        expect(game.windowDay, const DayShown(1, 1, 1));
        expect(game.lighting.sea.foam, SnowPalette.foam);
        expect(game.lighting.bird, SnowPalette.bird);
        expect(game.lighting.scene, same(Lighting.day.scene), reason: 'room');
        final drawn = await _render(game, Depth.view);
        final (view, _, _) = await _pixels('days/snow_view.png');
        expect(drawn, view);
      },
    );

    testWithGame<TerrariumGame>(
      'dissolves into the snow day a coarse pixel at a time',
      () => TerrariumGame(now: () => _at(_snow, WindowDays.fade * 0.4)),
      (game) async {
        await game.ready();
        final level = game.windowDay.level;
        expect(level, inExclusiveRange(0, Dissolve.levels));
        final drawn = await _render(game, Depth.view);
        final (view, w, _) = await _pixels('days/snow_view.png');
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

    testWithGame<TerrariumGame>(
      'snow falls on a snowy day, slides off eaves, and stops with Reduce '
      'Motion',
      () => TerrariumGame(now: () => _at(_snow, 60)),
      (game) async {
        await game.ready();
        final snow = game.snowfall;
        expect(snow.amount, 1);
        expect(snow.falling, isTrue);
        final before = [for (final f in snow.flakes) f.y];
        snow.update(0.5);
        expect([
          for (final (i, f) in snow.flakes.indexed)
            if (f.y > before[i]) f,
        ], isNotEmpty);
        for (final f in snow.flakes) {
          expect(f.y, lessThanOrEqualTo(TerrariumArt.view.bottom + 6));
        }
        snow.slide();
        expect(snow.clumps, isNotEmpty);
        for (var i = 0; i < 30; i++) {
          snow.update(1 / 30);
        }
        expect(snow.clumps, isEmpty, reason: 'it breaks up as it falls');
        game.reduceMotion = true;
        expect(snow.falling, isFalse);
      },
    );
  });
}
