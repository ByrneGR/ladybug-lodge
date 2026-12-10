import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/falling_petals.dart';
import 'package:little_critters/scene/layers/pond_life.dart';
import 'package:little_critters/scene/terrarium_game.dart';

TerrariumGame _game() => TerrariumGame(random: math.Random(4));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pond', () {
    testWithGame<TerrariumGame>(
      'glints wink only on its water, spray jumps and falls back',
      _game,
      (game) async {
        await game.ready();
        final pond = game.pondLife;
        expect(pond.pond, isNotEmpty);
        final water = pond.pond.toSet();
        var glints = 0, drops = 0, puffs = 0;
        for (var t = 0.0; t < 30; t += 1 / 30) {
          pond.update(1 / 30);
          for (final g in pond.glints) {
            expect(water, contains(g.at));
            expect(g.at.dy, greaterThanOrEqualTo(PondLife.pondTop));
          }
          for (final s in pond.spray) {
            expect(s.at.dy, lessThanOrEqualTo(s.from.dy + 1));
            expect(s.from.dy - s.at.dy, lessThan(8), reason: 'a little hop');
          }
          glints = math.max(glints, pond.glints.length);
          drops = math.max(drops, pond.spray.length);
          puffs = math.max(puffs, pond.mist.length);
        }
        expect(glints, greaterThan(0));
        expect(drops, greaterThan(0));
        expect(puffs, greaterThan(0));
      },
    );

    testWithGame<TerrariumGame>(
      'sorts just in front of the waterfall\'s rocks',
      _game,
      (game) async {
        await game.ready();
        final rocks = game.map.occluder('waterfall');
        expect(PondLife.footRow, rocks.baseY);
        expect(game.pondLife.priority, Depth.of(rocks.baseY) + 1);
      },
    );

    testWithGame<TerrariumGame>('is still with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      final pond = game.pondLife;
      for (var t = 0.0; t < 5; t += 0.1) {
        pond.update(0.1);
      }
      game.reduceMotion = true;
      for (var t = 0.0; t < 30; t += 0.1) {
        pond.update(0.1);
        expect(pond.glints, isEmpty);
        expect(pond.spray, isEmpty);
        expect(pond.mist, isEmpty);
      }
    });
  });

  group('a petal', () {
    testWithGame<TerrariumGame>(
      'blows in at the window, flutters down to the moss and fades',
      _game,
      (game) async {
        await game.ready();
        final petal = game.petals.drop();
        await game.ready();
        expect(petal.at.dy, closeTo(PetalFall.inRow, 0.01));
        final frames = <int>{};
        var t = 0.0;
        while (!petal.landed && t < 60) {
          petal.update(1 / 30);
          frames.add(petal.frame);
          expect(petal.footY, petal.landAt.dy, reason: 'sorts where it lands');
          t += 1 / 30;
        }
        expect(petal.landed, isTrue);
        expect(frames.length, petalFrames.length, reason: 'it tumbles');
        final rest = petal.at;
        expect(PetalFall.landing.inflate(16).contains(rest), isTrue);
        expect(petal.opacity, 1);
        expect(petal.frame, 0, reason: 'lying flat');
        petal.update(petal.restFor + Petal.fadeFor / 2);
        expect(petal.opacity, inExclusiveRange(0, 1));
        expect(petal.at, rest, reason: 'it lies still');
        petal.update(Petal.fadeFor);
        expect(petal.gone, isTrue);
      },
    );

    testWithGame<TerrariumGame>('comes now and then', _game, (game) async {
      await game.ready();
      var came = 0;
      final seen = <Petal>{};
      for (var t = 0.0; t < 120; t += 0.1) {
        game.petals.update(0.1);
        for (final p in game.petals.petals) {
          if (seen.add(p)) came++;
        }
      }
      expect(came, inInclusiveRange(4, 14));
    });

    testWithGame<TerrariumGame>('none come with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      game.petals.drop();
      game.reduceMotion = true;
      for (var t = 0.0; t < 120; t += 0.1) {
        game.petals.update(0.1);
        expect(game.petals.petals, isEmpty);
      }
    });
  });
}
