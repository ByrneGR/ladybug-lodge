import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/thing_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/build_visit.dart';
import 'package:little_critters/world/nursery.dart';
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
      if (p.wallBase != null) p.id,
  ];

  test('its builders go round the water leaving, not through it', () {
    final story = waterfall.story!;
    final way = [
      const Offset(10, 600),
      const Offset(10, 560),
      const Offset(137, 499),
    ];
    for (final site in [const Offset(175, 463), const Offset(252, 463)]) {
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
    test('three plots right under a wall, each with the wall behind it', () {
      expect(wallSpots, ['r3c2', 'r5c2', 'r5c3']);
      for (final id in wallSpots) {
        final p = bed.plot(id);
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
        final box = (bed.footOf(id) - waterfall.foot) & waterfall.size;
        expect(box.left, greaterThan(14), reason: id);
        expect(box.right, lessThan(338), reason: id);
        for (final s in stairs) {
          expect(box.overlaps(s), isFalse, reason: '$id and $s');
        }
      }
    });

    test('it goes only on a wall spot, once the terrace behind is open', () {
      expect(bed.whyNot(waterfall, 'r5c1', {}), 'It goes against a wall');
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
      expect(bed.openSpots(waterfall, {}, open: 2), ['r5c2', 'r5c3']);
      // A plant still goes anywhere.
      final fern = testContent.plant('fern');
      expect(bed.whyNot(fern, 'r5c1', {}, open: 1), isNull);
    });
  });

  group('closed path nodes', () {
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
        expect(shut, containsAll(['r5c2Left', 'r5c2Right']));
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
      () => jar(things: [const Thing('waterfall', plot: 'r5c3')]),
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
        expect(await game.placeOn(waterfall, 'r5c1'), 'It goes against a wall');
        expect(await game.placeOn(waterfall, 'r5c2'), isNull);
        final w = of(game);
        expect(w.building, 'build0');
        expect(w.flowing, isFalse);
        expect(game.walkMap.closed, isEmpty);
        clock.wind(waterfall.buildTime);
        game.update(1 / 30);
        expect(built, ['waterfall']);
        expect(w.flowing, isTrue);
        expect(w.filling, isNotNull);
        expect(game.walkMap.closed, contains('r5c2Left'));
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
        expect(await game.moveThingTo(of(game), 'r5c3'), isTrue);
        expect(game.walkMap.closed, contains('r5c3Right'));
        expect(game.walkMap.closed, isNot(contains('r5c2Left')));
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
        expect(game.openSpotsFor(waterfall), ['r5c2', 'r5c3']);
        expect(game.bugWanting(waterfall), isNull);
      },
    );
  });
}
