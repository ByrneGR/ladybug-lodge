import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/hide_and_seek.dart';
import 'package:little_critters/world/hiding_spots.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/stats.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 19, 9);

/// Hide and seek (`docs/hide-and-seek-plan.md`): its rules, where a bug
/// can hide, and a game in the jar.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the rules', () {
    test('it counts with your eyes covered, hides, and is looked for', () {
      final g = HideAndSeek();
      expect(g.phase, SeekPhase.counting);
      expect(g.eyesCovered, isTrue);
      expect(g.counting, 3);
      expect(g.wantsHiding, isTrue);
      expect(g.tap(onIt: true, distance: 0), isNull, reason: 'eyes covered');
      g.update(HideAndSeek.countFor + 0.1);
      expect(g.phase, SeekPhase.counting, reason: 'not hidden yet');
      g.hid();
      g.update(0.01);
      expect(g.phase, SeekPhase.seeking);
      expect(g.eyesCovered, isFalse);
    });

    test('a miss says how near; a find ends the round', () {
      final g = HideAndSeek()
        ..hid()
        ..update(HideAndSeek.countFor);
      expect(g.tap(onIt: false, distance: 10), SeekTap.warm);
      expect(g.tap(onIt: false, distance: 70), SeekTap.cool);
      expect(g.tap(onIt: false, distance: 400), SeekTap.cold);
      expect(g.phase, SeekPhase.seeking, reason: 'misses cost nothing');
      expect(g.tap(onIt: true, distance: 400), SeekTap.found);
      expect(g.phase, SeekPhase.found);
      expect(g.finds, 1);
      g.update(HideAndSeek.foundFor);
      expect(g.phase, SeekPhase.counting);
      expect(g.round, 1);
      expect(g.wantsHiding, isTrue);
    });

    test('every round found wins; each round hides it deeper', () {
      final g = HideAndSeek();
      for (var r = 0; r < g.rounds; r++) {
        expect(g.band, HideAndSeek.bandFor(r));
        g
          ..hid()
          ..update(HideAndSeek.countFor)
          ..tap(onIt: true, distance: 0)
          ..update(HideAndSeek.foundFor);
      }
      expect(g.phase, SeekPhase.done);
      expect(g.won, isTrue);
      for (var r = 1; r < HideAndSeek.bands.length; r++) {
        expect(
          HideAndSeek.bandFor(r).$1,
          greaterThan(HideAndSeek.bandFor(r - 1).$1),
        );
      }
      expect(HideAndSeek.stat, Stat.friends);
    });

    test('stopped, it ends unwon', () {
      final g = HideAndSeek()..stop();
      expect(g.phase, SeekPhase.done);
      expect(g.won, isFalse);
    });
  });

  group('hiding spots', () {
    PixelMask solid(int w, int h) =>
        PixelMask(w, h, Uint8List(w * h)..fillRange(0, w * h, 1));

    test('masks read a cell\'s opaque pixels, and mirror', () {
      // A 3 x 2 image: only its top-left pixel opaque.
      final rgba = Uint8List(3 * 2 * 4);
      rgba[3] = 255;
      final m = PixelMask.fromRgba(rgba, 3, const Rect.fromLTWH(0, 0, 3, 2));
      expect(m.count, 1);
      expect(m.at(0, 0), isTrue);
      expect(m.mirrored().at(2, 0), isTrue);
      expect(m.at(5, 5), isFalse);
    });

    test('coverage counts only what sorts in front, and who hides it most', () {
      final bug = solid(4, 4);
      // Its feet at (10, 10), its frame (8, 6) to (12, 10); a cover over
      // its left half.
      final left = Cover(solid(2, 4), const Offset(8, 6), 11, owner: 'fern');
      final c = HidingSpots.coverage(
        bug,
        const Offset(2, 4),
        const Offset(10, 10),
        10,
        [left],
      );
      expect(c.share, 0.5);
      expect(c.behind, 'fern');
      final behind = Cover(solid(2, 4), const Offset(8, 6), 9, owner: 'back');
      final none = HidingSpots.coverage(
        bug,
        const Offset(2, 4),
        const Offset(10, 10),
        10,
        [behind],
      );
      expect(none.share, 0);
      expect(none.behind, isNull);
    });

    test('a spot in the round\'s band, else the nearest, else none', () {
      HidingSpot at(double covered) => HidingSpot(
        foot: Offset(covered, 0),
        facing: Facing.right,
        covered: covered,
      );
      final random = math.Random(1);
      for (var i = 0; i < 20; i++) {
        final s = HidingSpots.pick(
          [at(0.55), at(0.7), at(0.98)],
          (0.6, 0.75),
          random,
        )!;
        expect(s.covered, 0.7);
      }
      expect(
        HidingSpots.pick([at(0.55), at(0.98)], (0.85, 0.95), random)!.covered,
        0.98,
      );
      expect(HidingSpots.pick([at(0.3)], (0.6, 0.75), random), isNull);
    });
  });

  test('a game found every time is saved as the nursling\'s last', () {
    final n = Nursling(
      'ladybug',
      stage: 3,
      checkedAt: arrived,
      arrivedAt: arrived,
    ).sought(arrived, Stat.friends);
    expect(n.stats.blocks(Stat.friends), 2);
    expect(n.seekRested(arrived, HideAndSeek.rest), isFalse);
    expect(
      n.seekRested(arrived.add(HideAndSeek.rest), HideAndSeek.rest),
      isTrue,
    );
    final back = Nursery.fromJson(Nursery([n]).toJson())!.critters.single;
    expect(back.seekAt, arrived);
    expect(back.stats.of(Stat.friends), 2);
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> nurseries;

    TerrariumGame jar({List<Plant> plants = const []}) {
      clock = FakeClock(arrived);
      nurseries = [];
      return TerrariumGame(
        content: testContent,
        plants: plants,
        nursery: Nursery([
          Nursling(
            'ladybug',
            stage: 3,
            checkedAt: arrived,
            arrivedAt: arrived,
            fedUntil: arrived.add(const Duration(days: 1)),
          ),
        ]),
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: nurseries.add,
      )..seekRandom = math.Random(5);
    }

    const garden = [
      Plant('fern', plot: 'r7c2', stage: 4),
      Plant('fern', plot: 'r6c1', stage: 4),
      Plant('fittonia', plot: 'r6c3', stage: 3),
      Plant('fern', plot: 'r5c2', stage: 4),
    ];

    /// Steps the game [seconds] in fifths of a second, letting its masks
    /// load as it goes.
    Future<void> run(TerrariumGame game, double seconds) async {
      for (var t = 0.0; t < seconds; t += 0.2) {
        game.update(0.2);
        await Future<void>.delayed(Duration.zero);
      }
    }

    testWithGame<TerrariumGame>(
      'the bug hides behind the plants, is found three times and is friendlier',
      () => jar(plants: garden),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        var ended = <bool>[];
        game.onSeekEnded = (_, {required won, required filled}) =>
            ended = [won, filled];
        expect(await game.startHideAndSeek(), isNull);
        final g = game.hideAndSeek!;
        expect(game.seeker, c);
        expect(g.eyesCovered, isTrue);
        expect(
          c.wander.visit(const Offset(100, 400)),
          isFalse,
          reason: 'no habits mid-game',
        );
        final spots = <Offset>[];
        for (var round = 0; round < g.rounds; round++) {
          await run(game, HideAndSeek.countFor + 0.2);
          expect(g.phase, SeekPhase.seeking, reason: 'round $round');
          final spot = game.hidingSpot!;
          spots.add(spot.foot);
          expect(spot.covered, greaterThanOrEqualTo(HidingSpots.leastCovered));
          expect(spot.behind, isA<PlantSprite>(), reason: 'behind a plant');
          expect(c.at, spot.foot);
          expect(c.wander.hiding, isTrue);
          expect(c.pose, CritterPose.crouch);
          // Far off: cold, and still hidden.
          final f = game.fit!;
          expect(
            game.seekTap(f.toScreen(spot.foot + const Offset(0, -200))),
            SeekTap.cold,
          );
          expect(c.wander.hiding, isTrue);
          // On what it hides behind: found.
          final plant = spot.behind! as PlantSprite;
          expect(
            game.seekTap(f.toScreen(plant.foot - const Offset(0, 20))),
            SeekTap.found,
          );
          expect(c.wander.hiding, isFalse);
          await run(game, HideAndSeek.foundFor + 0.1);
        }
        expect(spots[1], isNot(spots[0]));
        expect(spots[2], isNot(spots[1]));
        expect(game.hideAndSeek, isNull);
        expect(c.wander.inGame, isFalse);
        expect(ended, [true, true]);
        expect(game.nurslingOf(c)!.stats.blocks(Stat.friends), 2);
        expect(nurseries.last.critters.single.seekAt, isNotNull);

        // Again at once: it plays, but fills nothing till it's rested.
        expect(await game.startHideAndSeek(), isNull);
        for (var round = 0; round < HideAndSeek.defaultRounds; round++) {
          await run(game, HideAndSeek.countFor + 0.2);
          final at = game.fit!.toScreen(c.at - const Offset(0, 10));
          expect(game.seekTap(at), SeekTap.found);
          await run(game, HideAndSeek.foundFor + 0.1);
        }
        expect(ended, [true, false]);
        expect(game.nurslingOf(c)!.stats.blocks(Stat.friends), 2);
      },
    );

    testWithGame<TerrariumGame>(
      'every spot it picks is on screen and clear of the walls; stopped '
      'mid-game it goes back to its day, filling nothing',
      () => jar(plants: garden),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final spots = await game.hidingSpotsFor(c);
        expect(spots.where((s) => s.covered >= 0.6), isNotEmpty);
        final v = game.fit!.visible;
        for (final s in spots) {
          expect(v.contains(s.foot), isTrue, reason: '$s');
          expect(game.map.occluders.any((o) => o.contains(s.foot)), isFalse);
        }
        expect(await game.startHideAndSeek(), isNull);
        await run(game, 1);
        game.stopHideAndSeek();
        expect(game.hideAndSeek, isNull);
        expect(c.wander.inGame, isFalse);
        expect(c.wander.hiding, isFalse);
        expect(game.nurslingOf(c)!.stats.blocks(Stat.friends), 1);
      },
    );
  });
}
