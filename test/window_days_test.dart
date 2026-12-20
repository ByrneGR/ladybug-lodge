import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/day_palettes.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/after_rain.dart';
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
/// shows [day] (and, given [after], comes after one that showed it).
DateTime _at(int day, double into, {int? after}) {
  for (var k = 0; ; k++) {
    final t = DateTime(
      2026,
      12,
      1 + k,
    ).add(Duration(milliseconds: (into * 1000).round()));
    final date = WindowDays.dateOf(t);
    if (WindowDays.indexOn(date) != day) continue;
    if (after == null || WindowDays.indexOn(date - 1) == after) return t;
  }
}

const _snow = 1;
const _rainbow = 2;
const _night = 3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => WindowDays.enabled = true);
  tearDown(() => WindowDays.enabled = false);

  group('the pipeline', () {
    final palettes = {
      'snow': SnowPalette.all,
      'rainbow': RainbowPalette.all,
      'night': NightPalette.all,
    };

    test(
      'writes each day\'s view whole over the opening, in its colors',
      () async {
        for (final MapEntry(key: day, value: all) in palettes.entries) {
          final colors = {for (final c in all) c.toARGB32()};
          final (px, w, h) = await _pixels('days/${day}_view.png');
          expect(w, TerrariumArt.view.width);
          expect(h, TerrariumArt.view.height);
          for (var i = 0; i < px.length; i += 4) {
            expect(px[i + 3], 255);
            expect(colors, contains(_argb(px, i)), reason: '$day ${i ~/ 4}');
          }
        }
      },
    );

    test('puts each day\'s clouds where the midday\'s are', () async {
      final (midday, _, _) = await _pixels(TerrariumArt.cloudsFile);
      for (final MapEntry(key: day, value: all) in palettes.entries) {
        final colors = {for (final c in all) c.toARGB32()};
        final (px, w, h) = await _pixels('days/${day}_clouds.png');
        expect(w, TerrariumArt.size.width);
        expect(h, TerrariumArt.size.height);
        for (var i = 0; i < px.length; i += 4) {
          expect(px[i + 3], midday[i + 3], reason: '$day ${i ~/ 4}');
          if (px[i + 3] > 0) expect(colors, contains(_argb(px, i)));
        }
      }
    });

    test('every day has its own view, and the midday is the art\'s', () {
      expect(WindowDays.all, hasLength(4));
      expect(WindowDays.all.first.viewFile, isNull);
      expect({for (final d in WindowDays.all) d.name}, hasLength(4));
      for (final d in WindowDays.all.skip(1)) {
        expect(palettes.keys, contains(d.name));
        expect(d.viewFile, 'days/${d.name}_view.png');
      }
    });

    test('the night is dark, its windows lit warm, under a moon', () async {
      final (px, w, h) = await _pixels('days/night_view.png');
      double lum(int i) =>
          px[i] * 0.299 + px[i + 1] * 0.587 + px[i + 2] * 0.114;
      var sum = 0.0, warm = 0, moon = 0;
      for (var i = 0; i < px.length; i += 4) {
        sum += lum(i);
        if (px[i] > 200 && px[i] > px[i + 2] + 60) warm++;
        if (lum(i) > 220) moon++;
      }
      expect(sum / (w * h), lessThan(70), reason: 'a night');
      expect(warm, greaterThan(40), reason: 'lit windows and the lantern');
      expect(moon, greaterThan(60), reason: 'the moon and bright stars');
    });

    test('what moves in the night view is in its colors, and its stars are '
        'in its sky', () {
      final sea = WindowDays.night.lighting.sea;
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
        NightPalette.star,
        NightPalette.starDim,
      ]) {
        expect(NightPalette.all, contains(c));
      }
      expect(NightPalette.stars, isNotEmpty);
      for (final s in NightPalette.stars) {
        expect(TerrariumArt.view.contains(s), isTrue, reason: '$s');
        expect(s.dy, lessThan(TerrariumArt.sea.horizon), reason: 'in the sky');
        expect(s.dx % TerrariumArt.coarse, 0, reason: 'whole coarse pixels');
        expect(s.dy % TerrariumArt.coarse, 0, reason: 'whole coarse pixels');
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

    test('the rainbow day\'s rainbow stands in its sky', () async {
      final (px, w, h) = await _pixels('days/rainbow_view.png');
      // Its red band, outside, and its green, a warm and a green tint over
      // the blue sky, high on its arc (above the hills).
      var warm = 0;
      var green = 0;
      final sky = 38 - TerrariumArt.view.top.toInt();
      for (var y = 0; y < sky; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          final (r, g, b) = (px[i], px[i + 1], px[i + 2]);
          if (r > b + 10 && r > g) warm++;
          if (g > b + 5) green++;
        }
      }
      expect(warm, greaterThan(40), reason: 'its red band');
      expect(green, greaterThan(40), reason: 'its green band');
      expect(px[2], greaterThan(px[0] + 60), reason: 'blue sky');
    });

    test('what moves in the rainbow view is in its colors', () {
      final day = WindowDays.rainbow;
      final sea = day.lighting.sea;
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
        day.lighting.bird,
        RainbowPalette.drop,
        RainbowPalette.dropShade,
        RainbowPalette.dropGlint,
        RainbowPalette.kite,
        RainbowPalette.kiteShade,
        RainbowPalette.kiteLight,
        RainbowPalette.kiteString,
        RainbowPalette.kiteTail,
      ]) {
        expect(RainbowPalette.all, contains(c));
      }
      expect(RainbowPalette.glints, isNotEmpty);
      expect(RainbowPalette.eaves, isNotEmpty);
      for (final s in RainbowPalette.glints) {
        expect(TerrariumArt.view.contains(s), isTrue, reason: '$s');
        expect(s.dx % TerrariumArt.coarse, 0, reason: 'whole coarse pixels');
      }
      for (var t = 0.0; t < 60; t += 0.5) {
        final k = AfterRain.kiteAt(t);
        expect(TerrariumArt.view.contains(k), isTrue, reason: 'kite at $t');
        expect(k.dy, lessThan(AfterRain.kiteHand.dy - 40), reason: 'up high');
      }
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
      final at = _at(_snow, WindowDays.fade / 2);
      final mid = WindowDays.at(at);
      final yesterday = WindowDays.indexOn(WindowDays.dateOf(at) - 1);
      expect((mid.from, mid.to), (yesterday, _snow));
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

    test('take turns, each day once a round', () {
      final n = WindowDays.all.length;
      final start = WindowDays.dateOf(DateTime(2026, 1, 1));
      final first = start - start % n;
      final seen = <String>{};
      for (var d = first; d < first + 100 * n; d += n) {
        final order = [for (var k = 0; k < n; k++) WindowDays.indexOn(d + k)];
        expect(order.toSet(), {
          for (var i = 0; i < n; i++) i,
        }, reason: 'round from day $d');
        seen.add(order.join());
      }
      expect(seen.length, greaterThan(2), reason: 'not the same order');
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
      () =>
          TerrariumGame(now: () => _at(_snow, WindowDays.fade * 0.4, after: 0)),
      (game) async {
        await game.ready();
        final level = game.windowDay.level;
        expect(level, inExclusiveRange(0, Dissolve.levels));
        final drawn = await _render(game, Depth.view);
        final (view, w, _) = await _pixels('days/snow_view.png');
        final from = WindowDays.all[game.windowDay.from].viewFile;
        final before = from == null ? null : (await _pixels(from)).$1;
        final view0 = TerrariumArt.view.topLeft;
        for (var i = 0; i < drawn.length; i += 4) {
          final x = (i ~/ 4) % w + view0.dx.toInt();
          final y = (i ~/ 4) ~/ w + view0.dy.toInt();
          final c = TerrariumArt.coarse;
          final on = Dissolve.covers((x / c).floor(), (y / c).floor(), level);
          final shows = on ? view : before;
          expect(drawn[i + 3], shows == null ? 0 : 255, reason: '($x, $y)');
          if (shows != null) expect(_argb(drawn, i), _argb(shows, i));
        }
      },
    );

    testWithGame<TerrariumGame>(
      'the night shows its view, twinkles its stars, sweeps a long beam and '
      'sends no birds',
      () => TerrariumGame(now: () => _at(_night, 60)),
      (game) async {
        await game.ready();
        expect(game.windowDay, const DayShown(_night, _night, 1));
        expect(game.lighting.sea.foam, NightPalette.foam);
        expect(game.lighting.scene, same(Lighting.day.scene), reason: 'room');
        final drawn = await _render(game, Depth.view);
        final (view, w, _) = await _pixels('days/night_view.png');
        // The view, but for the stars twinkling over it.
        var matching = 0;
        for (var i = 0; i < view.length; i += 4) {
          if (_argb(drawn, i) == _argb(view, i)) matching++;
        }
        expect(matching, greaterThan(view.length ~/ 4 - 200));
        expect(game.snowfall.falling, isFalse);
        final stars = game.stars;
        expect(stars.twinkling, isTrue);
        stars.twinkle();
        expect(stars.twinkles, isNotEmpty);
        for (var i = 0; i < 60; i++) {
          stars.update(1 / 30);
        }
        expect(game.lamp.rays, WindowDays.night.lampRays);
        expect(game.lamp.rays, greaterThan(WindowDays.midday.lampRays));
        for (var i = 0; i < 40; i++) {
          game.birds.update(1);
        }
        expect(game.birds.flight, isNull, reason: 'no birds at night');
        game.reduceMotion = true;
        expect(stars.twinkling, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'the rainbow day shows its view and colors',
      () => TerrariumGame(now: () => _at(_rainbow, 60)),
      (game) async {
        await game.ready();
        expect(game.windowDay, const DayShown(_rainbow, _rainbow, 1));
        expect(game.lighting.sea.foam, RainbowPalette.foam);
        expect(game.lighting.scene, same(Lighting.day.scene), reason: 'room');
        expect(game.snowfall.falling, isFalse);
        final drawn = await _render(game, Depth.view);
        final (view, _, _) = await _pixels('days/rainbow_view.png');
        expect(drawn, view);
      },
    );

    testWithGame<TerrariumGame>(
      'after the rain, drips fall off the eaves and the kite flies, and '
      'with Reduce Motion it all holds still',
      () => TerrariumGame(now: () => _at(_rainbow, 60)),
      (game) async {
        await game.ready();
        final rain = game.afterRain;
        expect(rain.amount, 1);
        expect(rain.showing, isTrue);
        rain.drip();
        final drip = rain.drips.last;
        for (var i = 0; i < 3 * 30; i++) {
          rain.update(1 / 30);
        }
        expect(rain.drips, isNot(contains(drip)), reason: 'it fell');
        expect(rain.glints, isNotEmpty);
        game.reduceMotion = true;
        expect(rain.showing, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'no drips or kite on the snow day',
      () => TerrariumGame(now: () => _at(_snow, 60)),
      (game) async {
        await game.ready();
        expect(game.afterRain.showing, isFalse);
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
