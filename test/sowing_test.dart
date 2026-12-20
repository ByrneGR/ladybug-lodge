import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/sowing_sprite.dart';
import 'package:little_critters/scene/sprout_burst.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/sowing.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  group('Sowing', () {
    test('digs, then the seed, then pats, then water', () {
      expect(
        [for (var i = 0; i <= Sowing.total; i++) Sowing.phaseOf(i)],
        [
          for (var i = 0; i < Sowing.digs; i++) SowPhase.dig,
          SowPhase.sow,
          for (var i = 0; i < Sowing.pats; i++) SowPhase.pat,
          SowPhase.water,
        ],
      );
    });

    test('the hole deepens as it is dug and fills as it is patted', () {
      final depths = [
        for (var i = 0; i <= Sowing.total; i++) Sowing.holeDepth(i),
      ];
      expect(depths.first, 0);
      expect(depths[Sowing.digs], 1);
      expect(depths[Sowing.digs + 1], 1, reason: 'the seed lies in it');
      expect(depths.last, 0);
      for (var i = 1; i <= Sowing.digs; i++) {
        expect(depths[i], greaterThan(depths[i - 1]));
      }
      for (var i = Sowing.digs + 2; i <= Sowing.total; i++) {
        expect(depths[i], lessThan(depths[i - 1]));
      }
      expect(
        [
          for (var i = 0; i <= Sowing.total; i++)
            if (Sowing.seedShows(i)) i,
        ],
        [Sowing.digs + 1],
      );
    });

    test('reads only a count it can use', () {
      expect(Sowing.read(0), 0);
      expect(Sowing.read(Sowing.total), Sowing.total);
      for (final bad in [null, -1, Sowing.total + 1, '2', 1.5]) {
        expect(Sowing.read(bad), isNull, reason: '$bad');
      }
    });
  });

  group('a seed', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    Plant seed([int steps = 0]) =>
        Plant('mushroom', plot: 'r4c2', plantedAt: now, sowing: steps);

    test('wants water only once patted down, and never grows till then', () {
      for (var i = 0; i < Sowing.total; i++) {
        expect(seed(i).canWater(mushroom, now), isFalse, reason: '$i');
      }
      final sown = seed(Sowing.total);
      expect(sown.sown, isTrue);
      expect(sown.canWater(mushroom, now), isTrue);
      final later = now.add(const Duration(days: 3));
      expect(sown.growthAt(mushroom, later), Duration.zero);
      expect(sown.canWater(mushroom, later), isTrue, reason: 'it waits');
    });

    test('steps along, keeping everything else', () {
      var p = seed().copyWith(color: 1);
      for (var i = 0; i < Sowing.total; i++) {
        p = p.sowStep();
      }
      expect(p.sowing, Sowing.total);
      expect(p.color, 1);
      expect(p.plantedAt, now);
      expect(p.copyWith(stage: 0).sowing, Sowing.total);
    });

    test('sprouts at its first watering, which counts toward growing', () {
      final woke = seed(Sowing.total).watered(mushroom, now);
      expect(woke.isSeed, isFalse);
      expect(woke.wateredAt, now);
      expect(woke.dryIn(mushroom, now), isNotNull);
      final later = now.add(mushroom.wetTime);
      expect(woke.growthAt(mushroom, later), greaterThan(Duration.zero));
    });

    test('is saved and read back as far as it got', () {
      for (final steps in [0, 2, Sowing.total]) {
        final back = Garden.fromJson(Garden([seed(steps)]).toJson())!
            .plants
            .single;
        expect(back.sowing, steps);
      }
      final sprout = Garden.fromJson(
        Garden([Plant('mushroom', plot: 'r4c2', plantedAt: now)]).toJson(),
      )!;
      expect(sprout.plants.single.sowing, isNull);
      expect(sprout.toJson().toString(), isNot(contains('sowing')));
      // A count it can't read is a sprout: it still grows.
      final odd = Garden.fromJson({
        'plants': [
          {'kind': 'mushroom', 'plot': 'r4c2', 'sowing': 99},
        ],
      })!;
      expect(odd.plants.single.sowing, isNull);
    });
  });

  group('sowing in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;

    TerrariumGame jar({bool reduceMotion = false}) {
      clock = FakeClock(planted);
      saved = [];
      return TerrariumGame(
        map: TerrariumMap.planter,
        content: testContent,
        now: clock.call,
        onGardenChanged: saved.add,
        withLitter: false,
      )..reduceMotion = reduceMotion;
    }

    // Not in front of the first plant (a fern on r3c2): a mushroom is
    // taller and would hide it (`MossBed.crowding`).
    const plot = 'r4c3';
    ui.Offset footOf(TerrariumGame game) => game.map.bed.footOf(plot);

    Future<PlantSprite> sowSeed(TerrariumGame game) async {
      await game.ready();
      expect(await game.plantOn(mushroom, plot, sow: true), isNull);
      await game.ready();
      final seed = game.plantOnPlot(plot)!;
      game.startSowing(seed);
      await game.ready();
      return seed;
    }

    /// Steps the jar [seconds] on, a frame at a time.
    void run(TerrariumGame game, double seconds) {
      for (var t = 0.0; t < seconds; t += 0.05) {
        game.update(0.05);
      }
    }

    testWithGame<TerrariumGame>(
      'the trowel comes down, swings high and strikes; then the ground changes',
      jar,
      (game) async {
        final strikes = <SowTap>[];
        game.onSowStrike = strikes.add;
        final seed = await sowSeed(game);
        expect(game.world.children.whereType<SowingSprite>(), hasLength(1));
        final effects = game.sowingEffects!;
        expect(effects.busy, isTrue, reason: 'it comes down from above');
        run(game, SowingEffects.enterTime + 0.05);
        expect(effects.busy, isFalse);
        expect(game.sowTapAt(footOf(game)), SowTap.dug);
        expect(seed.plant.sowing, 1, reason: 'the seed takes the step at once');
        expect(effects.shown, 0, reason: 'the ground waits for the strike');
        expect(strikes, isEmpty, reason: 'and so does the finger');
        run(game, SowingEffects.digStrike + 0.03);
        expect(effects.shown, 1);
        expect(strikes, [SowTap.dug]);
        expect(effects.busy, isTrue, reason: 'a scoop is in the air');
        run(game, 1);
        expect(effects.busy, isFalse, reason: 'and lands');
      },
    );

    testWithGame<TerrariumGame>(
      'the seed bag tips over the hole and pours the seed in',
      jar,
      (game) async {
        final strikes = <SowTap>[];
        game.onSowStrike = strikes.add;
        await sowSeed(game);
        final effects = game.sowingEffects!;
        for (var i = 0; i < Sowing.digs; i++) {
          game.sowTapAt(footOf(game));
        }
        run(game, 2);
        expect(effects.bag?.angle, 0, reason: 'it waits upright over the hole');
        expect(game.sowTapAt(footOf(game)), SowTap.seeded);
        run(game, SowingEffects.tipped + 0.05);
        expect(effects.bag!.angle, lessThan(-2), reason: 'tipped right over');
        expect(effects.shown, Sowing.digs, reason: 'the seed is still falling');
        run(game, SowingEffects.sowStrike - SowingEffects.tipped);
        expect(effects.shown, Sowing.digs + 1);
        expect(strikes.last, SowTap.seeded);
        run(game, SowingEffects.sowTime);
        expect(effects.bag, isNull, reason: 'it floated away');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    testWithGame<TerrariumGame>(
      'a tap on the seed bag pours the seed in, like one on the hole',
      jar,
      (game) async {
        final seed = await sowSeed(game);
        final effects = game.sowingEffects!;
        final bag = effects.bagBox(zoom: game.fit?.zoom ?? 1);
        expect(
          game.sowTapAt(bag.center),
          SowTap.missed,
          reason: 'no bag yet while digging',
        );
        for (var i = 0; i < Sowing.digs; i++) {
          game.sowTapAt(footOf(game));
        }
        run(game, 2);
        expect(effects.bag, isNotNull);
        expect(game.sowTapAt(bag.center), SowTap.seeded);
        expect(seed.plant.sowing, Sowing.digs + 1);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('the turned seed bag stays a clean shape at every angle', () {
      for (var deg = 0; deg >= -180; deg -= 5) {
        final pixels = SowingEffects.bagPixels(deg * 3.14159265 / 180);
        expect(pixels.length, greaterThan(40), reason: '$deg°');
        for (final (x, y) in pixels.keys) {
          final around = [
            for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
              if (pixels.containsKey((x + dx, y + dy))) 1,
          ].length;
          expect(around, greaterThan(1), reason: '$deg°: a stray at $x, $y');
        }
      }
    });

    testWithGame<TerrariumGame>(
      'a tap mid-swing finishes it at once, so it never lags the finger',
      jar,
      (game) async {
        final strikes = <SowTap>[];
        game.onSowStrike = strikes.add;
        await sowSeed(game);
        final effects = game.sowingEffects!;
        game
          ..sowTapAt(footOf(game))
          ..sowTapAt(footOf(game));
        expect(effects.shown, 1, reason: 'the first struck as the second came');
        expect(strikes, [SowTap.dug]);
      },
    );

    testWithGame<TerrariumGame>(
      'patted down, the trowel rises away and the packet comes in; then the can',
      jar,
      (game) async {
        var done = 0;
        game.onSowDone = () => done++;
        final seed = await sowSeed(game);
        for (var i = 0; i < Sowing.taps; i++) {
          game.sowTapAt(footOf(game));
          run(game, 0.55);
        }
        run(game, 2.5);
        expect(seed.plant.sown, isTrue);
        run(game, 1);
        expect(done, 1);
        expect(game.sowing, isNull);
        await game.ready();
        expect(game.world.children.whereType<SowingEffects>(), isEmpty);
        // It sprouts: the packet hops off, and the ground's sprite goes.
        game.water(seed);
        expect(game.world.children.whereType<SowingSprite>(), hasLength(1));
        run(game, SowingSprite.packetOut + 0.1);
        await game.ready();
        expect(game.world.children.whereType<SowingSprite>(), isEmpty);
      },
      // It steps the whole scene through every move: slow on a busy machine.
      timeout: const Timeout(Duration(minutes: 2)),
    );

    Future<PlantSprite> sownSeed(TerrariumGame game) async {
      final seed = await sowSeed(game);
      for (var i = 0; i < Sowing.taps; i++) {
        game.sowTapAt(footOf(game));
        run(game, 0.55);
      }
      run(game, 3.5);
      await game.ready();
      return seed;
    }

    testWithGame<TerrariumGame>(
      'watered, the soil swells and cracks, then the sprout bursts up',
      jar,
      (game) async {
        var bursts = 0;
        game.onSprout = () => bursts++;
        final seed = await sownSeed(game);
        game.water(seed);
        await game.ready();
        final burst = game.world.children.whereType<SproutBurst>().single;
        expect(seed.plant.isSeed, isFalse, reason: 'it has sprouted');
        expect(seed.sprouting, isTrue);
        expect(seed.hiddenSprouting, isTrue, reason: 'still under the soil');
        run(game, Sprouting.burstAt - 0.1);
        expect(seed.hiddenSprouting, isTrue);
        expect(bursts, 0);
        run(game, 0.15);
        expect(burst.burst, isTrue);
        expect(bursts, 1, reason: 'the finger feels it burst, once');
        expect(seed.hiddenSprouting, isFalse, reason: 'up it comes');
        run(game, Sprouting.end);
        await game.ready();
        expect(seed.sprouting, isFalse, reason: 'it has risen');
        expect(game.world.children.whereType<SproutBurst>(), isEmpty);
        expect(bursts, 1);
      },
      // It steps the whole scene through every move: slow on a busy machine.
      timeout: const Timeout(Duration(minutes: 2)),
    );

    /// Waters every plant but [seed] that wants it, so the seed's
    /// watering leaves nothing else to water.
    void waterTheRest(TerrariumGame game, PlantSprite seed) {
      for (final s in [...game.plantSprites]) {
        if (s != seed && s.plant.canWater(s.type, game.gardenTime)) {
          game.water(s);
        }
      }
    }

    testWithGame<TerrariumGame>(
      'the first sprout ever is watched up close, then the view zooms out',
      jar,
      (game) async {
        var told = 0;
        game
          ..zoomOnFirstSprout = true
          ..onFirstSprout = () => told++;
        final seed = await sownSeed(game);
        waterTheRest(game, seed);
        expect(game.anyToWater, isTrue, reason: 'the seed still wants it');
        final whole = game.fit!;
        game.water(seed);
        expect(game.focused, isTrue);
        expect(game.focusedOnBed, isFalse);
        expect(told, 1);
        expect(game.zoomOnFirstSprout, isFalse, reason: 'only the once');
        run(game, Sprouting.burstAt);
        expect(game.focusShare, 1, reason: 'zoomed in before it bursts');
        expect(game.fit!.scale, greaterThan(whole.scale));
        final at = game.fit!.toScreen(seed.foot);
        expect(
          (at - game.fit!.screen.center(ui.Offset.zero)).distance,
          lessThan(game.fit!.screen.shortestSide / 3),
          reason: 'the sprout is in the middle of the screen',
        );
        run(game, TerrariumGame.sproutFocusFor - Sprouting.burstAt);
        expect(game.focused, isFalse, reason: 'it zooms back out');
        run(game, TerrariumGame.focusTime + 0.1);
        expect(game.focusShare, 0);
        expect(game.fit!.scale, whole.scale);
        expect(game.focusPoint, isNull, reason: 'no bed, nothing to zoom on');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    testWithGame<TerrariumGame>(
      'no zoom on the first sprout with Reduce Motion',
      () => jar(reduceMotion: true),
      (game) async {
        game.zoomOnFirstSprout = true;
        final seed = await sownSeed(game);
        waterTheRest(game, seed);
        game.water(seed);
        expect(game.focused, isFalse);
        expect(game.zoomOnFirstSprout, isTrue, reason: 'still to come');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    testWithGame<TerrariumGame>('a tap away from the plot does nothing', jar, (
      game,
    ) async {
      final seed = await sowSeed(game);
      final away = footOf(game) + const ui.Offset(0, -120);
      expect(game.sowTapAt(away), SowTap.missed);
      expect(seed.plant.sowing, 0);
    });

    testWithGame<TerrariumGame>(
      'put away mid-dig, it picks up where it was',
      jar,
      (game) async {
        final seed = await sowSeed(game);
        game
          ..sowTapAt(footOf(game))
          ..sowTapAt(footOf(game))
          ..stopSowing();
        expect(game.sowing, isNull);
        expect(saved.last.plants.last.sowing, 2);
        game.startSowing(seed);
        expect(game.sowing, seed);
        expect(game.sowTapAt(footOf(game)), SowTap.holeDug);
      },
    );

    testWithGame<TerrariumGame>(
      'nothing flies with Reduce Motion, and it still sows',
      () => jar(reduceMotion: true),
      (game) async {
        final strikes = <SowTap>[];
        game.onSowStrike = strikes.add;
        final seed = await sowSeed(game);
        for (var i = 0; i < Sowing.taps; i++) {
          game.sowTapAt(footOf(game));
          expect(game.sowingEffects?.busy ?? false, isFalse);
          expect(
            strikes.length,
            greaterThanOrEqualTo(i + 1),
            reason: 'at once',
          );
        }
        expect(strikes.last, SowTap.covered, reason: 'patted down at once');
        expect(game.sowing, isNull, reason: 'done at once');
        expect(seed.plant.sown, isTrue);
        game.water(seed);
        await game.ready();
        expect(seed.popping, isFalse);
        expect(seed.sprouting, isFalse, reason: 'it just shows');
        expect(game.world.children.whereType<SproutBurst>(), isEmpty);
        expect(seed.plant.isSeed, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a saved seed comes back as far as it got',
      () {
        clock = FakeClock(planted);
        saved = [];
        return TerrariumGame(
          map: TerrariumMap.planter,
          content: testContent,
          now: clock.call,
          onGardenChanged: saved.add,
          withLitter: false,
          plants: [
            Plant('mushroom', plot: plot, plantedAt: planted, sowing: 2),
          ],
        );
      },
      (game) async {
        await game.ready();
        final seed = game.plantOnPlot(plot)!;
        expect(seed.plant.sowing, 2);
        expect(game.world.children.whereType<SowingSprite>(), hasLength(1));
        expect(game.anyToWater, isFalse, reason: 'not patted down yet');
      },
    );
  });
}
