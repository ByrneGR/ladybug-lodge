import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, bed, kindOf, planted;

void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');
  final last = mushroom.stages.length - 1;
  DateTime at(double hours) =>
      planted.add(Duration(minutes: (hours * 60).round()));

  /// A grown mushroom on bed2, as a settled garden has it.
  Plant grown({
    Bitten bites = Bitten.none,
    DateTime? bitesAt,
    DateTime? wateredAt,
  }) => Plant(
    'mushroom',
    plot: Garden.startingPlot,
    stage: last,
    plantedAt: planted.subtract(const Duration(days: 2)),
    growth: mushroom.growthTo(last),
    wateredAt: wateredAt,
    bites: bites,
    bitesAt: bitesAt ?? (bites.total > 0 ? planted : null),
    // Misted, so it makes nectar.
    mistedAt: planted.subtract(const Duration(hours: 6)),
  );

  group('the mushroom can be eaten', () {
    test('grown, with two bites a side that grow back an hour each', () {
      final bites = mushroom.bites!;
      expect(bites.perSide, 2);
      expect(bites.total, 4);
      expect(bites.regrowTime, const Duration(hours: 1));
      for (var s = 0; s < last; s++) {
        expect(mushroom.edibleAt(s), isFalse, reason: 'stage $s');
      }
      expect(mushroom.edibleAt(last), isTrue);
    });

    test('its sheet holds its stages, then every bitten look in order', () {
      final looks = mushroom.looks;
      expect(looks, hasLength(mushroom.lookCount));
      expect(
        mushroom.lookCount,
        mushroom.stages.length +
            8 +
            (mushroom.stages.length - 1) * (mushroom.growFrames - 1),
        reason: 'then its frames between stages',
      );
      expect(looks.take(mushroom.stages.length), mushroom.stages);
      for (final b in mushroom.bites!.looks) {
        final look = looks[mushroom.lookOf(last, b)];
        expect(
          look.sprite,
          'plants/mushroom_grown_bitten_${b.left}_${b.right}.png',
        );
        expect(look.normal, endsWith('_${b.left}_${b.right}_normal.png'));
      }
    });

    test('its cell: its stage, or grown and bitten, its bitten look', () {
      const b = Bitten(2, 1);
      final row = mushroom.lookCount;
      expect(mushroom.cellOf(last, 0), last);
      expect(mushroom.cellOf(last, 2), 2 * row + last);
      expect(
        mushroom.cellOf(last, 2, b),
        2 * row + mushroom.stages.length + mushroom.bites!.lookOf(b),
      );
      expect(mushroom.cellOf(1, 0, b), 1, reason: 'a growing one is whole');
    });

    test('bites grow back on the side missing more, the left on a tie', () {
      expect(const Bitten(2, 1).regrown(1), const Bitten(1, 1));
      expect(const Bitten(1, 1).regrown(1), const Bitten(0, 1));
      expect(const Bitten(1, 2).regrown(2), const Bitten(0, 1));
      expect(const Bitten(2, 2).regrown(9), Bitten.none);
      expect(const Bitten(5, 0).clamp(2), const Bitten(2, 0));
    });
  });

  group('a plant being eaten', () {
    test('only a grown one has bites to take', () {
      const seedling = Plant('mushroom', plot: 'r3c2');
      expect(seedling.bitesLeft(mushroom, planted), 0);
      expect(grown().bitesLeft(mushroom, planted), 4);
      expect(grown().bitesLeft(mushroom, planted, PlantSide.left), 2);
    });

    test('each bite comes out of one side, and its growth is untouched', () {
      var p = grown();
      p = p.eaten(mushroom, planted, PlantSide.left);
      p = p.eaten(mushroom, at(0.1), PlantSide.left);
      expect(p.bittenAt(mushroom, at(0.1)), const Bitten(2, 0));
      expect(p.bitesLeft(mushroom, at(0.1), PlantSide.left), 0);
      expect(p.bitesLeft(mushroom, at(0.1), PlantSide.right), 2);
      expect(p.bitesLeft(mushroom, at(0.1)), 2);
      expect(p.growth, mushroom.growthTo(last));
      expect(p.stageAt(mushroom, at(0.1)), last);
    });

    test('on dry soil nothing grows back', () {
      final p = grown().eaten(mushroom, planted, PlantSide.right);
      expect(p.bittenAt(mushroom, at(30)), const Bitten(0, 1));
      expect(p.needsRegrowing(mushroom, at(30)), isTrue);
      expect(p.canWater(mushroom, at(30)), isTrue);
    });

    test('a whole grown one wants water only to make nectar', () {
      expect(grown().canWater(mushroom, planted), isTrue);
      expect(grown().needsRegrowing(mushroom, planted), isFalse);
      expect(grown().wantsNectar(mushroom, planted), isTrue);
    });

    test('watered, its soil stays wet a while and grows a bite back an '
        'hour', () {
      var p = grown()
          .eaten(mushroom, planted, PlantSide.left)
          .eaten(mushroom, planted, PlantSide.left)
          .eaten(mushroom, planted, PlantSide.right);
      p = p.watered(mushroom, planted);
      expect(p.dryIn(mushroom, planted), mushroom.wetTime);
      expect(p.canWater(mushroom, at(0.5)), isFalse, reason: 'still wet');
      expect(p.bittenAt(mushroom, at(0.99)), const Bitten(2, 1));
      expect(p.bittenAt(mushroom, at(1)), const Bitten(1, 1));
      expect(p.bittenAt(mushroom, at(2)), const Bitten(0, 1));
      expect(p.bittenAt(mushroom, at(3)), Bitten.none);
      expect(p.bittenAt(mushroom, at(9)), Bitten.none);
      expect(p.needsRegrowing(mushroom, at(9)), isFalse, reason: 'whole');
      expect(p.stageAt(mushroom, at(9)), last);
    });

    test('one watering grows back at most its wet time\'s bites', () {
      final p = grown(bites: const Bitten(2, 2))
          .watered(mushroom, planted)
          .eaten(mushroom, at(3.5), PlantSide.left);
      // Three grew back by 3.5h, then one more was eaten.
      expect(p.bittenAt(mushroom, at(3.5)), const Bitten(1, 1));
      expect(p.bittenAt(mushroom, at(4)), const Bitten(0, 1));
      expect(p.bittenAt(mushroom, at(20)), const Bitten(0, 1));
      expect(p.dryIn(mushroom, at(4)), isNull);
    });

    test('a bite keeps what had grown toward the next one', () {
      final p = grown(bites: const Bitten(1, 0))
          .watered(mushroom, planted)
          .eaten(mushroom, at(0.5), PlantSide.right);
      expect(p.bittenAt(mushroom, at(0.5)), const Bitten(1, 1));
      expect(p.regrowth, const Duration(minutes: 30));
      expect(p.bittenAt(mushroom, at(1)), const Bitten(0, 1));
    });

    test('a clock set backwards grows nothing back', () {
      final p = grown(bites: const Bitten(1, 1)).watered(mushroom, planted);
      expect(p.bittenAt(mushroom, at(-5)), const Bitten(1, 1));
    });

    test('watering a growing one is as it was', () {
      const seedling = Plant('mushroom', plot: 'r3c2');
      final p = seedling.watered(mushroom, planted);
      expect(
        p.dryIn(mushroom, planted),
        mushroom.stepEnd(Duration.zero),
        reason: 'its step, not the grown wet time',
      );
    });
  });

  group('saving', () {
    test('bites, when they were set and the regrowth toward the next', () {
      final p = grown(bites: const Bitten(2, 1))
          .watered(mushroom, planted)
          .eaten(mushroom, at(0.25), PlantSide.right);
      final back = Garden.fromJson(Garden([p]).toJson())!.plants.single;
      expect(back.bites, p.bites);
      expect(back.bitesAt, p.bitesAt);
      expect(back.regrowth, const Duration(minutes: 15));
      expect(back.bittenAt(mushroom, at(1)), p.bittenAt(mushroom, at(1)));
    });

    test('a whole plant saves no bites', () {
      final json = Garden([grown()]).toJson();
      final saved = (json['plants']! as List).single as Map;
      expect(saved.containsKey('bites'), isFalse);
      expect(saved.containsKey('bitesAt'), isFalse);
    });

    test('bites it can\'t read leave it whole, and still a plant', () {
      for (final bad in [
        [1],
        ['x', 1],
        [-1, 0],
        'two',
      ]) {
        final g = Garden.fromJson({
          'plants': [
            {
              'kind': 'mushroom',
              'plot': 'r3c2',
              'stage': last,
              'bites': bad,
              'bitesAt': planted.toIso8601String(),
              'regrowth': 60,
            },
          ],
        })!;
        expect(g.plants.single.bites, Bitten.none, reason: '$bad');
        expect(g.plants.single.regrowth, Duration.zero, reason: '$bad');
      }
    });

    test('settling keeps bites within the kind\'s', () {
      final g = Garden([grown(bites: const Bitten(5, 1))])
          .settled(bed.bed, kindOf);
      expect(g.plants.single.bites, const Bitten(2, 1));
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;

    TerrariumGame jar(List<Plant> plants) {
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

    testWithGame<TerrariumGame>(
      'a bite shows on the plant, pops and is saved',
      () => jar([grown()]),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.slot.cell, mushroom.cellOf(last, 0));
        game.bite(sprite, PlantSide.left);
        expect(sprite.bitten, const Bitten(1, 0));
        expect(sprite.slot.cell, mushroom.cellOf(last, 0, sprite.bitten));
        expect(sprite.popping, isTrue);
        expect(saved.last.plants.single.bites, const Bitten(1, 0));
        expect(saved.last.plants.single.bitesAt, planted);
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion a bite just shows',
      () => jar([grown()])..reduceMotion = true,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        game.bite(sprite, PlantSide.right);
        expect(sprite.bitten, const Bitten(0, 1));
        expect(sprite.popping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'it opens showing the bites out of it',
      () => jar([grown(bites: const Bitten(1, 2))]),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.bitten, const Bitten(1, 2));
        expect(sprite.popping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'watered, a nibbled one grows its bites back, popping each',
      () => jar([grown(bites: const Bitten(1, 1))]),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(game.anyToWater, isTrue);
        expect(
          soilNote(mushroom, sprite.plant, planted),
          'Nibbled · Needs water',
        );
        game.startWatering();
        final tap = game.wateringTapAt(sprite.foot.translate(0, -2));
        expect(tap.kind, WateringTapKind.watered);
        expect(tap.note, 'Mushroom · Growing its bites back');
        expect(
          soilNote(mushroom, sprite.plant, planted),
          'Wet · Growing back 2 bites',
        );
        game.stopWatering();
        clock.wind(const Duration(minutes: 30));
        await game.grow();
        expect(sprite.bitten, const Bitten(1, 1));
        clock.wind(const Duration(minutes: 30));
        await game.grow();
        expect(sprite.bitten, const Bitten(0, 1));
        expect(sprite.popping, isTrue);
        clock.wind(const Duration(hours: 1));
        await game.grow();
        expect(sprite.bitten, Bitten.none);
        expect(sprite.slot.cell, mushroom.cellOf(last, 0));
        // Its wet soil made a drop of nectar too.
        expect(
          soilNote(mushroom, sprite.plant, clock.time),
          'Nectar ready · Tap to pick',
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a whole grown one with nectar ready says so',
      () => jar([grown(wateredAt: planted.subtract(const Duration(hours: 5)))]),
      (game) async {
        await game.ready();
        expect(game.anyToWater, isFalse);
        final tap = game.wateringTapAt(game.plantSprites.single.foot);
        expect(tap.kind, WateringTapKind.grown);
        expect(tap.note, 'Mushroom has nectar to pick');
      },
    );

    testWithGame<TerrariumGame>(
      'the debug bite takes from a grown plant, left first, and none from a '
      'growing one',
      () => jar([const Plant('mushroom', plot: 'r2c1'), grown()]),
      (game) async {
        await game.ready();
        final seedling = game.plantSprites.firstWhere((s) => s.stage == 0);
        final big = game.plantSprites.firstWhere((s) => s.stage == last);
        expect(game.biteAny(), isTrue);
        expect(game.biteAny(), isTrue);
        expect(game.biteAny(), isTrue);
        expect(big.bitten, const Bitten(2, 1));
        expect(game.biteAny(), isTrue);
        expect(game.biteAny(), isFalse, reason: 'eaten down');
        expect(seedling.bitten, Bitten.none);
      },
    );
  });

  /// How many pixels of `assets/images/plants/[name].png` are opaque.
  Future<int> solidCount(String name) async {
    final codec = await ui.instantiateImageCodec(
      File('assets/images/plants/$name.png').readAsBytesSync(),
    );
    final image = (await codec.getNextFrame()).image;
    final Uint8List px = (await image.toByteData())!.buffer.asUint8List();
    image.dispose();
    return [for (var i = 3; i < px.length; i += 4) px[i] > 0]
        .where((o) => o)
        .length;
  }

  test('a bite of a bug\'s food plant plainly shows', () async {
    for (final id in ['fittonia', 'fern']) {
      final whole = await solidCount('${id}_grown');
      final one = whole - await solidCount('${id}_grown_bitten_1_0');
      final all = whole - await solidCount('${id}_grown_bitten_2_2');
      expect(one / whole, greaterThan(0.05), reason: '$id: one bite');
      expect(all / whole, greaterThan(0.15), reason: '$id: every bite');
    }
  });
}
