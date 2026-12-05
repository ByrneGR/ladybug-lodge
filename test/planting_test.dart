import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/moss_bed.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, darkerThanPainted, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  late FakeClock clock;
  late List<Garden> saved;

  TerrariumGame jar() {
    clock = FakeClock(planted);
    saved = [];
    return TerrariumGame(
      content: testContent,
      now: clock.call,
      onGardenChanged: saved.add,
    );
  }

  /// An open square for a mushroom beside the first one, on its level.
  PlotCell besideFirst(TerrariumGame game) => game
      .openSpotsFor(mushroom)
      .firstWhere(
        (c) =>
            c.level == Garden.startingCell.level &&
            c.column == Garden.startingCell.column + mushroom.span,
      );

  ui.Offset footOf(TerrariumGame game, PlotCell cell) =>
      game.map.bed.footOf(mushroom, cell);

  test('the mushroom has a name for the player', () {
    expect(mushroom.name, 'Mushroom');
  });

  testWithGame<TerrariumGame>(
    'picking a seed shows where it can go, until planting stops',
    jar,
    (game) async {
      await game.ready();
      expect(game.planting, isNull);
      final open = game.openSpotsFor(mushroom);
      expect(open, isNotEmpty);
      expect(open, isNot(contains(Garden.startingCell)));
      game.startPlanting('mushroom');
      await game.ready();
      expect(game.planting, mushroom);
      final guide = game.world.children.whereType<PlantingGuide>().single;
      expect(guide.spots, hasLength(open.length));
      for (final s in guide.spots) {
        expect(s.dx, s.dx.roundToDouble(), reason: 'whole art pixels');
        expect(s.dy, s.dy.roundToDouble());
      }
      // It glows in and out.
      final a = guide.opacity;
      guide.update(PlantingGuide.pulse / 2);
      expect(guide.opacity, isNot(a));
      game.stopPlanting();
      await game.ready();
      expect(game.planting, isNull);
      expect(game.world.children.whereType<PlantingGuide>(), isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'a tap on an open square plants a mushroom there, just now',
    jar,
    (game) async {
      await game.ready();
      final shadowsBefore = await darkerThanPainted(game);
      final cell = besideFirst(game);
      game.startPlanting('mushroom');
      final why = await game.plantAt(mushroom, footOf(game, cell));
      await game.ready();
      expect(why, isNull);
      expect(game.planting, isNull, reason: 'planting stops');
      expect(game.plants, hasLength(2));
      final p = game.plants.last;
      expect(p.type, 'mushroom');
      expect(p.cell, cell);
      expect(p.plantedAt, planted);
      expect(p.stage, 0);
      final sprite = game.plantSprites.last;
      expect(sprite.isMounted, isTrue);
      expect(sprite.slot.cell, 0);
      expect(sprite.popping, isTrue, reason: 'it pops in');
      expect(game.soilPatches, hasLength(2));
      expect(game.soilPatches.last.isMounted, isTrue);
      // Saved, with when it was planted.
      expect(saved.last.plants, hasLength(2));
      expect(saved.last.plants.last.plantedAt, planted);
      // Its shadow is on the ground, and the ladybug knows it's there.
      expect(await darkerThanPainted(game), greaterThan(shadowsBefore));
      expect(game.critterSprites.single.wander.plants, game.plantFeet);
      expect(game.plantFeet, hasLength(2));
      // It grows like any other.
      clock.wind(const Duration(hours: 2));
      await game.grow();
      expect(sprite.stage, 1);
    },
  );

  testWithGame<TerrariumGame>(
    'a neighbor nestles up to it, its soil with it',
    jar,
    (game) async {
      await game.ready();
      final first = game.plantSprites.single;
      final before = first.foot;
      await game.plantAt(mushroom, footOf(game, besideFirst(game)));
      await game.ready();
      final second = game.plantSprites.last;
      expect(first.foot, isNot(before), reason: 'drawn closer');
      expect(first.foot.dx, greaterThan(before.dx));
      expect(first.foot, game.plantFeet.first);
      final patch = game.soilPatches.first;
      expect(
        patch.position.x + mushroom.patch.foot.dx,
        closeTo(first.foot.dx, 1e-9),
      );
      // The one tucked a row back draws behind the other.
      expect(second.tuckedBack, isNot(first.tuckedBack));
      final back = second.tuckedBack ? second : first;
      final front = second.tuckedBack ? first : second;
      expect(back.priority, lessThan(front.priority));
    },
  );

  testWithGame<TerrariumGame>(
    'a tap where it can\'t go says why, and keeps planting',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('mushroom');
      final taken = await game.plantAt(
        mushroom,
        footOf(game, Garden.startingCell),
      );
      expect(taken, 'Something is already here');
      final offMoss = await game.plantAt(mushroom, const ui.Offset(4, 20));
      expect(offMoss, 'Plant it on the moss');
      expect(game.plants, hasLength(1));
      expect(game.planting, mushroom);
      expect(saved, hasLength(1), reason: 'only the first jar, at load');
    },
  );

  testWithGame<TerrariumGame>(
    'with Reduce Motion it just appears, and the marks hold still',
    jar,
    (game) async {
      game.reduceMotion = true;
      await game.ready();
      game.startPlanting('mushroom');
      await game.ready();
      final guide = game.world.children.whereType<PlantingGuide>().single;
      final a = guide.opacity;
      guide.update(PlantingGuide.pulse / 2);
      expect(guide.opacity, a);
      await game.plantAt(mushroom, footOf(game, besideFirst(game)));
      expect(game.plantSprites.last.popping, isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'a tap on the screen plants through the view',
    jar,
    (game) async {
      await game.ready();
      final cell = besideFirst(game);
      final at = footOf(game, cell);
      final fit = game.fit!;
      // Back from art pixels to the widget's logical pixels.
      final screen = (at - fit.cameraTopLeft) * fit.zoom;
      expect(await game.plantTap(screen), isNull, reason: 'not planting');
      expect(game.plants, hasLength(1));
      game.startPlanting('mushroom');
      expect(await game.plantTap(screen), isNull);
      expect(game.plants.last.cell, cell);
      expect(PlantSprite.pop, isNotEmpty);
    },
  );
}
