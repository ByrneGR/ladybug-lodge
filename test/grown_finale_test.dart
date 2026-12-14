import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/grown_finale.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/field_book.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final opened = DateTime.utc(2026, 12, 13, 9);

/// A plant growing all the way up has a finale of its own: it gathers
/// itself, bursts into its grown look, then its kind is crossed off.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fern = testContent.plant('fern');
  final grown = fern.stages.length - 1;

  late FakeClock clock;
  late List<String> moments;
  late List<(String, bool)> grownUp;

  TerrariumGame jar({
    int stage = 0,
    FieldBook book = FieldBook.empty,
    bool reduceMotion = false,
  }) {
    clock = FakeClock(opened);
    moments = [];
    grownUp = [];
    return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [
          Plant(
            'fern',
            plot: Garden.startingPlot,
            plantedAt: opened.subtract(const Duration(hours: 1)),
            stage: stage,
            growth: fern.growthTo(stage),
          ),
        ],
        now: clock.call,
        random: math.Random(3),
        book: book,
      )
      ..reduceMotion = reduceMotion
      ..onCrossedOff = ((page) => moments.add(page.id))
      ..onGrownUp = (name, {required firstTime}) =>
          grownUp.add((name, firstTime));
  }

  /// Waters the plant and winds the clock till it's really grown a stage,
  /// then steps the jar till it's drawn reaching the end of it.
  Future<void> waterAndWait(TerrariumGame game) async {
    final s = game.plantSprites.single;
    game.water(s);
    clock.wind(s.plant.dryIn(s.type, game.gardenTime)!);
    await game.grow();
    for (var i = 0; i < 400 && s.gliding && s.finaleTime == null; i++) {
      game.update(1 / 30);
    }
  }

  testWithGame<TerrariumGame>(
    'the last stage gathers, bursts, then crosses its kind off',
    () => jar(stage: grown - 1),
    (game) async {
      await game.ready();
      final s = game.plantSprites.single;
      await waterAndWait(game);
      expect(s.finaleTime, isNotNull, reason: 'it gathers itself');
      expect(s.stage, grown - 1, reason: 'not grown till it bursts');
      game.update(0);
      expect(game.world.children.whereType<GrownFinale>(), hasLength(1));
      expect(game.revealing, isTrue);

      for (var i = 0; i < 60 && s.stage < grown; i++) {
        game.update(1 / 30);
      }
      expect(s.stage, grown);
      expect(s.popping, isTrue, reason: 'it bursts into its grown look');
      expect(grownUp, [('Fern', true)]);
      expect(moments, isEmpty, reason: 'the book waits for the finale');

      for (var i = 0; i < 200 && s.finaleTime != null; i++) {
        game.update(1 / 30);
      }
      expect(moments, ['plant:fern']);
      expect(game.book!.has('plant:fern'), isTrue);
      game.update(0);
      expect(game.world.children.whereType<GrownFinale>(), isEmpty);
      expect(game.revealing, isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'a stage before the last just pops',
    () => jar(),
    (game) async {
      await game.ready();
      final s = game.plantSprites.single;
      await waterAndWait(game);
      for (var i = 0; i < 400 && s.stage < 1; i++) {
        game.update(1 / 30);
      }
      expect(s.stage, 1);
      expect(s.finaleTime, isNull);
      expect(grownUp, isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'with Reduce Motion it grows up at once',
    () => jar(stage: grown - 1, reduceMotion: true),
    (game) async {
      await game.ready();
      final s = game.plantSprites.single;
      await waterAndWait(game);
      game.update(1 / 30);
      expect(s.stage, grown);
      expect(s.finaleTime, isNull);
      expect(moments, ['plant:fern']);
    },
  );

  testWithGame<TerrariumGame>(
    'a kind already crossed off still has its finale, without the book',
    () => jar(
      stage: grown - 1,
      book: FieldBook.empty.crossOff('plant:fern', opened),
    ),
    (game) async {
      await game.ready();
      final s = game.plantSprites.single;
      await waterAndWait(game);
      expect(s.finaleTime, isNotNull);
      for (var i = 0; i < 200 && s.finaleTime != null; i++) {
        game.update(1 / 30);
      }
      expect(grownUp, [('Fern', false)]);
      expect(moments, isEmpty);
    },
  );

  test('the finale bursts after gathering and trembles only before', () {
    expect(Finale.trembleAt(0), 0);
    expect([
      for (var t = 0.3; t < Finale.burstAt; t += 0.05) Finale.trembleAt(t),
    ], containsAll([1, -1]));
    expect(Finale.trembleAt(Finale.burstAt + 0.1), 0);
    expect(Finale.pillarAt(Finale.burstAt + 0.08), closeTo(1, 0.01));
    expect(Finale.pillarAt(Finale.end), 0);
  });
}
