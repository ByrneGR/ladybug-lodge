import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/sprout_burst.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

PlantType get mushroom => testContent.plant('mushroom');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('growth frames', () {
    test('the mushroom is drawn in frames between its stages', () {
      final m = mushroom;
      expect(m.growFrames, 16);
      final looks = m.looks;
      expect(looks, hasLength(m.lookCount));
      // Stages and bitten looks keep their cells.
      expect(m.lookOf(1), 1);
      expect(m.lookOf(m.stages.length - 1, const Bitten(1, 0)), isNot(0));
      // Then each stage but the last, frame by frame.
      for (var stage = 0; stage < m.stages.length - 1; stage++) {
        for (var frame = 1; frame < m.growFrames; frame++) {
          final look = looks[m.lookOf(stage, Bitten.none, frame)];
          expect(
            look.sprite,
            '${m.stages[stage].sprite.split('.').first}_g$frame.png',
          );
          expect(File('assets/images/${look.sprite}').existsSync(), isTrue);
          expect(File('assets/images/${look.normal}').existsSync(), isTrue);
        }
      }
      // The last stage has none.
      expect(m.lookOf(m.stages.length - 1, Bitten.none, 3), 3);
    });

    for (final id in ['fern', 'fittonia']) {
      test('the $id is drawn in frames, a little more of it each', () async {
        final f = testContent.plant(id);
        expect(f.growFrames, 48);
        expect(f.looks, hasLength(f.lookCount));
        Future<int> leafy(String sprite) async {
          final bytes = File('assets/images/$sprite').readAsBytesSync();
          final frame = await (await ui.instantiateImageCodec(bytes))
              .getNextFrame();
          final data = (await frame.image.toByteData())!;
          var n = 0;
          for (var i = 3; i < data.lengthInBytes; i += 4) {
            if (data.getUint8(i) > 0) n++;
          }
          return n;
        }

        // It never shrinks (but for a pixel or two where its stem starts to
        // bow), and it keeps growing: a part that rises or bows a whole
        // pixel at a time holds a few frames between steps, but never long
        // enough to look stuck.
        for (var stage = 0; stage < f.stages.length - 1; stage++) {
          var last = await leafy(f.stages[stage].sprite);
          var lastBytes = File('assets/images/${f.stages[stage].sprite}')
              .readAsBytesSync();
          var held = 0;
          var longest = 0;
          for (var frame = 1; frame < f.growFrames; frame++) {
            final look = f.looks[f.lookOf(stage, Bitten.none, frame)];
            expect(File('assets/images/${look.normal}').existsSync(), isTrue);
            final now = await leafy(look.sprite);
            expect(now, greaterThanOrEqualTo(last - 2), reason: look.sprite);
            final bytes = File('assets/images/${look.sprite}')
                .readAsBytesSync();
            held = _same(bytes, lastBytes) ? held + 1 : 0;
            longest = math.max(longest, held);
            last = now;
            lastBytes = bytes;
          }
          expect(
            longest,
            lessThanOrEqualTo(6),
            reason: '${f.stages[stage].sprite}: it never holds long',
          );
          expect(
            await leafy(f.stages[stage + 1].sprite),
            greaterThanOrEqualTo(last),
            reason: '${f.stages[stage].sprite}: the next stage',
          );
          // Nor does it reach the next stage's look early and sit there,
          // looking stuck just before it gets there: at most its last frame
          // may already look like it.
          final next = await _pixels(f.stages[stage + 1].sprite);
          var early = 0;
          for (var frame = f.growFrames - 1; frame > 0; frame--) {
            final look = f.looks[f.lookOf(stage, Bitten.none, frame)];
            if (!_same(await _pixels(look.sprite), next)) break;
            early++;
          }
          expect(
            early,
            lessThanOrEqualTo(1),
            reason: '${f.stages[stage].sprite}: it ends on time',
          );
        }
      });
    }

    test('a position is a stage and how far to the next', () {
      final m = mushroom;
      expect(m.positionOf(Duration.zero), 0);
      expect(m.positionOf(const Duration(hours: 1)), 0.5);
      expect(m.positionOf(m.growthTo(2) + const Duration(hours: 4)), 2.25);
      expect(m.positionOf(m.growTime * 2), 3);
      for (final p in [0.0, 0.5, 1.25, 2.9]) {
        expect(m.positionOf(m.growthOf(p)), closeTo(p, 1e-6));
      }
      expect(m.frameAt(0.5), (stage: 0, frame: 8));
      expect(m.frameAt(1.99), (stage: 1, frame: 15));
      expect(m.frameAt(3), (stage: 3, frame: 0));
    });

    test('a watering is drawn grown to its end, short of the next stage', () {
      final m = mushroom;
      final first = Plant(
        'mushroom',
        plot: Garden.startingPlot,
        plantedAt: planted,
      ).watered(m, planted);
      expect(first.wateredPosition(m), 0.5, reason: 'half the nub');
      // The nub's last watering ends at the button: drawn on its last
      // frame till it's really there.
      final last = Plant(
        'mushroom',
        plot: Garden.startingPlot,
        plantedAt: planted,
        growth: const Duration(hours: 1),
      ).watered(m, planted);
      expect(last.wateredPosition(m), lessThan(1));
      expect(m.frameAt(last.wateredPosition(m)), (stage: 0, frame: 15));
    });

    test('one growing into its last stage never looks grown till it is', () {
      for (final id in ['fern', 'fittonia']) {
        final type = testContent.plant(id);
        final last = type.stages.length - 1;
        final p = Plant(
          id,
          plot: Garden.startingPlot,
          stage: last - 1,
          plantedAt: planted,
          growth: type.growthTo(last - 1),
        );
        expect(p.grownIn(type, planted), isNull, reason: 'dry');
        final wet = p.watered(type, planted);
        const held = PlantType.nearlyGrown;
        expect(wet.wateredPosition(type), closeTo(last - 1 + held, 1e-3));
        final time = type.stages[last - 1].growTime!;
        expect(wet.grownIn(type, planted), time);
        final nearly = planted.add(time * 0.99);
        expect(wet.canMist(type, nearly), isFalse);
        expect(wet.positionAt(type, nearly), lessThan(last - 1 + held));
        // Seen nearly grown, it opens held short too.
        final seen = wet.copyWith(seen: type.growthOf(last - 0.01));
        expect(seen.seenPosition(type), last - 1 + held);
        final there = planted.add(time);
        expect(wet.canMist(type, there), isTrue);
        expect(wet.positionAt(type, there), last);
        expect(wet.grownIn(type, there), isNull);
      }
    });

    test('what the player has seen is saved, and a bad one is none', () {
      const plant = Plant(
        'mushroom',
        plot: Garden.startingPlot,
        stage: 1,
        growth: Duration(hours: 3),
        seen: Duration(hours: 2, minutes: 30),
      );
      final back = Garden.fromJson(const Garden([plant]).toJson());
      expect(back!.plants.single.seen, const Duration(hours: 2, minutes: 30));
      expect(
        back.plants.single.seenPosition(mushroom),
        closeTo(1 + 1 / 12, 1e-9),
      );
      final json = const Garden([plant]).toJson();
      ((json['plants']! as List).single as Map)['seen'] = 'soon';
      final bad = Garden.fromJson(json)!.plants.single;
      expect(bad.seen, isNull);
      expect(bad.seenPosition(mushroom), 1, reason: 'its stage');
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;

    TerrariumGame jar({List<Plant>? plants}) {
      clock = FakeClock(planted);
      saved = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: plants,
        now: clock.call,
        onGardenChanged: saved.add,
      );
    }

    // Watered and grown past the button while the jar was closed: the
    // player last saw it a nub.
    Plant grownWhileAway() => Plant(
      'mushroom',
      plot: Garden.startingPlot,
      plantedAt: planted,
      growth: mushroom.growthTo(1) + const Duration(hours: 3),
      seen: Duration.zero,
    );

    testWithGame<TerrariumGame>(
      'what it grew while the jar was closed plays once it opens',
      () => jar(plants: [grownWhileAway()]),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 0, reason: 'as the player left it');
        expect(sprite.slot.cell, 0);
        expect(game.revealing, isTrue);
        // A beat first, as it was.
        game.update(PlantSprite.revealDelay * 0.8);
        expect(sprite.shown, 0);
        // Then it grows through its frames...
        game.update(PlantSprite.revealDelay * 0.2 + 0.6);
        expect(sprite.shown, greaterThan(0));
        expect(sprite.stage, 0);
        expect(sprite.slot.cell, isNot(0), reason: 'a frame on');
        // ...and pops as it reaches the button.
        var popped = false;
        for (var i = 0; i < 400 && sprite.stage == 0; i++) {
          game.update(0.05);
        }
        popped = sprite.popping;
        expect(sprite.stage, 1);
        expect(popped, isTrue);
        expect(saved.last.plants.single.stage, 1);
        await settleGrowth(game);
        expect(sprite.shown, closeTo(1.5, 1e-6));
        expect(game.revealing, isFalse);
        // Saved as seen, so it doesn't play again.
        expect(
          saved.last.plants.single.seenPosition(mushroom),
          closeTo(1.5, 1e-3),
        );
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion it opens as grown',
      () => jar(plants: [grownWhileAway()])..reduceMotion = true,
      (game) async {
        await game.ready();
        game.update(0.01);
        final sprite = game.plantSprites.single;
        expect(sprite.stage, 1);
        expect(sprite.popping, isFalse);
        game.update(0.01);
        expect(sprite.shown, closeTo(1.5, 1e-6));
      },
    );

    testWithGame<TerrariumGame>(
      'a plant seen as grown as it is has nothing to play',
      () => jar(
        plants: [
          grownWhileAway().copyWith(
            stage: 1,
            seen: mushroom.growthTo(1) + const Duration(hours: 3),
          ),
        ],
      ),
      (game) async {
        await game.ready();
        expect(game.revealing, isFalse);
        expect(game.plantSprites.single.shown, closeTo(1.5, 1e-6));
      },
    );

    testWithGame<TerrariumGame>(
      'a first watering sprouts the seed, then grows it half a nub at once',
      () => jar(
        plants: [
          Plant(
            'mushroom',
            plot: Garden.startingPlot,
            plantedAt: planted,
            sowing: 99,
          ),
        ],
      ),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.plant.sown, isTrue);
        game.water(sprite);
        // Not while it sprouts.
        game.update(Sprouting.risen * 0.5);
        expect(sprite.shown, 0);
        game.update(Sprouting.risen);
        // Then, once the water's soaked in, through its frames.
        game.update(PlantSprite.soakDelay + 0.3);
        expect(sprite.shown, greaterThan(0));
        await settleGrowth(game);
        expect(sprite.shown, 0.5);
        expect(sprite.stage, 0);
        expect(
          sprite.slot.cell,
          mushroom.cellOf(0, 0, Bitten.none, 8),
          reason: 'halfway to the button',
        );
        // No further till it has really grown that far.
        clock.wind(const Duration(minutes: 30));
        await game.grow();
        expect(game.revealing, isFalse);
        expect(sprite.shown, 0.5);
      },
    );

    testWithGame<TerrariumGame>(
      'the watering that ends a stage pops only once it has grown',
      () => jar(
        plants: [
          Plant(
            'mushroom',
            plot: Garden.startingPlot,
            plantedAt: planted,
            growth: const Duration(hours: 1),
            seen: const Duration(hours: 1),
          ),
        ],
      ),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        game.water(sprite);
        await settleGrowth(game);
        expect(sprite.stage, 0);
        expect(mushroom.frameAt(sprite.shown), (stage: 0, frame: 15));
        clock.wind(const Duration(hours: 1));
        await game.grow();
        await settleGrowth(game);
        expect(sprite.stage, 1);
      },
    );
  });
}

Future<List<int>> _pixels(String sprite) async {
  final bytes = File('assets/images/$sprite').readAsBytesSync();
  final frame = await (await ui.instantiateImageCodec(bytes)).getNextFrame();
  return (await frame.image.toByteData())!.buffer.asUint8List();
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
