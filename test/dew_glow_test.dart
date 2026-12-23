import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/dew_chain.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/mist_zones.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/shelf.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'mist_helper.dart';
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

  test('mist over one still growing says how long it has left', () {
    expect(growingNote('Fern'), 'Fern · Still growing');
    expect(
      growingNote('Fern', left: const Duration(hours: 3)),
      'Fern · Still growing · 3h left',
    );
  });

  group('in the jar', () {
    TerrariumGame jar(List<Plant> plants, {FakeClock? clock}) => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: plants,
      now: (clock ?? FakeClock(planted)).call,
      wallet: Wallet(0),
      random: math.Random(3),
    );

    void spray(TerrariumGame game) => sprayZones(game, game.plantSprites);

    final clock = FakeClock(planted);
    testWithGame<TerrariumGame>(
      'a spritz pays a dewdrop and leaves it glowing with dew while the jar '
      'is open, till its misting wears off',
      () => jar([grown(fern)], clock: clock),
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
        // Eased down to its lingering glow, which it keeps.
        expect(s.dewy, isTrue);
        final linger = PlantSprite.dewLinger * PlantSprite.dewLow;
        expect(s.dewGlow, greaterThanOrEqualTo(linger - 0.01));
        expect(s.dewGlow, lessThan(PlantSprite.dewHigh));
        for (var t = 0; t < 5 * 60; t++) {
          clock.wind(const Duration(seconds: 1));
          game.update(1);
        }
        expect(s.dewy, isTrue, reason: 'five minutes on, still glowing');
        expect(game.wantsMistZones(s), isFalse);
        // A day on its misting's worn off: the glow dries off.
        clock.wind(Plant.mistTime);
        for (var t = 0.0; t < PlantSprite.dewFade + 2; t += 0.5) {
          game.update(0.5);
        }
        expect(s.dewy, isFalse);
        expect(s.dewGlow, 0);
        expect(game.wantsMistZones(s), isTrue);
        // Misted again the next day: it glows and pays again.
        spray(game);
        expect(s.dewy, isTrue);
        expect(game.wallet!.dew, 2 * Earning.misted.dew);
      },
    );

    testWithGame<TerrariumGame>(
      'its drops fill one by one, it glows once all are full, and once '
      'that wears off it wants them again, even in one press, paying once',
      () => jar([grown(fern)]),
      (game) async {
        await game.ready();
        final s = game.plantSprites.single;
        final zones = game.mistZones(s.type);
        expect(zones.length, inInclusiveRange(MistZones.fewest, 4));
        final filled = <int>[];
        var misted = 0;
        game.onMistZone = (_, n, count) {
          expect(count, zones.length);
          filled.add(n);
        };
        game.onMisted = (_, {required refreshed, link = 1}) => misted++;
        expect(game.startMisting(), isTrue);
        expect(game.wantsMistZones(s), isTrue);
        // One drop alone: it fills, but no glow yet.
        game.mistStart(fingerFor(game, game.mistZoneAt(s, 0)));
        for (var i = 0; i < 12; i++) {
          game.update(1 / 60);
        }
        expect(filled, [1]);
        expect(game.mistFill[s.plant.plot]!.filled, {0});
        expect(misted, 0);
        expect(s.dewy, isFalse);
        // Held there longer fills nothing more.
        game.update(0.5);
        expect(filled, [1]);
        // The rest, in the same press: it glows.
        sprayZones(game, [s], lift: false);
        expect(filled, [for (var n = 1; n <= zones.length; n++) n]);
        expect(misted, 1);
        expect(s.dewy, isTrue);
        expect(game.wantsMistZones(s), isFalse);
        expect(game.mistFill, isEmpty);
        expect(game.mistZoneGuide.bursting, isTrue);
        // Still held while it glows: nothing fills.
        sprayZones(game, [s], lift: false);
        expect(filled.length, zones.length);
        // Held on, it keeps glowing and wants no more.
        for (
          var t = 0.0;
          t < PlantSprite.dewHold + PlantSprite.dewFade + 1;
          t += 0.25
        ) {
          game.update(0.25);
        }
        expect(s.dewy, isTrue);
        expect(game.wantsMistZones(s), isFalse);
        // Once the glow dries off, its drops want filling again.
        s.dryDew();
        for (var t = 0.0; t < PlantSprite.dewFade + 1; t += 0.25) {
          game.update(0.25);
        }
        expect(game.wantsMistZones(s), isTrue);
        sprayZones(game, [s]);
        expect(misted, 2);
        expect(s.dewy, isTrue);
        expect(game.wallet!.dew, Earning.misted.dew);
      },
    );

    testWithGame<TerrariumGame>(
      'putting the mister away empties the sections',
      () => jar([grown(fittonia)]),
      (game) async {
        await game.ready();
        final s = game.plantSprites.single;
        game.startMisting();
        game.mistStart(fingerFor(game, game.mistZoneAt(s, 0)));
        for (var i = 0; i < 12; i++) {
          game.update(1 / 60);
        }
        expect(game.mistFill, isNotEmpty);
        game.stopMisting();
        expect(game.mistFill, isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'mist anywhere on a section fills it, not only its middle',
      () => jar([grown(fittonia)]),
      (game) async {
        await game.ready();
        final s = game.plantSprites.single;
        final zones = game.mistZones(s.type);
        expect(game.mistSections(s.type).length, zones.length);
        game.startMisting();
        // The foliage in the last zone's section furthest from its middle.
        final last = zones.length - 1;
        var far = zones[last];
        for (final p in game.mistSpots(s.type)) {
          final o = ui.Offset(p.x + 0.5, p.y + 0.5);
          if (MistZones.sectionOf(zones, o) == last &&
              (o - zones[last]).distance > (far - zones[last]).distance) {
            far = o;
          }
        }
        expect((far - zones[last]).distance, greaterThan(10));
        game.mistStart(fingerFor(game, s.foot - s.type.foot + far));
        for (var i = 0; i < 12; i++) {
          game.update(1 / 60);
        }
        expect(game.mistFill[s.plant.plot]!.filled, {last});
        // It draws its sections, dry and misted.
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder));
        recorder.endRecording().dispose();
        game.mistEnd();
      },
    );

    testWithGame<TerrariumGame>(
      'mist over a plant still growing says so, once a press',
      () => jar([
        grown(fern, plot: 'r3c1'),
        Plant('fittonia', plot: 'r3c2', plantedAt: planted, wateredAt: planted),
      ]),
      (game) async {
        await game.ready();
        final growing = <String>[];
        game.onMistGrowing = (s) => growing.add(s.plant.plot);
        game.startMisting();
        final young = game.plantSprites.last;
        final at = fingerFor(
          game,
          ui.Offset.lerp(young.foot, game.topOf(young), 0.5)!,
        );
        game.mistStart(at);
        for (var i = 0; i < 30; i++) {
          game.update(1 / 60);
        }
        game.mistEnd();
        expect(growing, ['r3c2']);
        expect(game.wantsMistZones(young), isFalse);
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
        expect(game.dewLightning.links, isEmpty);
        game.update(1);
        game.mist(b);
        game.update(0);
        // Lightning links them, crackling once it's struck.
        expect(game.dewLightning.links, [(a, b)]);
        game.update(DewLightning.strikeTime + DewLightning.flashFor);
        expect(game.dewLightning.drawnNow.pixels, isNotEmpty);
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
        expect(game.dewLightning.links, [(a, b), (b, c)]);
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
        expect(a.dewy, isTrue, reason: 'still lingering');
        expect(game.dewLightning.links, isEmpty);
        expect(game.dewLightning.drawnNow.pixels, isEmpty);
        game.mist(a);
        expect(links.last, 1);
      },
    );

    test('the lightning grows wilder the longer the chain', () {
      const from = ui.Offset(40, 300), to = ui.Offset(120, 290);
      int count(int level) =>
          DewLightning.boltPixels(from, to, level: level, seed: 3).length;
      expect(count(DewLightning.edgedFrom), greaterThan(count(2)));
      expect(
        count(DewLightning.twinFrom),
        greaterThan(count(DewLightning.forkFrom)),
      );
      expect(DewLightning.forksAt(2), 0);
      expect(
        DewLightning.forksAt(6),
        greaterThan(DewLightning.forksAt(DewLightning.forkFrom)),
      );
      // Striking, it reaches only part of the way.
      final half = DewLightning.boltPixels(
        from,
        to,
        level: 2,
        seed: 3,
        reach: 0.5,
      );
      expect(half.map((p) => p.$1.dx).reduce(math.max), lessThan(100));
      // Its ends are where they're meant to be.
      final line = DewLightning.kinksOf(from, to, jag: 6, seed: 1);
      expect((line.first, line.last), (from, to));
    });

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
