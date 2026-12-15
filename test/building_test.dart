import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/ladder.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/build_visit.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;
import 'terrarium_art_test.dart' show pixelsOf;

final placed = DateTime.utc(2026, 12, 13, 9);

/// Things aren't ready at once: the pair of carpenter ants come in up a
/// ladder over the rim and build them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final trampoline = testContent.thing('trampoline')!;
  final crew = [
    for (final id in TerrariumGame.builderIds) testContent.visitor(id)!,
  ];

  group('the rules', () {
    test('a thing takes its build time from when it was placed', () {
      expect(trampoline.buildTime, greaterThan(Duration.zero));
      final t = Thing('trampoline', plot: 'r3c1', placedAt: placed);
      final half = placed.add(trampoline.buildTime ~/ 2);
      expect(t.builtAt(trampoline, placed), isFalse);
      expect(t.buildShare(trampoline, half), closeTo(0.5, 0.01));
      expect(t.buildLeft(trampoline, half), trampoline.buildTime ~/ 2);
      final ready = t.readyAt(trampoline)!;
      expect(t.builtAt(trampoline, ready), isTrue);
      expect(t.buildShare(trampoline, ready), 1);
    });

    test('it shows its build frames in turn, then rest', () {
      expect(trampoline.buildFrames, isNotEmpty);
      final shown = [
        for (var s = 0.0; s < 1; s += 0.05) trampoline.buildFrameAt(s),
      ];
      expect(shown.toSet().toList(), trampoline.buildFrames);
      expect(trampoline.buildFrameAt(1), 'rest');
    });

    test('placedAt is saved; a thing saved before building is built', () {
      final t = Thing('trampoline', plot: 'r3c1', placedAt: placed);
      final back = Thing.fromJson(t.toJson())!;
      expect(back.placedAt, placed);
      final old = Thing.fromJson({'kind': 'trampoline', 'plot': 'r3c1'})!;
      expect(old.placedAt, isNull);
      expect(old.builtAt(trampoline, placed), isTrue);
    });

    test('the bug card says it\'s being built', () {
      final n = Nursling('ladybug', stage: 1, checkedAt: placed);
      expect(
        statNote(
          Stat.happy,
          n,
          null,
          testContent.things,
          placed,
          building: trampoline,
        ),
        "Trampoline's being built",
      );
    });
  });

  group('the visit', () {
    final way = [
      const Offset(0, 100),
      const Offset(0, 50),
      const Offset(40, 50),
    ];

    test('it walks to the thing and faces it', () {
      final v = BuildVisit(way: way, site: const Offset(80, 48), speed: 20);
      expect(v.opacity, 1);
      expect(v.frame, startsWith('walk'));
      for (var i = 0; i < 90; i++) {
        v.update(0.1);
      }
      expect(v.phase, BuildPhase.building);
      expect(v.at, const Offset(40, 50));
      expect(v.left, isFalse);
    });

    // In along the floor, up a ladder of ten rungs, along the moss.
    final climb = [
      const Offset(-60, 200),
      const Offset(0, 200),
      const Offset(0, 110),
      const Offset(40, 110),
    ];
    const gaits = [Gait.floor, Gait.climb];

    test('it climbs the ladder a rung at a time, its back to us, in front '
        'of it', () {
      final v = BuildVisit(
        way: climb,
        site: const Offset(80, 108),
        speed: 20,
        gaits: gaits,
        rung: 9,
      );
      final frames = <String>{};
      var onRung = 0, up = 0;
      for (var i = 0; i < 600 && v.phase == BuildPhase.arriving; i++) {
        v.update(1 / 30);
        if (!v.climbing) {
          if (v.phase == BuildPhase.arriving) {
            expect(v.frame, startsWith('walk'));
          }
          continue;
        }
        frames.add(v.frame);
        expect(v.at.dx, 0);
        expect(v.sortY, greaterThan(200), reason: 'in front of the ladder');
        up++;
        final rise = (200 - v.at.dy) % 9;
        if (rise < 2 || rise > 7) onRung++;
      }
      expect(v.phase, BuildPhase.building);
      expect(frames, {'climb1', 'climb2'});
      // A pull up, a pause: its feet spend most of the climb by a rung.
      expect(onRung / up, greaterThan(0.55));
      // Slower than it walks: 90 rows at its climbing pace.
      expect(up / 30, closeTo(90 / (20 * BuildVisit.climbShare), 0.2));
    });

    test('it goes back down the ladder and scampers off', () {
      final v = BuildVisit(
        way: climb,
        site: const Offset(80, 108),
        speed: 20,
        gaits: gaits,
        there: true,
      );
      v.finish();
      v.update(BuildVisit.cheerFor);
      expect(v.phase, BuildPhase.leaving);
      var climbed = false;
      double? floorAt;
      for (var i = 0; i < 900 && !v.done; i++) {
        v.update(1 / 30);
        climbed |= v.climbing;
        if (climbed && !v.climbing && v.at.dy == 200 && floorAt == null) {
          floorAt = v.at.dx;
          final before = v.at.dx;
          v.update(0.5);
          final pace = (before - v.at.dx) / 0.5;
          expect(pace, closeTo(20 * BuildVisit.scamper, 1));
        }
      }
      expect(climbed, isTrue);
      expect(floorAt, isNotNull);
      expect(v.done, isTrue);
    });

    test('it hammers till it\'s built, cheers, then goes back out', () {
      final v = BuildVisit(
        way: way,
        site: const Offset(80, 48),
        speed: 20,
        there: true,
      );
      final frames = <String>{};
      for (var i = 0; i < 60; i++) {
        v.update(1 / 30);
        frames.add(v.frame);
      }
      expect(frames, containsAll(['raise', 'strike']));
      expect(v.strikes, greaterThan(1));
      v.finish();
      expect(v.frame, 'happy');
      v.update(BuildVisit.hopFor / 2);
      expect(v.lift, greaterThan(0));
      v.update(BuildVisit.cheerFor);
      expect(v.phase, BuildPhase.leaving);
      for (var i = 0; i < 200 && !v.done; i++) {
        v.update(0.1);
      }
      expect(v.done, isTrue);
    });

    test('the second waits, then follows the first in', () {
      final v = BuildVisit(
        way: way,
        site: const Offset(80, 48),
        speed: 20,
        delay: 0.5,
      );
      v.update(0.4);
      expect(v.waiting, isTrue);
      expect(v.opacity, 0);
      expect(v.at, way.first);
      v.update(0.2);
      expect(v.waiting, isFalse);
      expect(v.at, isNot(way.first));
    });

    test('a pair half a loop apart take turns at their beats', () {
      final burl = crew.first.work, chip = crew.last.work;
      List<int> beats(WorkLoop work, double from) {
        final v = BuildVisit(
          way: way,
          site: const Offset(80, 48),
          speed: 20,
          work: work,
          there: true,
          workFrom: from,
        );
        final at = <int>[];
        for (var i = 0; i < 90; i++) {
          final before = v.strikes;
          v.update(1 / 30);
          if (v.strikes > before) at.add(i);
        }
        return at;
      }

      final a = beats(burl, 0), b = beats(chip, 0.5);
      expect(a.length, greaterThan(3));
      expect(b.length, greaterThan(2));
      expect(a.toSet().intersection(b.toSet()), isEmpty);
    });

    test('a work loop blinks now and then, and fidgets with no beat', () {
      const loop = WorkLoop(
        [
          (frame: 'measure', seconds: 0.2),
          (frame: 'mark', seconds: 0.1),
          (frame: 'rest', seconds: 0.2),
        ],
        blinkEvery: 2,
        fidget: 'scratch',
        fidgetEvery: 3,
      );
      expect(loop.frameAt(0.1), 'measure');
      expect(loop.frameAt(0.25), 'mark');
      expect(loop.frameAt(0.4), 'rest');
      expect(loop.frameAt(0.9), 'blink');
      expect(loop.frameAt(1.25), 'scratch');
      expect(loop.beatsBetween(0, 1.5), 2);
    });

    test('each ant works with frames it has, and walks without sliding', () {
      for (final ant in crew) {
        final w = ant.work;
        expect(w.steps.length, greaterThanOrEqualTo(2), reason: ant.id);
        for (final s in w.steps) {
          expect(ant.frames, contains(s.frame), reason: ant.id);
        }
        if (w.blinkEvery > 0) expect(ant.frames, contains('blink'));
        if (w.fidget case final f?) expect(ant.frames, contains(f));
        for (final f in [
          'rest',
          'walk1',
          'walk2',
          'walk3',
          'walk4',
          'happy',
          'climb1',
          'climb2',
        ]) {
          expect(ant.frames, contains(f), reason: ant.id);
        }
        expect(ant.stride, greaterThan(0));
        expect(ant.reach, greaterThan(0));
      }
      // Burl's short and Chip's tall: a pair, not twins.
      expect(crew.last.size.height, greaterThan(crew.first.size.height));
    });

    test('with Reduce Motion it doesn\'t swing or hop', () {
      final v = BuildVisit(
        way: way,
        site: const Offset(80, 48),
        speed: 20,
        there: true,
        still: true,
      );
      for (var i = 0; i < 60; i++) {
        v.update(1 / 30);
        expect(v.frame, 'rest');
      }
      v.finish();
      v.update(BuildVisit.hopFor / 2);
      expect(v.lift, 0);
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Garden> gardens;

    TerrariumGame jar({List<Thing> things = const []}) {
      clock = FakeClock(placed);
      gardens = [];
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        things: things,
        nursery: Nursery([
          Nursling('ladybug', stage: 1, checkedAt: placed, arrivedAt: placed),
        ]),
        now: clock.call,
        random: math.Random(3),
        onGardenChanged: gardens.add,
      );
    }

    testWithGame<TerrariumGame>(
      'placed, it\'s a pile till the carpenter ants have built it',
      () => jar(),
      (game) async {
        await game.ready();
        final built = <String>[];
        game.onThingBuilt = (k) => built.add(k.id);
        final plot = game.openSpotsFor(trampoline).first;
        expect(await game.placeOn(trampoline, plot), isNull);
        expect(gardens.last.things.single.placedAt, isNotNull);
        expect(game.trampoline, isNull);
        expect(game.beingBuilt!.building, 'build0');
        final builders = game.carpenterAnts;
        expect([for (final b in builders) b.kind], crew);
        // It stays up while they come (not taken down as they load).
        for (var i = 0; i < 5; i++) {
          game.update(1 / 30);
        }
        final ladder = game.ladder!;
        expect(ladder.goingAway, isFalse);
        // Beside the planter, on the floor off its side, its top on the
        // rim, clear of the tool bar (over the front's top rows only).
        expect(
          ladder.foot.dx < 0 || ladder.foot.dx > TerrariumArt.size.width,
          isTrue,
        );
        expect(ladder.top.dy, lessThan(590));
        game.update(0);
        expect(ladder.isMounted, isTrue);
        for (final b in builders) {
          expect(b.visit.phase, BuildPhase.arriving);
          // From off-screen, along the floor to the ladder's foot.
          expect(b.visit.at.dy, ladder.foot.dy);
          expect(
            b.visit.at.dx < TerrariumArt.roomRect.left ||
                b.visit.at.dx > TerrariumArt.roomRect.right,
            isTrue,
          );
        }

        // They climb the ladder, walk over, one each side of it, and get
        // to work.
        bool working() =>
            builders.every((b) => b.visit.phase == BuildPhase.building);
        var climbed = false;
        for (var t = 0.0; t < 40 && !working(); t += 1 / 30) {
          game.update(1 / 30);
          for (final b in builders) {
            if (!b.visit.climbing) continue;
            climbed = true;
            final along =
                (ladder.foot.dy - b.visit.at.dy) /
                (ladder.foot.dy - ladder.top.dy);
            final x = ladder.foot.dx + (ladder.top.dx - ladder.foot.dx) * along;
            expect(b.visit.at.dx, closeTo(x, 1e-6), reason: 'on the ladder');
            expect(
              b.visit.left,
              ladder.top.dx < ladder.foot.dx,
              reason: 'facing the planter',
            );
            expect(b.priority, greaterThan(ladder.priority));
          }
        }
        expect(climbed, isTrue);
        expect(working(), isTrue);
        final site = game.beingBuilt!.foot.dx;
        expect(builders.first.visit.at.dx, lessThan(site));
        expect(builders.last.visit.at.dx, greaterThan(site));
        expect(builders.first.visit.left, isFalse);
        expect(builders.last.visit.left, isTrue);
        final pair = [...builders];

        clock.wind(trampoline.buildTime);
        game.update(1 / 30);
        expect(game.trampoline, isNotNull);
        expect(game.trampoline!.building, isNull);
        expect(built, ['trampoline']);
        for (final b in pair) {
          expect(b.visit.phase, BuildPhase.cheering);
        }

        for (
          var t = 0.0;
          t < 60 && !pair.every((b) => b.visit.done);
          t += 1 / 30
        ) {
          game.update(1 / 30);
        }
        game.update(1 / 30);
        expect(game.carpenterAnts, isEmpty);
        // Then the ladder's taken down.
        expect(game.ladder, isNull);
        for (var t = 0.0; t < 1 && ladder.isMounted; t += 1 / 30) {
          game.update(1 / 30);
        }
        expect(ladder.isMounted, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'opened mid-build, the ants are already at it',
      () {
        final game = jar(
          things: [Thing('trampoline', plot: 'r3c1', placedAt: placed)],
        );
        clock.wind(trampoline.buildTime ~/ 2);
        return game;
      },
      (game) async {
        await game.ready();
        expect(game.trampoline, isNull);
        expect(game.beingBuilt, isNotNull);
        expect(game.carpenterAnts, hasLength(2));
        expect(game.ladder!.opacity, 1, reason: 'already up');
        for (final a in game.carpenterAnts) {
          expect(a.visit.phase, BuildPhase.building);
        }
      },
    );

    testWithGame<TerrariumGame>(
      'a thing built while the jar was closed is just there',
      () {
        final game = jar(
          things: [Thing('trampoline', plot: 'r3c1', placedAt: placed)],
        );
        clock.wind(const Duration(hours: 1));
        return game;
      },
      (game) async {
        await game.ready();
        expect(game.trampoline, isNotNull);
        expect(game.carpenterAnts, isEmpty);
        expect(game.ladder, isNull);
      },
    );
  });

  test('its rungs are where a climbing ant\'s feet stop', () async {
    final (image, px) = await pixelsOf('assets/images/${Ladder.sheet}');
    expect(image.width, Ladder.size.width * 2);
    bool solid(int x, int y) => px[(y * image.width + x) * 4 + 3] > 0;
    final slant =
        (Ladder.top.dx - Ladder.foot.dx) / (Ladder.foot.dy - Ladder.top.dy);
    expect(Ladder.foot.dy - Ladder.top.dy, Ladder.rung * Ladder.rungs);
    for (var k = 1; k <= Ladder.rungs; k++) {
      final rise = k * Ladder.rung;
      final x = (Ladder.foot.dx + rise * slant - Ladder.origin.dx).round();
      final y = (Ladder.foot.dy - rise - Ladder.origin.dy).round();
      expect(solid(x, y), isTrue, reason: 'rung $k');
      expect(solid(x, y + 4), isFalse, reason: 'under rung $k');
      // And mirrored, for the right side.
      expect(solid(image.width - 1 - x, y), isTrue, reason: 'rung $k, right');
    }
  });
}
