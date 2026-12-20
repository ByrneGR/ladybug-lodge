import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.planter;
  const dt = 1 / 30;

  /// Critters on [nodes] who know each other.
  List<Wander> jarOf(
    List<String> nodes, {
    int seed = 1,
    bool reduceMotion = false,
    bool canFly = false,
    List<ui.Offset> plants = const [],
  }) {
    final out = [
      for (var i = 0; i < nodes.length; i++)
        Wander(
          map: map,
          node: nodes[i],
          random: math.Random(seed * 31 + i),
          reduceMotion: reduceMotion,
          canFly: canFly,
          plants: plants,
          windowX: 88,
        ),
    ];
    for (final w in out) {
      w.others = out;
    }
    return out;
  }

  group('in each other\'s way', () {
    test('it stops short of one standing on its way, waits a beat or steps '
        'aside, and goes on', () {
      var waitedFirst = 0, straightAway = 0;
      for (var seed = 0; seed < 24; seed++) {
        // One stands on the middle node (it's never updated, so it stays);
        // the other walks through it.
        final [walker, stander] = jarOf(['middleWest', 'middle'], seed: seed);
        walker.walkTo('middleEast', pauses: false);
        var waited = false, steppedBeforeWaiting = false;
        var closest = double.infinity;
        for (var t = 0.0; walker.walking && t < 40; t += dt) {
          walker.update(dt);
          final gap = (walker.at - stander.at).distance;
          closest = math.min(closest, gap);
          if (walker.waiting) {
            waited = true;
            // Stopped short of it, not on top of it.
            expect(gap, greaterThan(Wander.keepGap - 1.5), reason: '$seed');
            expect(walker.pose, isNot(isIn(CritterPose.walk)));
          }
          if (!waited && walker.aside.distance > 0.5) {
            steppedBeforeWaiting = true;
          }
        }
        expect(walker.walking, isFalse, reason: 'it gets there ($seed)');
        expect(walker.node, 'middleEast');
        expect(walker.at, map.node('middleEast').at);
        // It went round, never through.
        expect(closest, greaterThan(Wander.minAside - 0.5), reason: '$seed');
        if (waited) waitedFirst++;
        if (steppedBeforeWaiting) straightAway++;
      }
      expect(waitedFirst, greaterThan(0));
      expect(straightAway, greaterThan(0));
    });

    test('two walking toward each other on one edge step aside to pass', () {
      for (var seed = 0; seed < 12; seed++) {
        final [a, b] = jarOf(['middleWest', 'middle'], seed: seed);
        a.walkTo('middle', pauses: false);
        b.walkTo('middleWest', pauses: false);
        var closest = double.infinity;
        for (var t = 0.0; (a.walking || b.walking) && t < 30; t += dt) {
          a.update(dt);
          b.update(dt);
          closest = math.min(closest, (a.at - b.at).distance);
        }
        expect(a.walking || b.walking, isFalse, reason: '$seed');
        expect(
          closest,
          greaterThan(2 * Wander.minAside - 0.5),
          reason: '$seed',
        );
      }
    });

    test('it follows one walking ahead of it rather than passing through', () {
      final [behind, ahead] = jarOf(['middleWest', 'middle'], seed: 3);
      behind.walkTo('middleEast', pauses: false);
      ahead.walkTo('middleEast', pauses: false);
      var closest = double.infinity;
      for (var t = 0.0; t < 20 && behind.walking; t += dt) {
        ahead.update(dt);
        behind.update(dt);
        closest = math.min(closest, (behind.at - ahead.at).distance);
      }
      expect(closest, greaterThan(Wander.minAside - 0.5));
    });

    test(
      'stepping aside never hides its feet behind a hill, or shows them',
      () {
        for (var seed = 0; seed < 4; seed++) {
          final jar = jarOf([
            'leftUpper',
            'middleWest',
            'middle',
            'middleEast',
            'front',
          ], seed: seed);
          for (var t = 0.0; t < 240; t += dt) {
            for (final w in jar) {
              w.update(dt);
              if (w.aside == ui.Offset.zero || !w.walking) continue;
              final base = w.at - w.aside;
              // (A plain check, not expect: this runs every frame, and a
              // reason is built even when it passes.)
              for (final o in map.occluders) {
                if (Wander.hiddenBy(o, w.at) != Wander.hiddenBy(o, base)) {
                  fail(
                    '${o.id} at ${w.at} aside ${w.aside} ${w.node}>${w.goal}',
                  );
                }
              }
            }
          }
        }
      },
    );
  });

  test('a node nearer a held one than restGap is held too', () {
    // Two of the map's nodes close enough that resting on both would crowd.
    final pair = [
      for (final a in map.nodes)
        for (final b in map.nodes)
          if (a != b && (a.at - b.at).distance < Wander.restGap) (a, b),
    ];
    expect(pair, isNotEmpty, reason: 'the map has no such pair to check');
    final (a, b) = pair.first;
    final far = map.nodes.firstWhere(
      (n) => (n.at - a.at).distance > 100 && (n.at - b.at).distance > 100,
    );
    final jar = jarOf([a.id, far.id], seed: 0);
    expect(jar[1].claimed, containsAll([a.id, b.id]));
    expect(jar[1].claimed, isNot(contains(far.id)));
  });

  test('two never rest on the same node: another node, or a little off it', () {
    final plant = map.node('middle').at + const ui.Offset(8, -12);
    for (var seed = 0; seed < 3; seed++) {
      // They all visit the same plant now and then, so they arrive where
      // one may be resting.
      final jar = jarOf(
        ['backLeft', 'middleWest', 'middleEast', 'front'],
        seed: seed,
        canFly: true,
        plants: [plant],
      );
      for (var t = 0.0; t < 600; t += dt) {
        for (final w in jar) {
          w.update(dt);
        }
        for (var i = 0; i < jar.length; i++) {
          for (var j = i + 1; j < jar.length; j++) {
            final a = jar[i], b = jar[j];
            if (a.travelling || b.travelling) continue;
            final gap = (a.at - b.at).distance;
            if (gap < Wander.restGap) {
              fail(
                'seed $seed at ${t.toStringAsFixed(1)}: ${a.node}, $gap apart',
              );
            }
          }
        }
      }
    }
  });

  test('a resting one never sets off for a node another has', () {
    final [a, b] = jarOf(['middleWest', 'middle'], seed: 2);
    // Its node, and any near enough that going there it would crowd them.
    bool near(String id, String to) =>
        (map.node(id).at - map.node(to).at).distance < Wander.keepGap;
    expect(a.claimed, contains('middle'));
    expect(a.claimed.every((id) => near(id, 'middle')), isTrue);
    b.walkTo('middleEast');
    expect(a.claimed, contains('middleEast'));
    expect(a.claimed.every((id) => near(id, 'middleEast')), isTrue);
    for (var i = 0; i < 40; i++) {
      final [c, d] = jarOf(['middleWest', 'middle'], seed: i);
      for (var t = 0.0; !c.travelling && t < 30; t += dt) {
        c.update(dt);
      }
      expect(c.goal, isNot(d.node), reason: '$i');
    }
  });

  group('glancing at each other', () {
    /// For each pair (watcher, passer) and each time they come close: did
    /// the watcher glance at the passer?
    Map<(int, int), List<bool>> passings(List<Wander> jar, double seconds) {
      final out = <(int, int), List<bool>>{};
      final close = <(int, int)>{};
      final looking = <int, bool>{};
      for (var t = 0.0; t < seconds; t += dt) {
        for (var i = 0; i < jar.length; i++) {
          final w = jar[i];
          // Who's close, as it sees them when it moves on.
          for (var j = 0; j < jar.length; j++) {
            if (i == j) continue;
            final d = (w.at - jar[j].at).distance;
            final both = !w.flying && !jar[j].flying;
            if (both && d <= Wander.critterGlanceNear && close.add((i, j))) {
              (out[(i, j)] ??= []).add(false);
            }
            if (!both || d > Wander.critterParted) close.remove((i, j));
          }
          w.update(dt);
          final starts = w.lookingAtCritter && !(looking[i] ?? false);
          looking[i] = w.lookingAtCritter;
          for (var j = 0; j < jar.length; j++) {
            if (starts && identical(w.glancingAt, jar[j])) {
              out[(i, j)]!.last = true;
            }
          }
        }
      }
      return out;
    }

    test('they sometimes glance, rarely, never twice in a row', () {
      var glances = 0, total = 0;
      // (Two seeds see about 70 passings and 17 glances.)
      for (var seed = 0; seed < 2; seed++) {
        final jar = jarOf([
          'leftUpper',
          'middleWest',
          'middle',
          'middleEast',
        ], seed: seed);
        for (final list in passings(jar, 900).values) {
          total += list.length;
          glances += list.where((g) => g).length;
          for (var k = 1; k < list.length; k++) {
            expect(list[k] && list[k - 1], isFalse);
          }
        }
      }
      expect(total, greaterThan(20), reason: 'they pass each other often');
      expect(glances, greaterThan(0));
      expect(glances / total, lessThan(0.4), reason: 'rare');
    });

    test('a glance shows the curious face (or a wink), turned toward '
        'the other', () {
      final jar = jarOf(['middleWest', 'middle', 'middleEast'], seed: 1);
      final faces = <CritterPose>{};
      for (var t = 0.0; t < 900; t += dt) {
        for (final w in jar) {
          w.update(dt);
          // (facing straight out for a beat as it swings round to look)
          if (w.lookingAtCritter &&
              !{
                CritterPose.blink,
                CritterPose.blinkHalf,
                CritterPose.front,
              }.contains(w.pose)) {
            expect(w.pose, anyOf(CritterPose.curious, CritterPose.wink));
            faces.add(w.pose);
            expect(w.walking && !w.pausing, isFalse);
          }
        }
      }
      expect(faces, {CritterPose.curious, CritterPose.wink});
    });

    test('none with Reduce Motion', () {
      for (var seed = 0; seed < 2; seed++) {
        final jar = jarOf(
          ['leftUpper', 'middleWest', 'middle', 'middleEast'],
          seed: seed,
          reduceMotion: true,
        );
        for (var t = 0.0; t < 450; t += dt) {
          for (final w in jar) {
            w.update(dt);
            if (w.lookingAtCritter || w.pose == CritterPose.curious) {
              fail('seed $seed at ${t.toStringAsFixed(1)}: ${w.pose}');
            }
          }
        }
      }
    });
  });

  group('noticing the jar change', () {
    final plant = map.node('middleWest').at + const ui.Offset(-28, -16);

    test('resting, it turns to look at a plant nearby, curious', () {
      final [w] = jarOf(['middleWest'], seed: 1);
      expect(w.facing, Facing.right);
      expect(w.notice(plant), isTrue);
      expect(w.noticing, plant);
      expect(w.turning, isTrue, reason: 'it turns round to look');
      for (var t = 0.0; t < Wander.turnTime; t += dt) {
        w.update(dt);
      }
      expect(w.facing, Facing.left);
      // Surprised for a beat, then curious.
      expect(w.pose, CritterPose.surprised);
      for (var t = 0.0; t < Wander.surprisedFor + dt; t += dt) {
        w.update(dt);
      }
      expect([
        CritterPose.curious,
        CritterPose.blinkHalf,
        CritterPose.blink,
      ], contains(w.pose));
      for (var t = 0.0; t < Wander.noticeFor.$2 + 0.5; t += dt) {
        w.update(dt);
      }
      expect(w.noticing, isNull);
    });

    test('now and then it walks over to see it', () {
      var visits = 0;
      for (var seed = 0; seed < 20; seed++) {
        // Near the plant, but not on the node nearest it.
        final [w] = jarOf(['r3c1Right'], seed: seed);
        w.notice(plant);
        for (var t = 0.0; t < Wander.noticeFor.$2 + 1; t += dt) {
          w.update(dt);
        }
        if (w.visiting == plant) visits++;
      }
      expect(visits, greaterThan(0));
      expect(visits, lessThan(20));
    });

    test('walking, it stops to look, then carries on its way', () {
      final [w] = jarOf(['middleWest'], seed: 1);
      w.walkTo('middleEast', pauses: false);
      for (var t = 0.0; t < 1; t += dt) {
        w.update(dt);
      }
      final from = w.at;
      expect(w.notice(map.node('middle').at + const ui.Offset(0, -24)), isTrue);
      for (var t = 0.0; t < Wander.noticeFor.$1; t += dt) {
        w.update(dt);
        expect(w.at, from, reason: 'it stops to look');
      }
      for (var t = 0.0; w.walking && t < 30; t += dt) {
        w.update(dt);
      }
      expect(w.node, 'middleEast');
    });

    test('not in the air, mid-cheer, far off, or with Reduce Motion', () {
      final [far] = jarOf(['rightEdge']);
      expect(far.notice(plant), isFalse);

      final [cheering] = jarOf(['middleWest']);
      cheering.cheer(toward: Facing.left);
      expect(cheering.notice(plant), isFalse);
      expect(cheering.cheering, isNotNull);

      final [flying] = jarOf(['middleWest'], canFly: true);
      flying.flyTo('east');
      for (var t = 0.0; flying.lift < 4; t += dt) {
        flying.update(dt);
      }
      final route = flying.flight;
      expect(flying.notice(plant), isFalse);
      expect(flying.flight, same(route));

      final [calm] = jarOf(['middleWest'], reduceMotion: true);
      expect(calm.notice(plant), isFalse);
      expect(calm.facing, Facing.right);
    });

    testWithGame<TerrariumGame>(
      'planting near the ladybug, it turns to look',
      // No litter, so any plot near it can be planted without raking.
      () => TerrariumGame(
        content: testContent,
        now: FakeClock(planted).call,
        random: math.Random(2),
        withLitter: false,
      ),
      (game) async {
        await game.ready();
        final mushroom = testContent.plant('mushroom');
        final bug = game.critterSprites.single.wander;
        final bed = game.map.bed;
        final plot = game
            .openSpotsFor(mushroom)
            .reduce(
              (a, b) =>
                  (bed.footOf(a) - bug.at).distance <
                      (bed.footOf(b) - bug.at).distance
                  ? a
                  : b,
            );
        final spot = bed.footOf(plot);
        expect(await game.plantOn(mushroom, plot), isNull);
        expect(bug.noticing, isNotNull);
        expect(
          (bug.noticing! - spot).distance,
          lessThan(MossBed.plotWidth / 2),
        );
      },
    );

    testWithGame<TerrariumGame>(
      'a plant growing near the ladybug, it turns to look',
      () => TerrariumGame(
        content: testContent,
        now: FakeClock(planted).call,
        random: math.Random(2),
        // No litter drifting in to look at instead.
        withLitter: false,
        // Watered before the jar opened: its nub grows into a button
        // within the hour.
        plants: [
          Plant(
            'mushroom',
            plot: Garden.startingPlot,
            plantedAt: planted,
            growth: const Duration(hours: 1),
            wateredAt: planted,
          ),
        ],
      ),
      (game) async {
        await game.ready();
        final bug = game.critterSprites.single.wander;
        final plant = game.plantFeet.single;
        expect((plant - bug.at).distance, lessThan(Wander.noticeRange));
        expect(bug.noticing, isNull);
        await game.skipAhead(const Duration(hours: 1));
        // It's drawn growing up to it, then reaching the button.
        for (var i = 0; i < 40 && game.plantSprites.single.stage == 0; i++) {
          game.update(0.1);
        }
        expect(game.plantSprites.single.stage, greaterThan(0));
        expect(bug.noticing, plant);
      },
    );
  });
}
