import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/misting.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'mist_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();
  final fittonia = testContent.plant('fittonia');
  final last = fittonia.stages.length - 1;
  final refill = fittonia.nectar!.refillTime;
  DateTime at(Duration d) => planted.add(d);
  const hour = Duration(hours: 1);

  /// A grown fittonia, grown up long ago, its soil dry, unmisted.
  Plant grown({String plot = 'r3c2', DateTime? mistedAt}) => Plant(
    'fittonia',
    plot: plot,
    stage: last,
    plantedAt: planted.subtract(const Duration(days: 2)),
    growth: fittonia.growthTo(last),
    wateredAt: planted.subtract(const Duration(days: 1)),
    nectarAt: planted,
    tidyAt: planted,
    mistedAt: mistedAt,
  );

  group('the rules', () {
    test('unmisted, a grown plant makes no nectar, however wet, and wants '
        'misting, not water', () {
      final p = grown();
      expect(p.wantsMisting(fittonia, planted), isTrue);
      expect(p.canWater(fittonia, planted), isFalse);
      final wet = p.watered(fittonia, planted);
      expect(wet.nectarReady(fittonia, at(refill * 3)), isFalse);
      expect(soilNote(fittonia, p, planted), 'Needs misting for nectar');
    });

    test('misted, its wet soil makes nectar as ever', () {
      final p = grown().misted(fittonia, planted);
      expect(p.isMisted(planted), isTrue);
      expect(p.wantsMisting(fittonia, planted), isFalse);
      expect(p.canWater(fittonia, planted), isTrue, reason: 'for nectar');
      final wet = p.watered(fittonia, planted);
      expect(wet.nectarReady(fittonia, at(refill * 0.9)), isFalse);
      expect(wet.nectarReady(fittonia, at(refill)), isTrue);
    });

    test('its misting lasts a day, then it makes none, but keeps what it '
        'made and never wilts', () {
      // Misted, then watered with an hour of its misting left.
      final misted = grown().misted(fittonia, planted);
      final watered = misted.watered(
        fittonia,
        at(Plant.mistTime - hour * 0.25),
      );
      final after = at(Plant.mistTime + hour * 3);
      expect(watered.isMisted(after), isFalse);
      // Only the quarter hour inside the misting counted.
      expect(watered.nectarWetAt(fittonia, after), hour * 0.25);
      expect(watered.nectarReady(fittonia, after), isFalse);
      expect(watered.wantsMisting(fittonia, after), isTrue);
      expect(watered.wantsNectar(fittonia, after), isFalse);
      // Nothing lost: still grown, and the part-made drop is kept.
      expect(watered.stageAt(fittonia, after), last);
      final again = watered.misted(fittonia, after);
      expect(again.nectarWet, hour * 0.25);
    });

    test('misting again starts its day over but makes nectar no faster', () {
      final once = grown().misted(fittonia, planted).watered(fittonia, planted);
      final twice = once.misted(fittonia, at(refill * 0.5));
      expect(twice.mistedAt, at(refill * 0.5));
      expect(twice.mistLeft(at(refill * 0.5)), Plant.mistTime);
      for (final p in [once, twice]) {
        expect(p.nectarReady(fittonia, at(refill * 0.95)), isFalse);
        expect(p.nectarReady(fittonia, at(refill)), isTrue);
      }
    });

    test('only a grown plant that makes nectar can be misted', () {
      const seed = Plant('fittonia', plot: 'r3c2', sowing: 0);
      const sprout = Plant('fittonia', plot: 'r3c2');
      expect(seed.canMist(fittonia, planted), isFalse);
      expect(sprout.canMist(fittonia, planted), isFalse);
      expect(grown().canMist(fittonia, planted), isTrue);
    });

    test('its misting is saved, and one it cannot read is none', () {
      final p = grown().misted(fittonia, planted);
      final back = Garden.fromJson(Garden([p]).toJson())!.plants.single;
      expect(back.mistedAt, planted);
      final json = Garden([p]).toJson();
      ((json['plants']! as List).single as Map)['mistedAt'] = 'soon';
      expect(Garden.fromJson(json)!.plants.single.mistedAt, isNull);
    });

    test('misting is a milestone, crossed off by the first one', () {
      expect(Milestone.forEarning(Earning.misted), Milestone.mist);
      expect(
        Milestone.trueIn(
          content: testContent,
          plants: [grown().misted(fittonia, planted)],
          nursery: null,
          built: false,
        ),
        contains(Milestone.mist),
      );
    });

    test('an idle nudge points at the mister after the can', () {
      JarTool? nudge({required bool water}) => toolToNudge(
        hungry: false,
        toWater: water,
        toMist: true,
        toRake: true,
        plants: 3,
        painted: true,
      );
      expect(nudge(water: true), JarTool.water);
      expect(nudge(water: false), JarTool.mist);
    });
  });

  group('the droplets', () {
    test('settle only inside the foliage, on every look', () {
      // Two 8 × 8 cells: a 6 × 6 block, and the same with a bite out of
      // its top left.
      const w = 16, h = 8;
      final rgba = Uint8List(w * h * 4);
      for (var y = 1; y < 7; y++) {
        for (var x = 1; x < 7; x++) {
          rgba[(y * w + x) * 4 + 3] = 255;
          if (x > 3 || y > 3) rgba[(y * w + x + 8) * 4 + 3] = 255;
        }
      }
      final spots = TerrariumGame.mistSpotsOf(rgba, w, [
        const ui.Rect.fromLTWH(0, 0, 8, 8),
        const ui.Rect.fromLTWH(8, 0, 8, 8),
      ]);
      expect(spots, isNotEmpty);
      for (final p in spots) {
        expect(p.x >= 1 && p.x + 1 < 7 && p.y >= 1 && p.y + 1 < 7, isTrue);
        expect(p.x > 3 || p.y > 3, isTrue, reason: 'not where the bite is');
      }
    });

    test('gather under the mist, glisten a while, then dry one by one', () {
      final mist = PlantMist([
        for (var y = 0; y < 30; y++)
          for (var x = 0; x < 30; x++) math.Point(x, y),
      ], random: math.Random(1));
      for (var i = 0; i < 60; i++) {
        mist.spray(1 / 60);
        mist.update(1 / 60);
      }
      expect(mist.glisten, 1);
      expect(mist.beads.length, PlantMist.most);
      expect(mist.beads.where((b) => b.size == 2), isNotEmpty);
      // Held, then fading: some dry before others.
      for (var t = 0.0; t < PlantMist.holdFor - 0.2; t += 0.1) {
        mist.update(0.1);
      }
      expect(mist.glisten, 1);
      for (var t = 0.0; t < PlantMist.fadeFor / 2; t += 0.1) {
        mist.update(0.1);
      }
      final showing = mist.beads.where(mist.shows).length;
      expect(showing, inExclusiveRange(0, PlantMist.most));
      for (var t = 0.0; t < PlantMist.fadeFor; t += 0.1) {
        mist.update(0.1);
      }
      expect(mist.showing, isFalse);
      expect(mist.beads, isEmpty);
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
        wallet: Wallet(0),
        random: math.Random(3),
      );
    }

    testWithGame<TerrariumGame>(
      'one drag across two grown plants mists both, with droplets that '
      'glisten a while after',
      () => jar([grown(plot: 'r3c1'), grown(plot: 'r3c2')]),
      (game) async {
        await game.ready();
        expect(game.anyToMist, isTrue);
        expect(game.anyWantsMisting, isTrue);
        var puffs = 0;
        final misted = <String>[];
        game.onMistPuff = (_) => puffs++;
        game.onMisted = (s, {required refreshed, link = 1}) {
          expect(refreshed, isFalse);
          misted.add(s.plant.plot);
        };
        expect(game.startMisting(), isTrue);
        final [a, b] = game.plantSprites;
        game.mistStart(fingerFor(game, game.mistZoneAt(a, 0)));
        expect(puffs, 1, reason: 'it squeezes as the finger touches');
        sprayZones(game, [a, b], lift: false);
        game.mistEnd();
        expect(misted, ['r3c1', 'r3c2']);
        expect(puffs, greaterThan(3));
        expect(game.anyWantsMisting, isFalse);
        expect(
          game.misting,
          isTrue,
          reason: 'with everything misted the mister stays out till put away',
        );
        expect(game.wallet!.dew, 2 * Earning.misted.dew);
        expect(saved.last.plants.every((p) => p.mistedAt == planted), isTrue);
        // Glistening after the finger lifts, droplets on the foliage.
        for (final s in game.plantSprites) {
          expect(s.mist!.showing, isTrue);
          final spots = game.mistSpots(s.type).toSet();
          for (final b in s.mist!.beads) {
            expect(spots, contains(math.Point(b.x, b.y)));
          }
        }
        // The last one the mist passed still glistens fully a moment on.
        game.update(PlantMist.holdFor - 0.1);
        expect(game.plantSprites.last.mist!.glisten, 1);
        for (var i = 0; i < 20; i++) {
          game.update(PlantMist.fadeFor / 10);
        }
        expect(game.plantSprites.first.mist!.showing, isFalse);
        expect(game.mistCloud.particles, isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'the mist is drawn settling where it fills the drops',
      // With Reduce Motion each speck shows where it comes to rest.
      () => jar([grown()])..reduceMotion = true,
      (game) async {
        await game.ready();
        game.startMisting();
        final zone = game.mistZoneAt(game.plantSprites.single, 0);
        game.mistStart(fingerFor(game, zone));
        final ps = game.mistCloud.particles;
        expect(ps, isNotEmpty);
        var middle = ui.Offset.zero;
        for (final p in ps) {
          middle += ui.Offset(p.x, p.y);
        }
        middle /= ps.length.toDouble();
        expect(
          (middle - zone).distance,
          lessThan(4.0),
          reason: 'spraying a drop shows the mist on it, not below it',
        );
        game.mistEnd();
      },
    );

    testWithGame<TerrariumGame>(
      'misting a misted plant again refreshes it and pays nothing',
      () => jar([grown(mistedAt: planted.subtract(const Duration(hours: 20)))]),
      (game) async {
        await game.ready();
        expect(game.anyWantsMisting, isFalse);
        final refreshes = <bool>[];
        game.onMisted = (_, {required refreshed, link = 1}) =>
            refreshes.add(refreshed);
        game.startMisting();
        sprayZones(game, game.plantSprites);
        expect(refreshes, [true]);
        expect(game.plantSprites.single.plant.mistedAt, planted);
        expect(game.wallet!.dew, 0);
      },
    );

    testWithGame<TerrariumGame>(
      'the mister stays away with nothing grown',
      () => jar([const Plant('fittonia', plot: 'r3c2')]),
      (game) async {
        await game.ready();
        expect(game.anyToMist, isFalse);
        expect(game.startMisting(), isFalse);
        expect(game.misting, isFalse);
      },
    );
  });
}
