import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/dew_chain.dart';
import 'package:little_critters/scene/misting.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/shelf.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

/// Misting with nectar shelved: every grown plant takes a misting, which
/// pays a dewdrop once a day and leaves it glowing with dew a while.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fern = testContent.plant('fern');
  final fittonia = testContent.plant('fittonia');

  Plant grown(PlantType type, {String plot = 'r3c2', DateTime? mistedAt}) {
    final last = type.stages.length - 1;
    return Plant(
      type.id,
      plot: plot,
      stage: last,
      plantedAt: planted.subtract(const Duration(days: 2)),
      growth: type.growthTo(last),
      wateredAt: planted.subtract(const Duration(days: 1)),
      tidyAt: planted,
      mistedAt: mistedAt,
    );
  }

  test('nectar is shelved, misting is not', () {
    expect(Shelf.nectar, isTrue);
    expect(JarTool.mist.shelved, isFalse);
    expect(JarTool.feed.shelved, isTrue);
    expect(Milestone.inPlay, contains(Milestone.mist));
  });

  test('every grown plant can be misted, and wants it once a day', () {
    for (final type in [fern, fittonia]) {
      final p = grown(type);
      expect(type.nectar, isNull);
      expect(p.canMist(type, planted), isTrue, reason: type.id);
      expect(p.wantsMisting(type, planted), isTrue, reason: type.id);
      expect(soilNote(type, p, planted), 'All grown · Ready for a misting');
      final misted = p.misted(type, planted);
      expect(misted.wantsMisting(type, planted), isFalse);
      expect(misted.canWater(type, planted), isFalse, reason: 'no nectar');
      expect(misted.wantsMisting(type, planted.add(Plant.mistTime)), isTrue);
    }
    const seed = Plant('fern', plot: 'r3c2', sowing: 0);
    expect(seed.canMist(fern, planted), isFalse);
  });

  test('the can says it wants a misting, not nectar', () {
    expect(
      const WateringTap.grown('Fern', mist: true).note,
      'Fern · Ready for a misting',
    );
  });

  group('in the jar', () {
    TerrariumGame jar(List<Plant> plants) => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: plants,
      now: FakeClock(planted).call,
      wallet: Wallet(0),
      random: math.Random(3),
    );

    void spray(TerrariumGame game) {
      final s = game.plantSprites.single;
      final at = ui.Offset.lerp(s.foot, game.topOf(s), 0.5)! - Mister.target;
      game.mistStart(game.fit!.artOrigin + at * game.fit!.zoom);
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      game.mistEnd();
    }

    testWithGame<TerrariumGame>(
      'a spritz pays a dewdrop and leaves it glowing with dew a while',
      () => jar([grown(fern)]),
      (game) async {
        await game.ready();
        final s = game.plantSprites.single;
        expect(s.dewy, isFalse);
        expect(game.startMisting(), isTrue);
        spray(game);
        expect(game.wallet!.dew, Earning.misted.dew);
        expect(s.dewy, isTrue);
        expect(s.dewGlow, greaterThan(0));
        final hold = PlantSprite.dewHold;
        for (var t = 0.0; t < hold - 1; t += 0.5) {
          game.update(0.5);
        }
        expect(s.dewGlow, greaterThan(0.4), reason: 'still glowing');
        for (var t = 0.0; t < PlantSprite.dewFade + 1.5; t += 0.5) {
          game.update(0.5);
        }
        expect(s.dewy, isFalse);
        expect(s.dewGlow, 0);
        // Again the same day: it glows, but pays nothing.
        spray(game);
        expect(s.dewy, isTrue);
        expect(game.wallet!.dew, Earning.misted.dew);
      },
    );

    testWithGame<TerrariumGame>(
      'held over a plant, it glows again once its glow wears off, paying '
      'once',
      () => jar([grown(fern)]),
      (game) async {
        await game.ready();
        final s = game.plantSprites.single;
        var misted = 0;
        game.onMisted = (_, {required refreshed, link = 1}) => misted++;
        expect(game.startMisting(), isTrue);
        final at = ui.Offset.lerp(s.foot, game.topOf(s), 0.5)! - Mister.target;
        game.mistStart(game.fit!.artOrigin + at * game.fit!.zoom);
        for (var i = 0; i < 30; i++) {
          game.update(1 / 60);
        }
        expect(misted, 1);
        // Still held while it glows: no second misting.
        game.update(1);
        expect(misted, 1);
        // Held on till the glow wears off: it's misted and glows again.
        for (
          var t = 0.0;
          t < PlantSprite.dewHold + PlantSprite.dewFade + 1;
          t += 0.25
        ) {
          game.update(0.25);
        }
        expect(misted, 2);
        expect(s.dewy, isTrue);
        expect(game.wallet!.dew, Earning.misted.dew);
        game.mistEnd();
      },
    );

    testWithGame<TerrariumGame>(
      'misting plants while others still glow chains them, and the chain '
      'keeps them all glowing',
      () => jar([
        grown(fern, plot: 'r3c1'),
        grown(fittonia, plot: 'r3c2'),
        grown(fern, plot: 'r3c3'),
      ]),
      (game) async {
        await game.ready();
        final links = <int>[];
        game.onMisted = (_, {required refreshed, link = 1}) => links.add(link);
        final [a, b, c] = game.plantSprites;
        game.mist(a);
        expect(game.world.children.whereType<DewThread>(), isEmpty);
        game.update(1);
        game.mist(b);
        game.update(0);
        expect(game.world.children.whereType<DewThread>(), hasLength(1));
        expect(b.dewLink, 2);
        // Near the end of the first one's hold, a third link starts its
        // hold over once the glow has rippled back to it.
        for (var t = 0.0; t < PlantSprite.dewHold - 2; t += 0.5) {
          game.update(0.5);
        }
        game.mist(c);
        expect(links, [1, 2, 3]);
        expect(game.dewChainLength, 3);
        expect(c.dewLink, 3);
        game.update(1);
        for (var t = 0.0; t < PlantSprite.dewHold - 2; t += 0.5) {
          game.update(0.5);
        }
        expect(a.dewGlow, greaterThan(0.4), reason: 'kept glowing');
        // Left to wear off, the chain is broken: the next starts over.
        for (
          var t = 0.0;
          t < PlantSprite.dewHold + PlantSprite.dewFade;
          t += 0.5
        ) {
          game.update(0.5);
        }
        expect(game.dewChainLength, 0);
        game.mist(a);
        expect(links.last, 1);
      },
    );

    test('a chain says how long it is and steps up', () {
      expect(DewChain.noteOf(3), 'Dew chain ×3');
      expect(DewChain.noteOf(1), isNull);
      expect(DewChain.tap(1), 0);
      expect(DewChain.tap(DewChain.cheerAt), 2);
      expect(DewChain.bloomScale(3), greaterThan(DewChain.bloomScale(2)));
      expect(DewChain.sparks(4), greaterThan(DewChain.sparks(2)));
      expect(DewChain.flareAt(DewChain.flareFor), 0);
    });
  });
}
