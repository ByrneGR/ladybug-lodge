import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/day_palettes.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/after_rain.dart';
import 'package:little_critters/scene/layers/sea.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/room_bulbs.dart';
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

final _t0 = DateTime(2026, 12, 1, 9);

/// A jar opened at [_t0] on [day], [into] seconds in.
TerrariumGame _on(int day, {double into = 60}) => TerrariumGame(
  now: () => _t0.add(Duration(milliseconds: (into * 1000).round())),
  dayRun: DayRun(first: day, from: _t0),
);

final _told = <String>[];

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
        sea.beam,
        sea.beamDim,
        sea.beamFaint,
        sea.beamSea,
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
    final every = WindowDays.every;
    DateTime after(Duration d, [double seconds = 0]) =>
        _t0.add(d).add(Duration(milliseconds: (seconds * 1000).round()));

    test('start on the run\'s first day and turn every ten minutes, '
        'dissolving into the next', () {
      final run = DayRun(first: _snow, from: _t0, seed: 5);
      expect(every, const Duration(minutes: 10));
      expect(WindowDays.at(_t0, run), const DayShown(_snow, _snow, 1));
      expect(
        WindowDays.at(after(every - const Duration(seconds: 1)), run).to,
        _snow,
        reason: 'all ten minutes',
      );
      final mid = WindowDays.at(after(every, WindowDays.fade / 2), run);
      expect((mid.from, mid.to), (_snow, run.dayOf(1)));
      expect(mid.share, closeTo(0.5, 1e-6));
      expect(
        WindowDays.at(after(every * 2, WindowDays.fade), run).to,
        run.dayOf(2),
      );
    });

    test('never show the same day twice running, each once a round', () {
      for (var seed = 0; seed < 40; seed++) {
        for (var first = 0; first < WindowDays.all.length; first++) {
          final run = DayRun(first: first, from: _t0, seed: seed);
          expect(run.dayOf(0), first);
          for (var k = 1; k < 60; k++) {
            expect(run.dayOf(k), isNot(run.dayOf(k - 1)), reason: '$seed $k');
          }
        }
      }
      final n = WindowDays.all.length;
      final seen = <String>{};
      for (var r = 0; r < 100; r++) {
        final order = [
          for (var k = 0; k < n; k++) WindowDays.indexOn(r * n + k),
        ];
        expect(order.toSet(), {for (var i = 0; i < n; i++) i});
        seen.add(order.join());
      }
      expect(seen.length, greaterThan(2), reason: 'not the same order');
    });

    test('with ten days, show each once a round, shuffled', () {
      for (var d = 10; d < 1000; d++) {
        expect(
          WindowDays.indexOn(d, count: 10),
          isNot(WindowDays.indexOn(d - 1, count: 10)),
          reason: 'turn $d',
        );
      }
      final round = [
        for (var d = 10; d < 20; d++) WindowDays.indexOn(d, count: 10),
      ];
      expect(round.toSet(), hasLength(10));
      final next = [
        for (var d = 20; d < 30; d++) WindowDays.indexOn(d, count: 10),
      ];
      expect(next, isNot(round), reason: 'shuffled');
    });

    test('open on a random day, never the one last shown', () {
      final firsts = <int>{};
      for (var s = 0; s < 200; s++) {
        final run = DayRun.start(_t0, last: _night, random: math.Random(s));
        expect(run.first, isNot(_night));
        firsts.add(run.first);
      }
      expect(firsts, {0, _snow, _rainbow});
    });

    test('cut at once with Reduce Motion', () {
      final run = DayRun(first: 0, from: _t0);
      expect(
        WindowDays.at(after(every, 1), run, cut: true),
        DayShown(run.dayOf(1), run.dayOf(1), 1),
      );
    });

    test('step on to the next day for the debug button, dissolving', () {
      final run = DayRun(first: 0, from: _t0);
      final t = after(const Duration(minutes: 3));
      final shifted = WindowDays.at(
        t.add(const Duration(seconds: 2)),
        run,
        shift: 1,
        shiftedAt: t,
      );
      expect((shifted.from, shifted.to), (0, 1));
      expect(shifted.share, closeTo(2 / WindowDays.fade, 1e-6));
      expect(
        WindowDays.at(
          t.add(const Duration(minutes: 1)),
          run,
          shift: 1,
          shiftedAt: t,
        ),
        const DayShown(1, 1, 1),
      );
    });

    test('stay the midday when off, as in tests', () {
      WindowDays.enabled = false;
      expect(
        WindowDays.at(_t0, DayRun(first: _snow, from: _t0)),
        const DayShown(0, 0, 1),
      );
    });

    test('turn part by part in the view\'s order, the two days between '
        'them', () async {
      final codec = await ui.instantiateImageCodec(
        File('assets/images/${Dissolve.file}').readAsBytesSync(),
      );
      final order = await Dissolve.of((await codec.getNextFrame()).image);
      final c = TerrariumArt.coarse;
      final view = TerrariumArt.view;
      expect(order.columns * c, view.width);
      expect(order.rows * c, greaterThanOrEqualTo(view.height));
      int at(num x, num y) => order.stepAt(x ~/ c, y ~/ c);
      // The sky turns from its top down, before the town and beach.
      expect(at(100, -18), lessThan(at(100, 40)));
      expect(at(100, 40), lessThan(at(100, 140)));
      // Each step turns about as many cells as any other, not all at once.
      final counts = List.filled(Dissolve.levels, 0);
      for (final s in order.steps) {
        counts[s]++;
      }
      expect(counts.reduce(math.max), lessThan(order.steps.length ~/ 20));
      // A cell fades over a while about its step, all the way by the end.
      final step = order.stepAt(30, 0);
      expect(Dissolve.shareOf(step, step), 0.5);
      expect(Dissolve.shareOf(step, step - Dissolve.blend ~/ 2), 0);
      expect(Dissolve.shareOf(step, step + Dissolve.blend ~/ 2), 1);
      expect(const DayShown(0, 1, 0).level, lessThan(-Dissolve.blend ~/ 2 + 1));
      expect(
        const DayShown(0, 1, 1 - 1e-9).level,
        greaterThanOrEqualTo(Dissolve.levels - 1 + Dissolve.blend ~/ 2),
      );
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
      () => _on(0),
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
      'opens on another day than it last showed, tells it, and picks '
      'another back from the background',
      () => TerrariumGame(
        now: () => _t0,
        random: math.Random(1),
        lastWindowDay: 'snow',
        onWindowDay: _told.add,
      ),
      (game) async {
        await game.ready();
        expect(game.windowDay.to, isNot(_snow));
        final first = game.windowDay.to;
        expect(_told.last, WindowDays.all[first].name);
        game.freshWindowDay();
        expect(game.windowDay.to, isNot(first));
        expect(game.windowDay.share, 1, reason: 'at once');
        expect(_told.last, WindowDays.all[game.windowDay.to].name);
      },
    );

    testWithGame<TerrariumGame>(
      'the snow day shows its view and colors',
      () => _on(_snow),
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
      'changes into the next day in its order, the front between them a '
      'soft fade',
      () => _on(0, into: WindowDays.every.inSeconds + WindowDays.fade * 0.4),
      (game) async {
        await game.ready();
        final level = game.windowDay.level;
        expect(game.windowDay.from, 0);
        expect(level, inExclusiveRange(0, Dissolve.levels));
        final drawn = await _render(game, Depth.view);
        final order = game.world.children
            .whereType<WindowView>()
            .first
            .dissolve;
        final to = WindowDays.all[game.windowDay.to].viewFile!;
        final (view, w, _) = await _pixels(to);
        final from = WindowDays.all[game.windowDay.from].viewFile;
        final before = from == null ? null : (await _pixels(from)).$1;
        final view0 = TerrariumArt.view.topLeft;
        var fading = 0;
        for (var i = 0; i < drawn.length; i += 4) {
          final x = (i ~/ 4) % w + view0.dx.toInt();
          final y = (i ~/ 4) ~/ w + view0.dy.toInt();
          final on = order.shownAt(x, y, level);
          if (on > 0 && on < 1) fading++;
          // The day going faded out under the day coming in.
          final alpha = before == null ? 255 * on : 255.0;
          expect(drawn[i + 3], closeTo(alpha, 3), reason: '($x, $y)');
          // (Premultiplied, as the bytes are.)
          for (var k = 0; k < 3; k++) {
            final want = before == null
                ? view[i + k] * on
                : before[i + k] * (1 - on) + view[i + k] * on;
            expect(drawn[i + k], closeTo(want, 3), reason: '($x, $y)');
          }
        }
        expect(fading, greaterThan(0), reason: 'a soft front');
      },
    );

    testWithGame<TerrariumGame>(
      'the night shows its view, twinkles its stars, sweeps a long beam and '
      'sends no birds',
      () => _on(_night),
      (game) async {
        await game.ready();
        expect(game.windowDay, const DayShown(_night, _night, 1));
        expect(game.lighting.sea.foam, NightPalette.foam);
        expect(
          game.lighting.scene,
          same(Lighting.night.scene),
          reason: 'the room is moonlit',
        );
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
        expect(game.lamp.sweeping, isTrue, reason: 'its beam sweeps');
        expect(WindowDays.midday.beam, isFalse, reason: 'by day it flashes');
        for (var i = 0; i < 40; i++) {
          game.birds.update(1);
        }
        expect(game.birds.flight, isNull, reason: 'no birds at night');
        game.reduceMotion = true;
        expect(stars.twinkling, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'the night\'s beam stays inside the window, even swung past the art',
      () => _on(_night),
      (game) async {
        await game.ready();
        final lamp = game.lamp;
        final art = TerrariumArt.size.width;
        // A moment its beam reaches past the art's right side.
        lamp.time = [for (var t = 0.0; t < TerrariumArt.beam.turn; t += 0.05) t]
            .firstWhere(
              (t) => LighthouseLamp.beamCells(t).any((c) => c.at.dx >= art),
            );
        final view = TerrariumArt.view;
        final wide = ui.Rect.fromLTRB(0, view.top, art + 64, view.bottom);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..translate(-wide.left, -wide.top);
        lamp.render(canvas);
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          wide.width.toInt(),
          wide.height.toInt(),
        );
        final px = (await image.toByteData())!.buffer.asUint8List();
        final w = image.width;
        var inside = 0, outside = 0;
        for (var i = 0; i < px.length; i += 4) {
          if (px[i + 3] == 0) continue;
          final x = (i ~/ 4) % w + wide.left;
          if (x >= view.right) {
            outside++;
          } else {
            inside++;
          }
        }
        image.dispose();
        picture.dispose();
        expect(inside, greaterThan(0), reason: 'it shows in the window');
        expect(outside, 0, reason: 'none of it on the wall');
      },
    );

    testWithGame<TerrariumGame>(
      'the room\'s light eases into night with the view, a step at a time',
      () => _on(_night),
      (game) async {
        await game.ready();
        game.windowDay = const DayShown(0, _night, 0);
        expect(game.lighting.scene, same(Lighting.day.scene));
        game.windowDay = const DayShown(0, _night, 0.5);
        final half = game.lighting;
        expect(half.scene, isNot(same(Lighting.day.scene)));
        expect(
          half.scene.ambient.$2,
          inExclusiveRange(
            Lighting.night.scene.ambient.$2,
            Lighting.day.scene.ambient.$2,
          ),
        );
        expect(half.grade.exposure, inExclusiveRange(0.92, 1));
        expect(half.sea.foam, NightPalette.foam, reason: 'view swaps halfway');
        game.windowDay = const DayShown(0, _night, 0.501);
        expect(game.lighting, same(half), reason: 'relit only as it steps');
        game.windowDay = const DayShown(0, _night, 1);
        expect(game.lighting.scene, same(Lighting.night.scene));
        game.windowDay = const DayShown(_snow, _rainbow, 0.5);
        expect(game.lighting.scene, same(Lighting.day.scene), reason: 'day');
      },
    );

    var now = _t0;
    testWithGame<TerrariumGame>(
      'the bulbs take a new mood each night, holding it till morning',
      () => TerrariumGame(
        now: () => now,
        dayRun: DayRun(first: _night, from: _t0),
      ),
      (game) async {
        await game.ready();
        final moods = <RoomBulbs>[];
        var wasNight = false;
        // A few hours, stepping finely enough to see each dissolve.
        for (var i = 0; i < 6 * 60 * 2; i++) {
          now = _t0.add(Duration(seconds: 30 * i + 5));
          game.update(1 / 60);
          final shown = game.windowDay;
          final night = shown.from == _night || shown.to == _night;
          if (night && !wasNight) {
            if (moods.isNotEmpty) expect(game.bulbs, isNot(moods.last));
            moods.add(game.bulbs);
          }
          if (night) expect(game.bulbs, moods.last, reason: 'holds');
          if (shown.from == _night && shown.to == _night) {
            expect(game.lighting.bulb, game.bulbs.glow);
          } else if (!night) {
            expect(game.lighting.bulbStrength, 0, reason: 'off by day');
          }
          wasNight = night;
        }
        expect(moods.length, greaterThan(4));
        expect(moods.toSet().length, greaterThan(2));
      },
    );

    testWithGame<TerrariumGame>(
      'the rainbow day shows its view and colors',
      () => _on(_rainbow),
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
      () => _on(_rainbow),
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
      () => _on(_snow),
      (game) async {
        await game.ready();
        expect(game.afterRain.showing, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'snow falls on a snowy day, slides off eaves, and stops with Reduce '
      'Motion',
      () => _on(_snow),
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
