import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/seek_puff.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/hide_and_seek.dart';
import 'package:little_critters/world/hiding_spots.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wander.dart';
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

    test('looked for a while, it gives itself away plainer and plainer', () {
      final g = HideAndSeek()..hid();
      // Its tells don't come while your eyes are covered.
      g.update(HideAndSeek.countFor);
      expect(g.takeTells(), isEmpty);
      final firsts = <SeekTell, double>{};
      for (var t = 0.0; t < 40; t += 0.1) {
        g.update(0.1);
        for (final tell in g.takeTells().take(1)) {
          firsts.putIfAbsent(tell, () => g.seekingFor);
        }
      }
      expect(firsts.keys, containsAll(SeekTell.values));
      for (var i = 1; i < SeekTell.values.length; i++) {
        expect(
          firsts[SeekTell.values[i]]!,
          greaterThan(firsts[SeekTell.values[i - 1]]!),
          reason: 'each plainer tell comes later',
        );
      }
      expect(g.hint, SeekTell.peek);
      // Found, the next round starts quiet again.
      g
        ..tap(onIt: true, distance: 0)
        ..update(HideAndSeek.foundFor)
        ..hid()
        ..update(HideAndSeek.countFor);
      expect(g.hint, isNull);
    });

    test('a tell shows its pose and how far aside it goes', () {
      final peek = TellPlay(SeekTell.peek, side: -1);
      expect(peek.drift, 0);
      final out = <double>[];
      while (!peek.done) {
        peek.update(1 / 60);
        out.add(peek.drift);
      }
      expect(out.reduce(math.min), closeTo(-TellPlay.peekOut, 0.5));
      expect(out.last, closeTo(0, 0.5), reason: 'and pops back');
      expect(peek.pose, CritterPose.peek);
      final giggle = TellPlay(SeekTell.giggle)..update(0.1);
      expect(giggle.pose, isIn([CritterPose.giggle0, CritterPose.giggle1]));
      expect(giggle.drift.abs(), 1);
      // With Reduce Motion it holds its tell still.
      final still = TellPlay(SeekTell.giggle, still: true)..update(0.1);
      expect(still.drift, 0);
    });

    test('found, it jumps out into the open, surprised, and lands', () {
      const from = Offset(100, 300), node = Offset(100, 380);
      final to = JumpOut.toward(from, node);
      expect((to - from).distance, JumpOut.reach, reason: 'hops part way');
      final j = JumpOut(from, to);
      expect(j.pose, CritterPose.surprised);
      var highest = 0.0;
      while (!j.done) {
        j.update(1 / 60);
        highest = math.max(highest, j.lift);
      }
      expect(highest, closeTo(JumpOut.height, 0.5));
      expect(j.at, to);
      expect(j.lift, closeTo(0, 1e-9));
    });

    test('asking to play, it plays peekaboo', () {
      final seen = {for (var t = 0.0; t < 4; t += 0.05) Wander.peekaboo(t)};
      expect(seen, {
        CritterPose.coverEyes0,
        CritterPose.coverEyes1,
        CritterPose.happy,
      });
      expect(Wander.peekaboo(1.5, still: true), CritterPose.coverEyes0);
    });

    test('every ladybug stage hides, peeks and giggles; the older ones '
        'cover their eyes', () {
      final bug = testContent.critter('ladybug');
      for (final stage in bug.stages.where((s) => !s.isEgg)) {
        for (final pose in [
          CritterPose.hide,
          CritterPose.peek,
          CritterPose.giggle0,
          CritterPose.giggle1,
        ]) {
          expect(stage.poses, contains(pose), reason: stage.name);
        }
      }
      final baby = bug.stages.firstWhere((s) => s.name == 'baby');
      expect(baby.poses, isNot(contains(CritterPose.coverEyes0)));
      expect(baby.shown(CritterPose.coverEyes1), CritterPose.blink);
      expect(bug.grown.poses, contains(CritterPose.coverEyes1));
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
          expect(c.pose, CritterPose.hide);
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
          expect(c.wander.jumpingOut, isNotNull, reason: 'it jumps out');
          await run(game, JumpOut.lasts + 0.1);
          expect(c.wander.jumpingOut, isNull);
          expect(c.wander.cheering, isNotNull, reason: 'and cheers');
          await run(game, HideAndSeek.foundFor - JumpOut.lasts);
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
      'not found, it gives itself away; a miss stirs what it lands on',
      () => jar(plants: garden),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final tells = <SeekTell>[];
        game.onSeekTell = tells.add;
        expect(await game.startHideAndSeek(), isNull);
        await run(game, HideAndSeek.countFor + 0.2);
        final spot = game.hidingSpot!;
        final plant = spot.behind! as PlantSprite;
        await run(game, 2.2);
        expect(tells, [SeekTell.rustle]);
        expect(plant.rustling, isTrue, reason: 'what it hides behind rustles');
        var peeked = 0.0;
        for (var t = 0.0; t < 26; t += 0.2) {
          await run(game, 0.2);
          if (c.wander.telling?.tell == SeekTell.peek) {
            peeked = math.max(peeked, c.wander.drift.abs());
          }
        }
        expect(tells, containsAll(SeekTell.values));
        expect(peeked, greaterThan(4), reason: 'it peeks out round the side');
        expect(c.wander.hiding, isTrue, reason: 'still to be found');

        // A miss on bare moss puffs; one on a plant rustles it.
        final f = game.fit!;
        final moss =
            [
              for (var y = 300.0; y < 600; y += 9)
                for (var x = 60.0; x < 300; x += 9) Offset(x, y),
            ].firstWhere(
              (p) =>
                  MossEdges.contains(p) &&
                  game.plantAt(p) == null &&
                  (p - spot.foot).distance > HideAndSeek.coolWithin,
            );
        expect(game.seekTap(f.toScreen(moss)), isNot(SeekTap.found));
        await game.ready();
        expect(game.world.children.whereType<SeekPuff>(), isNotEmpty);
        final other = game.plantSprites.firstWhere((p) => !identical(p, plant));
        expect(
          game.seekTap(f.toScreen(other.foot - const Offset(0, 10))),
          isNot(SeekTap.found),
        );
        expect(other.rustling, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'with the garden tended, it asks to play; a game started ends the ask',
      () => jar(
        plants: [
          for (final p in garden)
            Plant(p.type, plot: p.plot, stage: p.stage, mistedAt: arrived),
        ],
      ),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final asks = <Object?>[];
        game.onSeekInvite = asks.add;
        game.inviteSoon();
        await run(game, 1);
        expect(game.seekInviter, isNull, reason: 'not while a tool is out');
        game
          ..invitesOpen = true
          ..inviteSoon();
        await run(game, 1);
        expect(game.allTended, isTrue);
        expect(game.seekInviter, c);
        expect(asks, [c]);
        expect(c.wander.inviting, isTrue);
        expect(CritterPose.seeking, contains(c.pose));
        expect(c.wander.visit(const Offset(100, 400)), isFalse);
        expect(await game.startHideAndSeek(c), isNull);
        expect(game.seekInviter, isNull);
        expect(c.wander.inviting, isFalse);
        expect(asks.last, isNull);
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
