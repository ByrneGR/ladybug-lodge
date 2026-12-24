import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/thing_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/build_visit.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terraces.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/things.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final placed = DateTime.utc(2026, 12, 21, 9);

/// The waterfall: a thing that stands only against a terrace wall, its
/// water running once it's built, its pool closed to walking
/// (`docs/waterfall-plan.md`, phase 2).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final waterfall = testContent.thing('waterfall')!;
  const map = TerrariumMap.planter;
  final bed = map.bed;
  final wallSpots = [
    for (final p in bed.plots)
      if (p.wallNext != null) p.id,
  ];

  test('its builders go round the water leaving, not through it', () {
    final story = waterfall.story!;
    final way = [
      const Offset(10, 600),
      const Offset(10, 560),
      const Offset(137, 499),
    ];
    for (final site in [
      for (final id in ['r5c1', 'r5c2']) bed.siteOf(waterfall, id),
    ]) {
      final water = waterfall.waterAt(site)!;
      for (final id in TerrariumGame.builderIds) {
        // In by the paths to its spot, and on to where the story starts it.
        final visit = BuildVisit(
          way: [
            ...way,
            site + const Offset(-60, 4),
            site + story.poseOf(id, 0)!.at,
          ],
          site: site,
          speed: 40,
          water: water,
          there: true,
        )..acting = story.poseOf(id, story.seconds);
        expect(water.contains(visit.at), isFalse, reason: id);
        visit.finish();
        var last = visit.at;
        for (var t = 0.0; t < 40 && !visit.done; t += 1 / 30) {
          visit.update(1 / 30);
          expect((visit.at - last).distance, lessThan(3), reason: '$id at $t');
          expect(
            water.deflate(0.5).contains(visit.at),
            isFalse,
            reason: '$id at $t, ${visit.at}',
          );
          last = visit.at;
        }
        expect(visit.done, isTrue, reason: id);
        expect(visit.at, way.first);
      }
    }
  });

  group('the content', () {
    test('it goes against a wall, has running water and a pool', () {
      expect(waterfall.againstWall, isTrue);
      expect(waterfall.flows, isTrue);
      expect(waterfall.flowFrames, hasLength(6));
      expect(waterfall.buildFrames, hasLength(3));
      expect(waterfall.price, greaterThan(0));
      final pool = waterfall.pool!;
      final canvas = Offset.zero & waterfall.size;
      expect(canvas.contains(pool.middle), isTrue);
      expect(waterfall.inPool(pool.middle), isTrue);
      expect(waterfall.inPool(Offset.zero), isFalse);
      // Bugs don't play in it yet, so none wants one for its stat.
      expect(waterfall.playable, isFalse);
      expect(testContent.thing('trampoline')!.playable, isTrue);
    });

    test('its sheet has every frame, side by side', () async {
      final bytes = File('assets/images/things/waterfall.png')
          .readAsBytesSync();
      final image = (await (await instantiateImageCodec(
        bytes,
      )).getNextFrame()).image;
      expect(image.width, waterfall.size.width * waterfall.frames.length);
      expect(image.height, waterfall.size.height);
    });
  });

  group('the wall spots', () {
    test('four pairs of plots right under a wall, side by side', () {
      expect(wallSpots, ['r3c1', 'r3c2', 'r5c1', 'r5c2']);
      for (final id in wallSpots) {
        final p = bed.plot(id), next = bed.plot(p.wallNext!);
        expect(next.foot.dy, p.foot.dy);
        expect(next.terrace, p.terrace);
        expect(next.foot.dx, greaterThan(p.foot.dx));
        expect(bed.plotsFor(waterfall, id), [id, next.id]);
        expect(p.wallBase, lessThan(p.foot.dy));
        expect(p.foot.dy - p.wallBase!, lessThan(45), reason: id);
      }
    });

    test('on each, it stays inside the planter and clear of the stairs', () {
      // The stairs (left, top, right, bottom: `STAIRS` in build_planter.py).
      const stairs = [
        Rect.fromLTRB(282, 268, 328, 302),
        Rect.fromLTRB(20, 393, 67, 428),
      ];
      for (final id in wallSpots) {
        final box =
            (bed.siteOf(waterfall, id) - waterfall.foot) & waterfall.size;
        expect(box.left, greaterThan(14), reason: id);
        expect(box.right, lessThan(338), reason: id);
        for (final s in stairs) {
          expect(box.overlaps(s), isFalse, reason: '$id and $s');
        }
      }
    });

    test('it covers only its own two plots, not the plants beside them', () {
      for (final id in wallSpots) {
        final own = bed.plotsFor(waterfall, id);
        final box =
            (bed.siteOf(waterfall, id) - waterfall.foot) & waterfall.size;
        for (final p in bed.plots) {
          if (own.contains(p.id) || p.foot.dy != bed.footOf(id).dy) continue;
          expect(box.overlaps(p.patch), isFalse, reason: '$id over ${p.id}');
          final fittonia = testContent.plant('fittonia');
          final plant = (p.foot - fittonia.foot) & fittonia.size;
          expect(box.overlaps(plant), isFalse, reason: '$id over ${p.id}');
        }
      }
    });

    test('it needs both its plots free; a plant needs just its own', () {
      expect(bed.whyNot(waterfall, 'r5c2', {'r5c3'}), isNotNull);
      expect(bed.whyNot(waterfall, 'r5c2', {'r5c2'}), isNotNull);
      expect(bed.whyNot(waterfall, 'r5c2', {'r5c1', 'r6c3'}), isNull);
      final fern = testContent.plant('fern');
      expect(bed.plotsFor(fern, 'r5c2'), ['r5c2']);
      expect(bed.whyNot(fern, 'r5c2', {'r5c3'}), isNull);
    });

    test('a finger picks the pair under it, one that fits first', () {
      String? near(String plot, {Set<String> taken = const {}}) => bed.spotNear(
        waterfall,
        bed.footOf(plot),
        fits: (id) => bed.canPlace(waterfall, id, taken),
      );
      expect(near('r5c1'), 'r5c1');
      expect(near('r5c3'), 'r5c2');
      expect(near('r5c2', taken: {'r5c1'}), 'r5c2');
      expect(near('r5c2', taken: {'r5c3'}), 'r5c1');
      // Away from the walls, the plot itself, to say why not.
      expect(near('r7c2'), 'r7c2');
    });

    test('a save with a plant on one of its plots moves it to two free', () {
      Garden settle(List<Plant> plants, List<Thing> things) =>
          Garden(plants, things: things).settled(
            bed,
            (id) => testContent.plants.where((p) => p.id == id).firstOrNull,
            thingOf: testContent.thing,
          );
      final fern = Plant('fern', plot: 'r5c2', plantedAt: placed);
      // On what was its one plot before it took two.
      final old = settle([fern], const [Thing('waterfall', plot: 'r5c3')]);
      expect(wallSpots, contains(old.things.single.plot));
      expect(
        bed.plotsFor(waterfall, old.things.single.plot),
        isNot(contains('r5c2')),
      );
      // It never lands on another thing's plot.
      final both = settle(
        [fern],
        const [
          Thing('waterfall', plot: 'r5c2'),
          Thing('trampoline', plot: 'r3c1'),
        ],
      );
      expect([for (final t in both.things) t.plot], ['r3c2', 'r3c1']);
    });

    test('it goes only on a wall spot, once the terrace behind is open', () {
      expect(bed.whyNot(waterfall, 'r4c1', {}), 'It goes against a wall');
      expect(bed.whyNot(waterfall, 'r6c2', {}), 'It goes against a wall');
      expect(bed.whyNot(waterfall, 'r5c2', {}), isNull);
      // The front terrace alone: the middle, behind the lower wall, isn't.
      expect(
        bed.whyNot(waterfall, 'r5c2', {}, open: 1),
        Terraces.lockedNote(1),
      );
      expect(bed.whyNot(waterfall, 'r5c2', {}, open: 2), isNull);
      expect(
        bed.whyNot(waterfall, 'r3c2', {}, open: 2),
        Terraces.lockedNote(2),
      );
      expect(bed.whyNot(waterfall, 'r3c2', {}, open: 3), isNull);
      expect(bed.openSpots(waterfall, {}, open: 2), ['r5c1', 'r5c2']);
      // A plant still goes anywhere.
      final fern = testContent.plant('fern');
      expect(bed.whyNot(fern, 'r5c1', {}, open: 1), isNull);
    });
  });

  group('closed path nodes', () {
    test('wherever it stands, every open node is still in reach', () {
      for (final id in wallSpots) {
        final at = bed.siteOf(waterfall, id) - waterfall.foot;
        final shut = map.closing({
          for (final n in map.nodes)
            if (waterfall.inPool(n.at - at, margin: TerrariumGame.poolMargin))
              n.id,
        });
        expect(shut.closed, isNotEmpty);
        for (final n in shut.openNodes) {
          expect(
            shut.route('front', n.id),
            isNotNull,
            reason: '${n.id} by $id',
          );
        }
        // The plants beside it can be eaten from both sides.
        final own = bed.plotsFor(waterfall, id);
        for (final p in bed.plots) {
          if (own.contains(p.id)) continue;
          for (final side in PlantSide.values) {
            final node = map.spotNode(p.id, side);
            if (node == null) continue;
            expect(shut.isOpen(node.id), isTrue, reason: '${node.id} by $id');
          }
        }
      }
    });

    test('no route leads into one; a bug on one can walk off it', () {
      final shut = map.closing({'r5c2Left'});
      expect(shut.isOpen('r5c2Left'), isFalse);
      expect(shut.openNodes.any((n) => n.id == 'r5c2Left'), isFalse);
      expect(shut.route('lowLane', 'r5c2Left'), isNull);
      expect(shut.route('r5c2Left', 'lowLane'), isNotNull);
      expect(map.route('lowLane', 'r5c2Left'), isNotNull);
    });
  });

  group('in the jar', () {
    late FakeClock clock;

    TerrariumGame jar({List<Thing> things = const []}) {
      clock = FakeClock(placed);
      return TerrariumGame(
        content: testContent,
        plants: const [],
        things: things,
        nursery: Nursery([
          Nursling('ladybug', stage: 1, checkedAt: placed, arrivedAt: placed),
        ]),
        now: clock.call,
        random: math.Random(3),
        wallet: const Wallet(500),
      );
    }

    ThingSprite of(TerrariumGame game) =>
        game.thingSprites.firstWhere((t) => t.kind.id == 'waterfall');

    testWithGame<TerrariumGame>(
      'built, its pool is closed to walking and its water runs',
      () => jar(things: [const Thing('waterfall', plot: 'r5c2')]),
      (game) async {
        await game.ready();
        final w = of(game);
        expect(w.flowing, isTrue);
        final shut = game.walkMap.closed;
        expect(shut, containsAll(['r5c2Right', 'r5c3Left']));
        // The lane in front of it stays open.
        expect(shut, isNot(contains('lowLane')));
        for (final id in shut) {
          final at = map.node(id).at - w.topLeft;
          expect(
            waterfall.inPool(at, margin: TerrariumGame.poolMargin),
            isTrue,
          );
        }
        for (final c in game.critterSprites) {
          expect(identical(c.wander.map, game.walkMap), isTrue);
        }
        // Round the pool, not through it.
        final route = game.walkMap.route('lowLaneWest', 'lowLaneEast')!;
        expect(route.toSet().intersection(shut), isEmpty);
        final cells = <int>{};
        for (var i = 0; i < 12; i++) {
          game.update(1 / ThingKind.flowRate);
          cells.add(w.slot.cell);
        }
        expect(cells, hasLength(waterfall.flowFrames.length));
        expect(cells, isNot(contains(waterfall.cellOf('rest'))));
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion its water holds still',
      () => jar(things: [const Thing('waterfall', plot: 'r5c1')]),
      (game) async {
        await game.ready();
        game.reduceMotion = true;
        for (var i = 0; i < 6; i++) {
          game.update(1 / ThingKind.flowRate);
          expect(of(game).slot.cell, waterfall.cellOf('rest'));
        }
      },
    );

    testWithGame<TerrariumGame>(
      'placed, it\'s built dry, then fills, and only then is its pool closed',
      () => jar(),
      (game) async {
        await game.ready();
        game.openTerraces = 2;
        final built = <String>[];
        game.onThingBuilt = (k) => built.add(k.id);
        expect(await game.placeOn(waterfall, 'r4c1'), 'It goes against a wall');
        expect(await game.placeOn(waterfall, 'r5c2'), isNull);
        expect(game.takenPlots, containsAll(['r5c2', 'r5c3']));
        expect(
          await game.plantOn(testContent.plant('fern'), 'r5c3'),
          'Something is already here',
        );
        final w = of(game);
        expect(w.foot, bed.siteOf(waterfall, 'r5c2'));
        expect(w.building, 'build0');
        expect(w.flowing, isFalse);
        expect(game.walkMap.closed, isEmpty);
        clock.wind(waterfall.buildTime);
        game.update(1 / 30);
        expect(built, ['waterfall']);
        expect(w.flowing, isTrue);
        expect(w.filling, isNotNull);
        expect(game.walkMap.closed, contains('r5c2Right'));
        for (var t = 0.0; t < ThingSprite.fillTime + 0.1; t += 0.1) {
          game.update(0.1);
        }
        expect(w.filling, isNull);
      },
    );

    testWithGame<TerrariumGame>(
      'moved to another wall spot, the old pool opens and the new one closes',
      () => jar(things: [const Thing('waterfall', plot: 'r5c2')]),
      (game) async {
        await game.ready();
        expect(game.whyNotMoveThingTo(of(game), 'r6c2'), isNotNull);
        // A plot over, onto one it stands on now.
        expect(await game.moveThingTo(of(game), 'r5c1'), isTrue);
        expect(game.takenPlots, containsAll(['r5c1', 'r5c2']));
        expect(game.takenPlots, isNot(contains('r5c3')));
        expect(game.walkMap.closed, contains('r5c1Right'));
        expect(game.walkMap.closed, isNot(contains('r5c3Left')));
      },
    );

    testWithGame<TerrariumGame>(
      'dragged, it goes where its middle is let go',
      () => jar(things: [const Thing('waterfall', plot: 'r5c2')]),
      (game) async {
        await game.ready();
        expect(game.startMoving(), isTrue);
        final from = of(game).foot;
        expect(game.moveStart(from), isNull);
        expect(game.movePick, 'r5c2');
        expect(game.moveOver(bed.siteOf(waterfall, 'r3c1')), isNull);
        expect(game.movePick, 'r3c1');
        expect(await game.moveEnd(), isTrue);
        expect(of(game).thing.plot, 'r3c1');
        expect(of(game).foot, bed.siteOf(waterfall, 'r3c1'));
      },
    );

    testWithGame<TerrariumGame>(
      'the guide shows each plot of the open pairs, and none by itself',
      () => jar(),
      (game) async {
        await game.ready();
        await game.plantOn(testContent.plant('fittonia'), 'r5c2');
        game.startPlanting('waterfall');
        await game.ready();
        final guide = game.world.children.whereType<PlantingGuide>().single;
        List<String> showing(PlotLook look) => [
          for (final MapEntry(:key, :value) in guide.looks.entries)
            if (value == look) key,
        ];
        expect(showing(PlotLook.open), ['r3c1', 'r3c2', 'r3c3']);
        expect(guide.looks['r5c1'], PlotLook.offWall);
        // Its right plot picks the pair, and both show picked.
        final tap = await game.plantingTapAt(bed.footOf('r3c3'));
        expect(tap.kind, PlantingTapKind.picked);
        expect(game.plantingPick, 'r3c2');
        expect(showing(PlotLook.picked), ['r3c2', 'r3c3']);
      },
    );

    testWithGame<TerrariumGame>(
      'the shop says when there\'s room for it; no bug wants one yet',
      () => jar(),
      (game) async {
        await game.ready();
        game.openTerraces = 1;
        expect(game.openSpotsFor(waterfall), isEmpty);
        expect(game.moreRoomLater(waterfall), Terraces.moreRoomAt(1));
        game.openTerraces = 2;
        expect(game.openSpotsFor(waterfall), ['r5c1', 'r5c2']);
        expect(game.bugWanting(waterfall), isNull);
      },
    );
  });
}
