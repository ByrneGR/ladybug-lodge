import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/things.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fern = testContent.plant('fern');

  late List<Garden> saved;

  TerrariumGame jar() {
    saved = [];
    return TerrariumGame(
      content: testContent,
      plants: const [starterFern],
      now: FakeClock(planted).call,
      onGardenChanged: saved.add,
      withLitter: false,
    );
  }

  /// A point on [plant]'s leaves, a little over its foot.
  ui.Offset on(PlantSprite plant) => plant.foot - const ui.Offset(0, 4);

  group('two of a kind', () {
    testWithGame<TerrariumGame>(
      'the garden holds two of a kind at once; sowing a third is refused',
      jar,
      (game) async {
        await game.ready();
        expect(game.countOf('fern'), 1, reason: 'the first jar has one');
        expect(game.whyNoMore(fern), isNull);
        final open = game.openSpotsFor(fern);
        expect(await game.plantOn(fern, open.first, sow: true), isNull);
        expect(game.countOf('fern'), TerrariumGame.mostOfAKind);
        final full = game.whyNoMore(fern);
        expect(full, '2 of 2 planted');
        final next = game.openSpotsFor(fern).first;
        expect(await game.plantOn(fern, next, sow: true), full);
        expect(game.countOf('fern'), 2, reason: 'nothing sown');
        // Another kind is still fine.
        final fittonia = game.content.plant('fittonia');
        expect(game.whyNoMore(fittonia), isNull);
      },
    );
  });

  group('moving', () {
    testWithGame<TerrariumGame>(
      'a plant dragged to an open plot moves there, as it is',
      jar,
      (game) async {
        await game.ready();
        final plant = game.plantSprites.single;
        final from = plant.plant.plot;
        final before = plant.plant;
        expect(game.startMoving(), isTrue);
        expect(game.moving, isTrue);

        final grabbed = on(plant);
        expect(game.moveStart(grabbed), isNull);
        expect(game.held, same(plant));
        expect(plant.lifted, isTrue);
        await game.ready();
        final guide = game.world.children.whereType<PlantingGuide>().single;
        expect(guide.looks[from], PlotLook.picked, reason: 'it can go back');

        final to = game.openSpotsFor(fern).firstWhere((p) => p != from);
        final there = game.map.bed.footOf(to);
        // Its foot keeps where it was under the finger.
        expect(game.moveOver(there - (plant.foot - grabbed)), isNull);
        expect(game.movePick, to);
        expect(await game.moveEnd(), isTrue);
        await game.ready();

        expect(game.held, isNull);
        expect(plant.lifted, isFalse);
        expect(plant.plant.plot, to);
        expect(plant.foot, there);
        expect(game.plantFeet.single, there);
        expect(game.takenPlots, {to});
        expect(
          game.soilPatches.single.position.x,
          there.dx - fern.patch.foot.dx,
        );
        expect(plant.plant.plantedAt, before.plantedAt);
        expect(plant.plant.stage, before.stage);
        expect(saved.last.plants.single.plot, to, reason: 'saved');
        expect(game.world.children.whereType<PlantingGuide>(), isEmpty);
        expect(game.moving, isTrue, reason: 'the tool stays out');

        game.stopMoving();
        expect(game.moving, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a plot it can not go on says why, and let go there it stays put',
      jar,
      (game) async {
        await game.ready();
        final first = game.plantSprites.single;
        final other = game.openSpotsFor(fern).first;
        await game.plantOn(fern, other);
        await game.ready();
        final saves = saved.length;
        game.startMoving();
        final grabbed = on(first);
        expect(game.moveStart(grabbed), isNull);
        final taken = game.map.bed.footOf(other);
        expect(
          game.moveOver(taken - (first.foot - grabbed)),
          'Something is already here',
        );
        expect(game.movePick, isNull);
        final from = first.plant.plot;
        expect(await game.moveEnd(), isFalse);
        expect(first.plant.plot, from);
        expect(first.lifted, isFalse);
        expect(saved.length, saves, reason: 'nothing to save');
      },
    );

    testWithGame<TerrariumGame>(
      'a seed is left to sprout, and nothing is picked up off a plant',
      jar,
      (game) async {
        await game.ready();
        final plot = game.openSpotsFor(fern).first;
        await game.plantOn(fern, plot, sow: true);
        await game.ready();
        final seed = game.plantOnPlot(plot)!;
        game.startMoving();
        expect(game.whyNotLift(seed), 'Let it sprout first');
        expect(game.held, isNull);
        expect(game.moveStart(const ui.Offset(2, 2)), isNull);
        expect(game.held, isNull, reason: 'nothing there');
      },
    );

    testWithGame<TerrariumGame>(
      'with no plant out of its seed there is nothing to move',
      () => TerrariumGame(
        content: testContent,
        plants: const [],
        withLitter: false,
      ),
      (game) async {
        await game.ready();
        expect(game.whyNotMoving, TerrariumGame.nothingToMove);
        expect(game.startMoving(), isFalse);
        expect(game.moving, isFalse);
      },
    );
  });

  group('moving things', () {
    TerrariumGame withThing(Thing thing) {
      saved = [];
      return TerrariumGame(
        content: testContent,
        plants: const [starterFern],
        things: [thing],
        now: FakeClock(planted).call,
        onGardenChanged: saved.add,
        withLitter: false,
      );
    }

    testWithGame<TerrariumGame>(
      'a bed dragged to an open plot moves there, still its bug\'s',
      () => withThing(const Thing('bed', plot: 'r3c1', owner: 0)),
      (game) async {
        await game.ready();
        final bed = game.thingSprites.single;
        expect(game.whyNotMoving, isNull);
        expect(game.startMoving(), isTrue);

        final grabbed = bed.foot - const ui.Offset(0, 10);
        expect(game.thingAt(grabbed), same(bed));
        expect(game.moveStart(grabbed), isNull);
        expect(game.heldThing, same(bed));
        expect(game.held, isNull);
        expect(bed.lifted, isTrue);

        final to = game.openSpotsFor(bed.kind).firstWhere((p) => p != 'r3c1');
        final there = game.map.bed.footOf(to);
        expect(game.moveOver(there - (bed.foot - grabbed)), isNull);
        expect(game.movePick, to);
        expect(await game.moveEnd(), isTrue);
        await game.ready();

        expect(game.holding, isFalse);
        expect(bed.lifted, isFalse);
        expect(bed.thing.plot, to);
        expect(bed.foot, there);
        expect(bed.thing.owner, 0, reason: 'still its bug\'s');
        expect(game.takenPlots, contains(to));
        expect(game.takenPlots, isNot(contains('r3c1')));
        expect(saved.last.things.single.plot, to, reason: 'saved');
        expect(game.world.children.whereType<PlantingGuide>(), isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'a thing the ants are still building is left to them',
      () => withThing(Thing('trampoline', plot: 'r3c1', placedAt: planted)),
      (game) async {
        await game.ready();
        final t = game.thingSprites.single;
        expect(t.building, isNotNull);
        game.startMoving();
        expect(game.moveStart(t.foot - const ui.Offset(0, 6)), isNotNull);
        expect(game.holding, isFalse);
        expect(
          await game.moveThingTo(t, game.openSpotsFor(t.kind).first),
          isFalse,
        );
        expect(t.thing.plot, 'r3c1');
      },
    );
  });
}
