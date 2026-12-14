import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/build_visit.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final placed = DateTime.utc(2026, 12, 13, 9);

/// Things aren't ready at once: the carpenter ant comes in over the rim
/// and builds them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final trampoline = testContent.thing('trampoline')!;
  final ant = testContent.visitor(TerrariumGame.builderId)!;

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

    test('it fades in over the rim, walks to the thing and faces it', () {
      final v = BuildVisit(way: way, site: const Offset(80, 48), speed: 20);
      expect(v.opacity, 0);
      expect(v.frame, startsWith('walk'));
      for (var i = 0; i < 30; i++) {
        v.update(0.1);
      }
      expect(v.opacity, 1);
      for (var i = 0; i < 60; i++) {
        v.update(0.1);
      }
      expect(v.phase, BuildPhase.building);
      expect(v.at, const Offset(40, 50));
      expect(v.left, isFalse);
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
      'placed, it\'s a pile till the carpenter ant has built it',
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
        final builder = game.carpenterAnts.single;
        expect(builder.kind, ant);
        expect(builder.visit.phase, BuildPhase.arriving);

        // It walks over and gets to work.
        for (var t = 0.0; t < 40; t += 1 / 30) {
          game.update(1 / 30);
          if (builder.visit.phase == BuildPhase.building) break;
        }
        expect(builder.visit.phase, BuildPhase.building);

        clock.wind(trampoline.buildTime);
        game.update(1 / 30);
        expect(game.trampoline, isNotNull);
        expect(game.trampoline!.building, isNull);
        expect(built, ['trampoline']);
        expect(builder.visit.phase, BuildPhase.cheering);

        for (var t = 0.0; t < 60 && !builder.visit.done; t += 1 / 30) {
          game.update(1 / 30);
        }
        game.update(1 / 30);
        expect(game.carpenterAnts, isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'opened mid-build, the ant\'s already at it',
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
        expect(game.carpenterAnts.single.visit.phase, BuildPhase.building);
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
      },
    );
  });
}
