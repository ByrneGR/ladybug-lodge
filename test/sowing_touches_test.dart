import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/soil_surprise.dart';
import 'package:little_critters/scene/sowing_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/sowing.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('a surprise in the soil', () {
    test('a worm pokes up, looks both ways, blinks and ducks back', () {
      final worm = SoilSurprise(SoilSurpriseKind.worm);
      expect(worm.rowsShown, 0);
      final rows = <int>[], leans = <int>{};
      var blinked = false;
      for (; !worm.done; worm.t += 0.02) {
        rows.add(worm.rowsShown);
        leans.add(worm.lean);
        if (worm.rowsShown == SoilSurprise.wormRows && worm.blinking) {
          blinked = true;
        }
      }
      expect(rows, contains(SoilSurprise.wormRows), reason: 'all the way up');
      expect(leans, containsAll([-1, 1]), reason: 'it looks both ways');
      expect(blinked, isTrue);
      expect(rows.last, lessThanOrEqualTo(1), reason: 'and ducks back');
    });

    test('a worm half out ducks from where it is when the trowel comes', () {
      final worm = SoilSurprise(SoilSurpriseKind.worm)
        ..t = SoilSurprise.worm.out / 2;
      final before = worm.rowsShown;
      worm.duck();
      expect(worm.rowsShown, lessThanOrEqualTo(before));
      var last = worm.rowsShown;
      for (; !worm.done; worm.t += 0.02) {
        expect(worm.rowsShown, lessThanOrEqualTo(last), reason: 'only down');
        last = worm.rowsShown;
      }
    });

    test('a pebble arcs out, lands with a hop, glints and fades', () {
      final pebble = SoilSurprise(SoilSurpriseKind.pebble);
      expect(pebble.pebbleAt, ui.Offset.zero, reason: 'out of the hole');
      pebble.t = SoilSurprise.pebble.fly / 2;
      expect(pebble.pebbleAt.dy, lessThan(SoilSurprise.pebbleTo.dy - 3));
      pebble.t = SoilSurprise.pebble.fly + 0.5;
      expect(pebble.pebbleAt, SoilSurprise.pebbleTo, reason: 'lies there');
      final glints = {
        for (var t = 0.0; t < 1; t += 0.05)
          (pebble..t = SoilSurprise.pebble.fly + t).glinting,
      };
      expect(glints, {true, false}, reason: 'it twinkles');
      pebble.t = 0.5;
      expect(pebble.pebbleAlpha, 1);
      pebble.t = pebble.life - 0.05;
      expect(pebble.pebbleAlpha, lessThan(0.5), reason: 'fading');
    });

    test('rare: about one dig in twelve, at most one a sowing', () {
      expect(SoilSurprise.chance, inInclusiveRange(0.04, 0.12));
    });
  });

  group('sowing touches in the jar', () {
    late FakeClock clock;

    TerrariumGame jar({bool reduceMotion = false}) {
      clock = FakeClock(planted);
      return TerrariumGame(
        map: TerrariumMap.planter,
        content: testContent,
        now: clock.call,
        onGardenChanged: (_) {},
        withLitter: false,
      )..reduceMotion = reduceMotion;
    }

    const plot = 'r4c2';
    ui.Offset footOf(TerrariumGame game) => game.map.bed.footOf(plot);

    Future<PlantSprite> sowSeed(TerrariumGame game) async {
      await game.ready();
      expect(
        await game.plantOn(testContent.plant('mushroom'), plot, sow: true),
        isNull,
      );
      await game.ready();
      final seed = game.plantOnPlot(plot)!;
      game.startSowing(seed);
      await game.ready();
      return seed;
    }

    void run(TerrariumGame game, double seconds) {
      for (var t = 0.0; t < seconds; t += 0.02) {
        game.update(0.02);
      }
    }

    testWithGame<TerrariumGame>(
      'the last scoop bites in with a beat of hitstop and a thump',
      jar,
      (game) async {
        await sowSeed(game);
        final effects = game.sowingEffects!;
        run(game, SowingEffects.enterTime + 0.05);
        game.sowTapAt(footOf(game));
        run(game, SowingEffects.digStrike + 0.03);
        expect(effects.holding, 0, reason: 'a plain dig');
        expect(game.thumpOffset, 0);
        run(game, 0.5);
        game.sowTapAt(footOf(game));
        run(game, 0.5);
        game.sowTapAt(footOf(game));
        var held = false, thumped = <int>{};
        for (var t = 0.0; t < 0.6; t += 0.01) {
          game.update(0.01);
          if (effects.holding > 0) held = true;
          thumped.add(game.thumpOffset);
        }
        expect(held, isTrue, reason: 'the last scoop holds a beat');
        expect(thumped, containsAll([2, -1, 1, 0]));
        expect(game.thumpOffset, 0, reason: 'the view comes back to rest');
        expect(game.camera.viewfinder.position.y, game.fit!.cameraTopLeft.dy);
      },
    );

    testWithGame<TerrariumGame>(
      'no hitstop or thump with Reduce Motion',
      () => jar(reduceMotion: true),
      (game) async {
        await sowSeed(game);
        final effects = game.sowingEffects!;
        for (var i = 0; i < Sowing.digs; i++) {
          game.sowTapAt(footOf(game));
          expect(effects.holding, 0);
          expect(game.thumpOffset, 0);
        }
        game.thump();
        expect(game.thumpOffset, 0);
      },
    );

    testWithGame<TerrariumGame>(
      'a dig turns up a worm, once a sowing, with a tap in the finger',
      jar,
      (game) async {
        final surprises = <SoilSurpriseKind>[];
        game.onSowSurprise = surprises.add;
        await sowSeed(game);
        final effects = game.sowingEffects!
          ..nextSurprise = SoilSurpriseKind.worm;
        run(game, SowingEffects.enterTime + 0.05);
        game.sowTapAt(footOf(game));
        run(game, SowingEffects.digStrike + 0.05);
        expect(surprises, [SoilSurpriseKind.worm]);
        expect(effects.surprise?.kind, SoilSurpriseKind.worm);
        run(game, 0.3);
        expect(effects.surprise!.rowsShown, SoilSurprise.wormRows);
        // The trowel's coming: it ducks.
        effects.nextSurprise = SoilSurpriseKind.pebble;
        game.sowTapAt(footOf(game));
        run(game, SoilSurprise.worm.duck + 0.05);
        expect(effects.surprise, isNull, reason: 'gone back down');
        run(game, 0.5);
        expect(surprises, hasLength(1), reason: 'one a sowing');
      },
    );

    testWithGame<TerrariumGame>(
      'once the seed is in, the trowel pats it down by itself with a slam',
      jar,
      (game) async {
        final strikes = <SowTap>[];
        game.onSowStrike = strikes.add;
        final seed = await sowSeed(game);
        final effects = game.sowingEffects!;
        for (var i = 0; i < Sowing.taps; i++) {
          game.sowTapAt(footOf(game));
          run(game, 0.55);
        }
        expect(seed.plant.sown, isFalse, reason: 'the trowel comes over');
        expect(
          game.sowTapAt(footOf(game)),
          SowTap.missed,
          reason: 'a tap does nothing now: watch',
        );
        var held = false;
        final thumped = <int>{};
        final heights = <double>[];
        for (var t = 0.0; t < 2.5; t += 0.01) {
          game.update(0.01);
          if (effects.holding > 0 && seed.plant.sown) held = true;
          thumped.add(game.thumpOffset);
        }
        for (var t = 0.0; t < SowingEffects.patTime; t += 0.01) {
          heights.add(SowingEffects.slamAt(t).dy);
        }
        expect(seed.plant.sown, isTrue, reason: 'patted down, no tap');
        expect(strikes.last, SowTap.covered);
        expect(held, isTrue, reason: 'a beat of hitstop as it slams');
        expect(thumped, contains(3), reason: 'a big thump');
        expect(
          heights.reduce((a, b) => a < b ? a : b),
          lessThanOrEqualTo(-SowingEffects.patSwing),
          reason: 'a big wind-up',
        );
        final shivers = {
          for (var t = 0.4; t < SowingEffects.patStrike - 0.07; t += 0.01)
            SowingEffects.slamAt(t).dx,
        };
        expect(shivers, containsAll([-1.0, 1.0]), reason: 'it trembles');
      },
    );

    testWithGame<TerrariumGame>(
      'a seed picked up with the seed in is patted down by itself',
      jar,
      (game) async {
        final seed = await sowSeed(game);
        for (var i = 0; i < Sowing.taps; i++) {
          game.sowTapAt(footOf(game));
        }
        game.stopSowing();
        expect(seed.plant.sowing, Sowing.taps);
        game.startSowing(seed);
        await game.ready();
        run(game, 2.5);
        expect(seed.plant.sown, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'it watches from beside the hole, clear of the trowel swinging over it',
      jar,
      (game) async {
        final seed = await sowSeed(game);
        final bug = game.critterSprites.first;
        final spots = game.watchSpots(seed.plant.plot);
        expect(spots, isNotEmpty, reason: 'every plot has a spot beside it');
        final goal = bug.wander.goal ?? bug.wander.node;
        expect(goal, spots.first, reason: 'its left side first');
        final at = game.map.node(goal).at;
        expect(
          at.dx,
          lessThan(seed.foot.dx),
          reason: 'clear of the trowel handle and the seed bag, on the right',
        );
        expect(
          (at.dx - seed.foot.dx).abs(),
          greaterThan(26),
          reason: 'beside the hole (its body and the trowel apart)',
        );
        expect((at.dy - seed.foot.dy).abs(), lessThan(16), reason: 'level');
      },
    );

    testWithGame<TerrariumGame>(
      'the nearest bug comes to watch, and cheers as the seed is tucked in',
      jar,
      (game) async {
        final seed = await sowSeed(game);
        final bug = game.critterSprites.first;
        expect(bug.wander.visiting, seed.foot, reason: 'it comes to watch');
        run(game, 4);
        var cheered = false;
        for (var i = 0; i < Sowing.taps; i++) {
          game.sowTapAt(footOf(game));
          for (var t = 0.0; t < 0.6; t += 0.02) {
            game.update(0.02);
            if (bug.wander.cheering != null) {
              expect(seed.plant.sown, isTrue, reason: 'only once tucked in');
              cheered = true;
            }
          }
        }
        for (var t = 0.0; t < 3; t += 0.02) {
          game.update(0.02);
          if (bug.wander.cheering != null) {
            expect(seed.plant.sown, isTrue, reason: 'only once tucked in');
            cheered = true;
          }
        }
        expect(seed.plant.sown, isTrue);
        expect(cheered, isTrue, reason: 'it cheers as it is tucked in');
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
}
