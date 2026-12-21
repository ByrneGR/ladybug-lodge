import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/layers/teacup.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';

import 'content_helper.dart';

TerrariumGame _game() =>
    TerrariumGame(random: math.Random(4), plants: const [starterFern]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the candle\'s rows are all one width', () {
    for (final row in Teacup.candle) {
      expect(row.length, Teacup.candle.first.length);
    }
  });

  test('the cup sits on the sill, in the window\'s opening, on screen', () {
    final bottom = Teacup.at.dy + Teacup.size.height;
    // The sill's top is rows 151 to 154 of the art.
    expect(bottom, inInclusiveRange(153, 155));
    final pane = TerrariumArt.windowPanes.first;
    expect(Teacup.at.dx, greaterThanOrEqualTo(pane.left));
    expect(Teacup.at.dx, greaterThan(TerrariumArt.core.left));
    final candleRight =
        Teacup.candleAt.dx + Teacup.candle.first.length * Teacup.px;
    expect(
      Teacup.candleAt.dx,
      greaterThanOrEqualTo(Teacup.at.dx + Teacup.size.width),
      reason: 'the candle stands beside the cup',
    );
    expect(candleRight, lessThan(pane.right));
    expect(
      Teacup.candleAt.dy + Teacup.candle.length * Teacup.px,
      inInclusiveRange(153, 155),
    );
  });

  testWithGame<TerrariumGame>('steam rises off it every few seconds', _game, (
    game,
  ) async {
    await game.ready();
    final cup = game.teacup;
    expect(cup.wisps, isEmpty, reason: 'the jar opens still');
    for (var i = 0; i < 60; i++) {
      cup.update(0.1);
    }
    expect(cup.wisps, isNotEmpty);
    final w = cup.wisps.first;
    final pixels = cup.pixelsOf(w);
    expect(pixels, isNotEmpty);
    for (final (_, y) in pixels.keys) {
      expect(y * Teacup.px, lessThan(Teacup.mouth.dy + 1), reason: 'above');
    }
    // Each wisp goes in time.
    for (var i = 0; i < 100; i++) {
      cup.update(0.1);
    }
    expect(cup.wisps.every((w) => w.age < Teacup.life), isTrue);
  });

  testWithGame<TerrariumGame>('a gust leans the steam over', _game, (
    game,
  ) async {
    await game.ready();
    final cup = game.teacup;
    for (var i = 0; i < 20; i++) {
      cup.update(0.1);
    }
    final calm = cup.lean.abs();
    game.breeze.gust();
    var most = 0.0;
    for (var i = 0; i < 40; i++) {
      game.breeze.update(0.05);
      cup.update(0.05);
      most = math.max(most, cup.lean);
    }
    expect(most, greaterThan(calm + 3));
    expect(most, lessThanOrEqualTo(Teacup.leanMost + 1));
  });

  testWithGame<TerrariumGame>(
    'with Reduce Motion one wisp hangs still and the flame holds',
    _game,
    (game) async {
      await game.ready();
      game.reduceMotion = true;
      final cup = game.teacup;
      cup.update(0.1);
      final before = cup.pixelsOf(cup.wisps.single);
      game.breeze.gust();
      for (var i = 0; i < 30; i++) {
        game.breeze.update(0.1);
        cup.update(0.1);
      }
      expect(cup.wisps, hasLength(1));
      expect(cup.pixelsOf(cup.wisps.single), before);
      expect(cup.lean, 0);
      expect(cup.flame, (2, 1.0));
    },
  );

  testWithGame<TerrariumGame>('a candle burns by it at night only', _game, (
    game,
  ) async {
    await game.ready();
    final night = WindowDays.all.indexWhere((d) => d.candle);
    expect(WindowDays.all[night].name, 'night');
    expect(WindowDays.all.where((d) => d.candle), hasLength(1));
    game.windowDay = const DayShown(0, 0, 1);
    expect(game.teacup.candleShown, 0);
    game.windowDay = DayShown(0, night, 0.5);
    expect(game.teacup.candleShown, 0.5, reason: 'fades in with the day');
    game.windowDay = DayShown(night, night, 1);
    expect(game.teacup.candleShown, 1);
  });
}
