import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/build_show.dart';
import 'package:little_critters/scene/ladder.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/build_visit.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/ladder_trip.dart';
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

    test('it skips along the moss, a hop a step, but not with Reduce '
        'Motion', () {
      List<double> lifts({bool still = false}) {
        final v = BuildVisit(
          way: way,
          site: const Offset(80, 48),
          speed: 20,
          still: still,
        );
        return [for (var i = 0; i < 40; i++) (v..update(0.05)).lift];
      }

      final skips = lifts();
      expect(skips.reduce(math.max), greaterThan(1));
      expect(skips.reduce(math.max), lessThanOrEqualTo(BuildVisit.skipHeight));
      expect(skips.where((l) => l < 0.5), isNotEmpty);
      expect(lifts(still: true), everyElement(0));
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
      // 90 rows at its climbing pace.
      expect(up / 30, closeTo(90 / (20 * BuildVisit.climbShare), 0.2));
    });

    test('it steps over the rim at the top, a leg at a time, with a hop, '
        'and back over on the way out', () {
      final v = BuildVisit(
        way: [...climb.take(3), const Offset(16, 110), const Offset(40, 110)],
        site: const Offset(80, 108),
        speed: 20,
        gaits: const [Gait.floor, Gait.climb, Gait.over],
        rung: 9,
      );
      final facing = <bool>{};
      List<String> over() {
        facing.clear();
        final frames = <String>[];
        var hopped = false;
        for (var i = 0; i < 900; i++) {
          v.update(1 / 30);
          if (!v.overRim) {
            if (frames.isNotEmpty) break;
            continue;
          }
          if (frames.isEmpty || frames.last != v.frame) frames.add(v.frame);
          expect(v.climbing, isFalse);
          facing.add(v.left);
          hopped |= v.lift > 1;
        }
        expect(hopped, isTrue);
        return frames;
      }

      // In: its leg up and over, then straddling; it faces the moss.
      expect(over(), ['over1', 'over2']);
      expect(facing, {false});
      while (v.phase == BuildPhase.arriving) {
        v.update(1 / 30);
      }
      v.finish();
      v.update(BuildVisit.cheerFor + 0.01);
      expect(v.phase, BuildPhase.leaving);
      // Out: the same from the moss's side, facing the ladder.
      final out = over();
      expect(out, ['over1', 'over2']);
      expect(facing, {true});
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
      final randy = crew.first.work, chip = crew.last.work;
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
        for (var i = 0; i < 135; i++) {
          final before = v.strikes;
          v.update(1 / 30);
          if (v.strikes > before) at.add(i);
        }
        return at;
      }

      final a = beats(randy, 0), b = beats(chip, 0.5);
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
        fidgets: [
          [(frame: 'scratch', seconds: 0.5)],
        ],
        fidgetEvery: 3,
      );
      expect(loop.frameAt(0.1), 'measure');
      expect(loop.frameAt(0.25), 'mark');
      expect(loop.frameAt(0.4), 'rest');
      expect(loop.frameAt(0.9), 'blink');
      expect(loop.frameAt(1.25), 'scratch');
      expect(loop.beatsBetween(0, 1.5), 2);
    });

    test('its gags take turns, each as long as it takes, with no beat', () {
      const loop = WorkLoop(
        [
          (frame: 'raise', seconds: 0.1),
          (frame: 'windup', seconds: 0.1),
          (frame: 'strike', seconds: 0.1),
          (frame: 'rest', seconds: 0.2),
        ],
        beatFrame: 'strike',
        fidgets: [
          [(frame: 'ouch', seconds: 0.4), (frame: 'blow', seconds: 0.6)],
          [(frame: 'whistle', seconds: 0.3)],
        ],
        fidgetEvery: 2,
      );
      expect(loop.beat, closeTo(0.2, 1e-9), reason: 'the named beat');
      // A loop of work, the thumb gag (a whole second), a loop of work,
      // the whistle, and round again.
      expect(loop.frameAt(0.25), 'strike');
      expect(loop.frameAt(0.6), 'ouch');
      expect(loop.frameAt(1.2), 'blow');
      expect(loop.frameAt(1.55), 'raise');
      expect(loop.frameAt(2.05), 'whistle');
      expect(loop.frameAt(2.35), 'raise', reason: 'round again');
      expect(loop.frameAt(2.3 + 0.25), 'strike');
      expect(loop.frameAt(2.3 + 0.6), 'ouch');
      expect(loop.beatsBetween(0, 2.3), 2, reason: 'no beat in a gag');
      expect(loop.beatsBetween(0, 2.3 * 10), 20);
    });

    test('it takes turns at its jobs, each with its own beat and gags', () {
      const loop = WorkLoop.jobs(
        [
          WorkJob([
            (frame: 'sawback', seconds: 0.2),
            (frame: 'sawpush', seconds: 0.2),
          ], loops: 2),
          WorkJob(
            [
              (frame: 'drill1', seconds: 0.1),
              (frame: 'drillpush', seconds: 0.2),
              (frame: 'drillback', seconds: 0.2),
            ],
            beatFrame: 'drillpush',
            loops: 1,
            fidgets: [
              [(frame: 'drillpeek', seconds: 0.5)],
            ],
            blinkFrame: 'drillblink',
          ),
        ],
        blinkEvery: 3,
        fidgetEvery: 6,
      );
      // Saw, saw, drill (blinking with its drill), saw, saw, the drill's
      // own gag, and round again.
      expect(loop.frameAt(0.1), 'sawback');
      expect(loop.frameAt(0.5), 'sawback');
      expect(loop.frameAt(0.85), 'drill1');
      expect(loop.frameAt(0.95), 'drillpush');
      expect(loop.frameAt(1.2), 'drillblink');
      expect(loop.frameAt(1.35), 'sawback');
      expect(loop.frameAt(2.3), 'drillpeek');
      expect(loop.frameAt(2.65), 'sawback', reason: 'round again');
      expect(loop.beatsBetween(0, 2.6), 5, reason: 'no beat in a gag');
      expect(loop.frames, containsAll(['blink', 'drillpeek', 'drillblink']));
    });

    test('Chip saws a while, then drills a while', () {
      final chip = crew.firstWhere((a) => a.id == 'ant_chip');
      expect(chip.work.jobs.length, greaterThanOrEqualTo(2));
      final seen = {for (var t = 0.0; t < 30; t += 0.05) chip.work.frameAt(t)};
      expect(seen, containsAll(['sawpush', 'drillpush']));
    });

    test('once built, it plays its cheer and holds the last of it', () {
      final v = BuildVisit(
        way: way,
        site: const Offset(80, 48),
        speed: 20,
        there: true,
        cheer: const [
          (frame: 'happy', seconds: 0.5),
          (frame: 'thumbsup', seconds: 0.5),
        ],
      );
      v.finish();
      expect(v.frame, 'happy');
      v.update(0.7);
      expect(v.frame, 'thumbsup');
      v.update(0.6);
      expect(v.frame, 'thumbsup');
    });

    test('each ant works with frames it has, and walks without sliding', () {
      for (final ant in crew) {
        final w = ant.work;
        expect(w.steps.length, greaterThanOrEqualTo(2), reason: ant.id);
        expect(ant.frames, containsAll(w.frames), reason: ant.id);
        for (final s in ant.cheer) {
          expect(ant.frames, contains(s.frame), reason: ant.id);
        }
        expect(
          w.steps.map((s) => s.frame),
          contains(w.steps[w.beatIndex].frame),
        );
        // Comic relief: more than one face at work, and a gag or two.
        expect(
          w.fidgets.length + w.jobs.fold(0, (n, j) => n + j.fidgets.length),
          greaterThanOrEqualTo(2),
          reason: ant.id,
        );
        for (final f in [
          'rest',
          'walk1',
          'walk2',
          'walk3',
          'walk4',
          'happy',
          'climb1',
          'climb2',
          'over1',
          'over2',
        ]) {
          expect(ant.frames, contains(f), reason: ant.id);
        }
        expect(ant.stride, greaterThan(0));
        expect(ant.reach, greaterThan(0));
      }
      // Randy's short and Chip's tall: a pair, not twins.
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
        final ladder = game.ladder!;
        final trip = ladder.trip;
        // Beside the planter, on the floor off its side, its top on the
        // rim, clear of the tool bar (over the front's top rows only).
        expect(
          ladder.foot.dx < 0 || ladder.foot.dx > TerrariumArt.size.width,
          isTrue,
        );
        expect(ladder.top.dy, lessThan(590));
        game.update(0);
        expect(ladder.isMounted, isTrue);
        // They run in from off-screen below, carrying it level overhead
        // between them, their backs to us, Randy at its foot end: it shows
        // over Randy's shoulders and rests on Chip's, the nearer, and
        // they're far enough apart that Chip's head clears Randy's feet.
        expect(trip.phase, TripPhase.carryIn);
        for (final b in builders) {
          expect(b.visit.phase, BuildPhase.arriving);
          expect(b.at.dy, greaterThan(TerrariumArt.roomRect.bottom));
        }
        var lastY = double.infinity;
        while (trip.phase == TripPhase.carryIn) {
          final (randy, chip) = (builders.first, builders.last);
          expect(randy.at.dy, lessThan(chip.at.dy), reason: 'Randy in front');
          expect(randy.at.dy, lessThan(lastY), reason: 'running in');
          lastY = randy.at.dy;
          expect(randy.held!.frame, startsWith('climb'));
          expect(ladder.priority, greaterThan(randy.priority));
          expect(ladder.priority, lessThan(chip.priority));
          expect(
            chip.at.dy - chip.kind.size.height,
            greaterThan(randy.at.dy),
            reason: 'Chip doesn\'t cover Randy',
          );
          expect(ladder.slot.cell, Ladder.cellOf('raise0', left: trip.left));
          game.update(1 / 30);
        }
        // Its foot on the floor, they walk it up and lean it on the rim.
        final shown = <String>{};
        while (trip.phase != TripPhase.up) {
          shown.add(trip.frame);
          game.update(1 / 30);
        }
        expect(shown, containsAll(['raise0', 'raise5', 'raise9', 'lean']));
        // Chip ends up a step back and aside, turned to it, waiting.
        final chipHeld = builders.last.held!;
        expect(chipHeld.frame, 'rest');
        expect(chipHeld.left, trip.left);
        expect(
          (chipHeld.at.dx - ladder.foot.dx).abs(),
          closeTo(LadderTrip.chipAside, 1e-6),
        );
        expect(chipHeld.at.dy, greaterThan(ladder.foot.dy + 30));
        expect(trip.anchor, ladder.foot);
        expect(
          (builders.first.at - ladder.foot).distance,
          lessThan(1),
          reason: 'Randy at its foot',
        );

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
        // Where its story starts them, playing it.
        final show = game.buildShows.single;
        final site = game.beingBuilt!.foot;
        for (final b in builders) {
          final first = show.story.poseOf(b.kind.id, 0, squeeze: show.squeeze)!;
          expect((b.visit.at - (site + first.at)).distance, lessThan(1.5));
          // From the frame it gets there: no flicker of its saw first.
          expect(b.visit.frame, first.frame);
        }
        // It's pinned to when the thing's ready: here, the clock still,
        // they've got to it about as it starts, fitted to the rest of the
        // build.
        final fit = BuildShow.fit(
          show.story,
          trampoline.buildTime.inMilliseconds / 1000 - show.arriveIn,
          seed: show.readyAt.millisecondsSinceEpoch ~/ 1000,
        );
        expect(show.cut.gags, fit.cut.gags);
        expect(show.pace, fit.pace);
        expect(show.timeAt(game.gardenTime, game.playRate), lessThan(1));
        game.update(1 / 30);
        for (final b in builders) {
          expect(b.visit.acting, isNotNull, reason: 'playing its story');
        }
        expect(game.beingBuilt!.building, 'bare', reason: 'its makings on it');
        expect(show.pieces.map((p) => p.piece?.frame), contains('build0'));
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
        // Back down, they take it down and run off with it toward us.
        game.update(1 / 30);
        expect(game.carpenterAnts, hasLength(2));
        expect(trip.phase, isNot(TripPhase.up));
        var ranOut = false;
        for (var t = 0.0; t < 30 && ladder.isMounted; t += 1 / 30) {
          if (trip.phase == TripPhase.carryOut) {
            ranOut = true;
            for (final b in pair) {
              expect(b.held!.frame, startsWith('carry'), reason: 'facing us');
            }
          }
          game.update(1 / 30);
        }
        expect(ranOut, isTrue);
        expect(ladder.isMounted, isFalse);
        expect(game.ladder, isNull);
        game.update(1 / 30);
        expect(game.carpenterAnts, isEmpty);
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
        expect(game.ladder!.trip.phase, TripPhase.up, reason: 'already up');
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
    final (w, h) = (Ladder.size.width.toInt(), Ladder.size.height.toInt());
    expect(image.width, w * Ladder.frames.length);
    expect(image.height, h * 2);
    bool solid(int x, int y) => px[(y * image.width + x) * 4 + 3] > 0;
    final up = Ladder.frames.indexOf('up');
    final origin = Ladder.foot - Ladder.anchor;
    final slant =
        (Ladder.top.dx - Ladder.foot.dx) / (Ladder.foot.dy - Ladder.top.dy);
    expect(Ladder.foot.dy - Ladder.top.dy, Ladder.rung * Ladder.rungs);
    expect(Ladder.top - Ladder.foot, LadderTrip.topFromFoot);
    for (var k = 1; k <= Ladder.rungs; k++) {
      final rise = k * Ladder.rung;
      final x = (Ladder.foot.dx + rise * slant - origin.dx).round();
      final y = (Ladder.foot.dy - rise - origin.dy).round();
      expect(solid(up * w + x, y), isTrue, reason: 'rung $k');
      expect(solid(up * w + x, y + 4), isFalse, reason: 'under rung $k');
      // And mirrored, for the right side.
      expect(
        solid(up * w + w - 1 - x, h + y),
        isTrue,
        reason: 'rung $k, right',
      );
    }
  });

  group('the ladder trip', () {
    LadderTrip trip({bool left = true}) => LadderTrip(
      foot: Ladder.foot,
      offRow: 920,
      pace: 50,
      left: left,
      width: TerrariumArt.size.width,
    );

    test('it\'s carried in, raised and leant on the rim on time', () {
      final t = trip();
      final upIn = t.upIn;
      expect(
        upIn,
        closeTo(
          (920 - Ladder.foot.dy) / 50 +
              LadderTrip.raiseTime +
              LadderTrip.leanTime,
          1e-9,
        ),
      );
      var time = 0.0;
      while (!t.isUp) {
        t.update(1 / 60);
        time += 1 / 60;
        // Chip's always behind Randy, under it.
        final randy = t.hold(0, waiting: true, done: false)!.at;
        final chip = t.hold(1, waiting: true, done: false)!.at;
        expect(chip.dy, greaterThanOrEqualTo(randy.dy));
      }
      expect(time, closeTo(upIn, 1 / 30));
      expect(t.frame, 'up');
      expect(t.hold(1, waiting: true, done: false)!.at, t.chipFrom);
      // Up, their visits have them.
      expect(t.hold(0, waiting: false, done: false), isNull);
      // It stays up till it's taken down.
      t.update(5);
      expect(t.isUp, isTrue);
      t.takeDown();
      while (!t.gone) {
        t.update(1 / 60);
      }
      expect(t.anchor.dy, 920);
    });

    test('beside the right side, it\'s mirrored', () {
      final (l, r) = (trip(), trip(left: false));
      for (var i = 0; i < 200; i++) {
        l.update(1 / 30);
        r.update(1 / 30);
        expect(r.anchor.dx, TerrariumArt.size.width - l.anchor.dx);
        expect(r.frame, l.frame);
      }
    });
  });
}
