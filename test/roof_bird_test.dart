import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/day_palettes.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/roof_bird.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';

final _t0 = DateTime(2026, 12, 1, 9);

TerrariumGame _on(int day) => TerrariumGame(
  now: () => _t0.add(const Duration(seconds: 60)),
  dayRun: DayRun(first: day, from: _t0),
);

const _night = 3;

/// Steps only the robin, [seconds] in frames of 1/30 s, calling [each]
/// after every one.
void _run(TerrariumGame game, double seconds, [void Function()? each]) {
  for (var t = 0.0; t < seconds; t += 1 / 30) {
    game.roofBird.update(1 / 30);
    each?.call();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('its poses are all one size, standing on its feet', () {
    final frames = TerrariumArt.robinFrames;
    final size = (frames['sit']!.first.length, frames['sit']!.length);
    const feet = TerrariumArt.robinFeet;
    for (final MapEntry(:key, :value) in frames.entries) {
      expect((value.first.length, value.length), size, reason: key);
      for (final row in value) {
        expect(row, matches(RegExp(r'^[.BbLRrWEK]+$')), reason: key);
      }
      if (const {'sit', 'blink', 'peck', 'flick'}.contains(key)) {
        expect(value[feet.dy.toInt()][feet.dx.toInt() - 1], 'K', reason: key);
      }
    }
  });

  test('its ridges are the near roofs\' tops, in the view', () async {
    final bytes = File('assets/images/terrarium.png').readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final px = (await image.toByteData())!.buffer.asUint8List();
    final w = image.width;
    for (final p in TerrariumArt.robin.perches) {
      expect(TerrariumArt.view.contains(ui.Offset(p.left - 4, p.row)), isTrue);
      expect(TerrariumArt.view.contains(ui.Offset(p.right + 4, p.row)), isTrue);
      for (var x = p.left; x <= p.right; x += 2) {
        final i = (p.row.toInt() * w + x.toInt()) * 4;
        final (r, b) = (px[i], px[i + 2]);
        expect(b, greaterThan(r + 12), reason: 'a roof tile at $x, ${p.row}');
      }
    }
  });

  test('each day it visits has it in its own colors, and never at night', () {
    expect(WindowDays.night.robin, isNull);
    for (final c in WindowDays.snow.robin!.all) {
      expect(SnowPalette.all, contains(c));
    }
    for (final c in WindowDays.rainbow.robin!.all) {
      expect(RainbowPalette.all, contains(c));
    }
    expect(WindowDays.midday.robin, RobinColors.midday);
  });

  test('it draws in front of the far birds and behind the room', () {
    expect(Depth.roofBird, greaterThan(Depth.birds));
    expect(Depth.roofBird, lessThan(Depth.roomCat));
    expect(Depth.roofBird, lessThan(Depth.sill));
  });

  testWithGame<TerrariumGame>(
    'flies in, lands on a ridge, potters about on it and flies off',
    () => _on(0),
    (game) async {
      await game.ready();
      final bird = game.roofBird;
      bird.visit();
      final robin = bird.robin!;
      final start = robin.feet;
      expect(TerrariumArt.view.contains(start), isFalse, reason: 'off-view');
      for (var i = 0; i < 300 && robin.doing == RobinDoing.arriving; i++) {
        game.roofBird.update(1 / 30);
      }
      expect(robin.doing, RobinDoing.perched);
      final perch = robin.perch;
      expect(robin.feet.dy, perch.row - 1);
      final xs = <double>{};
      final poses = <String>{};
      _run(game, robin.stay - 1, () {
        expect(robin.feet.dx, inInclusiveRange(perch.left, perch.right));
        expect(robin.feet.dy, perch.row - 1);
        xs.add(robin.feet.dx);
        poses.add(robin.pose);
      });
      expect(poses.length, greaterThan(1), reason: 'it does things');
      expect(bird.pixels, isNotEmpty);
      _run(game, 15);
      expect(bird.robin, isNull, reason: 'gone again');
      expect(bird.wait, greaterThan(0));
    },
  );

  group("with the window's days on", () {
    // Tests hold the window on its first day, a sunny one, unless asked.
    setUp(() => WindowDays.enabled = true);
    tearDown(() => WindowDays.enabled = false);

    testWithGame<TerrariumGame>(
      'never comes at night, nor with Reduce Motion',
      () => _on(_night),
      (game) async {
        await game.ready();
        // A frame sets the window's day.
        game.update(0);
        expect(WindowDays.all[game.windowDay.shown].robin, isNull);
        _run(game, 200);
        expect(game.roofBird.robin, isNull);
      },
    );
  });

  testWithGame<TerrariumGame>('stays away with Reduce Motion', () => _on(0), (
    game,
  ) async {
    await game.ready();
    game.roofBird.visit();
    game.reduceMotion = true;
    _run(game, 1);
    expect(game.roofBird.robin, isNull);
    expect(game.roofBird.pixels, isEmpty);
  });
}
