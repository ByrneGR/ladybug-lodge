import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/sprout_burst.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/sowing_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/sowing.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, darkerThanPainted, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mushroom = testContent.plant('mushroom');

  late FakeClock clock;
  late List<Garden> saved;

  // The lodge, its front plot kept for short plants, so some plot is too
  // low for the mushroom.
  final lodge = TerrariumMap.planter;
  final lowFront = TerrariumMap(
    nodes: lodge.nodes,
    edges: lodge.edges,
    plots: [
      for (final p in lodge.plots)
        p.id == 'r6c2' ? Plot(p.id, foot: p.foot, maxHeight: 24) : p,
    ],
    occluders: lodge.occluders,
  );

  TerrariumGame jar() {
    clock = FakeClock(planted);
    saved = [];
    // No litter: these plots are open without raking (see
    // `rake_planting_test.dart` for planting on covered ones).
    return TerrariumGame(
      map: lowFront,
      content: testContent,
      plants: const [starterFern],
      now: clock.call,
      onGardenChanged: saved.add,
      withLitter: false,
    );
  }

  /// An open plot in the row in front of the first plant, not right in
  /// front of it: a mushroom is taller than that fern and would hide it
  /// (`MossBed.crowding`).
  const inFront = 'r4c3';

  ui.Offset footOf(TerrariumGame game, String plot) =>
      game.map.bed.footOf(plot);

  PlantingGuide guideOf(TerrariumGame game) =>
      game.world.children.whereType<PlantingGuide>().single;

  test('the mushroom has a name for the player', () {
    expect(mushroom.name, 'Mushroom');
  });

  testWithGame<TerrariumGame>(
    'picking a seed shows every plot, until planting stops',
    jar,
    (game) async {
      await game.ready();
      expect(game.planting, isNull);
      final open = game.openSpotsFor(mushroom);
      expect(open, isNotEmpty);
      expect(open, isNot(contains(Garden.startingPlot)));
      game.startPlanting('mushroom');
      await game.ready();
      expect(game.planting, mushroom);
      final guide = guideOf(game);
      final looks = guide.looks;
      expect(looks.keys, game.map.bed.plots.map((p) => p.id));
      expect(looks[Garden.startingPlot], PlotLook.taken);
      expect([
        for (final e in looks.entries)
          if (e.value == PlotLook.open) e.key,
      ], open);
      // The front plot is too low for it, and says so by a faint rim.
      expect(looks['r6c2'], PlotLook.tooTall);
      for (final p in game.map.bed.plots) {
        final at = guide.patchAt(p.id);
        expect(at.dx, at.dx.roundToDouble(), reason: 'whole art pixels');
        expect(at.dy, at.dy.roundToDouble());
      }
      // It glows in and out, and the ghost with it: paler and more solid
      // at the top of a glow.
      final a = guide.opacity, ghost = guide.ghost;
      guide.update(PlantingGuide.pulse / 2);
      expect(guide.opacity, greaterThan(a));
      expect(guide.ghost.opacity, greaterThan(ghost.opacity));
      expect(guide.ghost.mix, greaterThan(ghost.mix));
      guide.update(PlantingGuide.pulse / 2);
      expect(guide.ghost.opacity, closeTo(ghost.opacity, 1e-9));
      game.stopPlanting();
      await game.ready();
      expect(game.planting, isNull);
      expect(game.world.children.whereType<PlantingGuide>(), isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'a tap picks a plot and shows it grown there; a second sows it there',
    jar,
    (game) async {
      await game.ready();
      final shadowsBefore = await darkerThanPainted(game);
      game.startPlanting('mushroom');
      await game.ready();
      final tap = await game.plantingTapAt(footOf(game, inFront));
      expect(tap.kind, PlantingTapKind.picked);
      expect(game.plantingPick, inFront);
      expect(guideOf(game).looks[inFront], PlotLook.picked);
      expect(game.plants, hasLength(1), reason: 'not yet');
      // The second tap lands on the plant shown there.
      final ghost = guideOf(game).ghostRect(inFront);
      final again = await game.plantingTapAt(ghost.center);
      await game.ready();
      expect(again.kind, PlantingTapKind.planted);
      expect(game.planting, isNull, reason: 'planting stops');
      expect(game.plants, hasLength(2));
      final p = game.plants.last;
      expect(p.type, 'mushroom');
      expect(p.plot, inFront);
      expect(p.plantedAt, planted);
      expect(p.stage, 0);
      final sprite = game.plantSprites.last;
      expect(sprite.isMounted, isTrue);
      expect(sprite.foot, footOf(game, inFront));
      expect(sprite.slot.cell, 0);
      // A seed to sow: the plot is claimed, nothing's sprouted yet.
      expect(p.sowing, 0);
      expect(game.sowing, sprite);
      expect(sprite.popping, isFalse, reason: 'a seed shows no plant');
      expect(game.soilPatches, hasLength(2));
      expect(game.soilPatches.last.isMounted, isTrue);
      // Saved, with when it was planted and how far it's sown.
      expect(saved.last.plants, hasLength(2));
      expect(saved.last.plants.last.plantedAt, planted);
      expect(saved.last.plants.last.plot, inFront);
      expect(saved.last.plants.last.sowing, 0);
      // The ladybug knows it's there; a seed casts no shadow.
      expect(game.critterSprites.single.wander.plants, game.plantFeet);
      expect(game.plantFeet, hasLength(2));
      expect(await darkerThanPainted(game), shadowsBefore);
      // Dig, drop the seed in; it's patted down by itself: then it waits
      // for water.
      final taps = [
        for (var i = 0; i < Sowing.taps; i++)
          game.sowTapAt(footOf(game, inFront)),
      ];
      expect(taps, [
        for (var i = 1; i < Sowing.digs; i++) SowTap.dug,
        SowTap.holeDug,
        SowTap.seeded,
      ]);
      // The trowel pats it down and rises away first; then sowing stops.
      expect(game.sowing, sprite, reason: 'the trowel is still going');
      for (var i = 0; i < 80; i++) {
        game.update(0.05);
      }
      expect(game.sowing, isNull, reason: 'sowing stops');
      expect(sprite.plant.sown, isTrue);
      expect(saved.last.plants.last.sowing, Sowing.total);
      expect(game.anyToWater, isTrue);
      // Watering wakes it: it sprouts, pops up and casts its shadow.
      final woke = game.wateringTapAt(sprite.foot);
      expect(woke.sprouted, isTrue);
      expect(sprite.plant.isSeed, isFalse);
      expect(sprite.sprouting, isTrue, reason: 'it bursts up');
      // Its shadow falls as it bursts up out of the soil.
      for (var t = 0.0; t <= Sprouting.burstAt; t += 0.05) {
        game.update(0.05);
      }
      await game.ready();
      expect(await darkerThanPainted(game), greaterThan(shadowsBefore));
      expect(saved.last.plants.last.sowing, isNull);
      clock.wind(const Duration(hours: 1));
      // It grows like any other (waking it was its first watering).
      for (var i = 1; i < 2; i++) {
        game.water(sprite);
        clock.wind(const Duration(hours: 1));
      }
      await game.grow();
      await settleGrowth(game);
      expect(sprite.stage, 1);
    },
    // It steps the whole scene through sowing: slow on a busy machine.
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWithGame<TerrariumGame>(
    'a tap on another plot moves the pick there',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('mushroom');
      await game.plantingTapAt(footOf(game, inFront));
      final tap = await game.plantingTapAt(footOf(game, 'r2c3'));
      expect(tap.kind, PlantingTapKind.picked);
      expect(game.plantingPick, 'r2c3');
      // Away from every plot, the pick stays.
      final missed = await game.plantingTapAt(const ui.Offset(176, 120));
      expect(missed.kind, PlantingTapKind.missed);
      expect(game.plantingPick, 'r2c3');
      expect(game.plants, hasLength(1));
    },
  );

  testWithGame<TerrariumGame>(
    'a tap on the plant shown plants it, even over another plot',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('mushroom');
      await game.ready();
      await game.plantingTapAt(footOf(game, 'r2c3'));
      // The plant shown on r2c3 stands over a corner of r1c2's patch,
      // behind it.
      final ghost = guideOf(game).ghostRect('r2c3');
      final behind = game.map.bed.plot('r1c2').patch;
      final both = ghost.intersect(behind);
      expect(both.isEmpty, isFalse);
      final over = both.center;
      final tap = await game.plantingTapAt(over);
      expect(tap.kind, PlantingTapKind.planted);
      expect(game.plants.last.plot, 'r2c3');
    },
  );

  testWithGame<TerrariumGame>(
    'a plant further back draws behind one in front',
    jar,
    (game) async {
      await game.ready();
      expect(await game.plantOn(mushroom, inFront), isNull);
      await game.ready();
      final back = game.plantSprites.first, front = game.plantSprites.last;
      expect(back.plant.plot, Garden.startingPlot);
      expect(back.priority, lessThan(front.priority));
      expect(game.soilPatches.first.priority, lessThan(back.priority));
    },
  );

  testWithGame<TerrariumGame>(
    'a tap where it can\'t go says why, and keeps planting',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('mushroom');
      final taken = await game.plantingTapAt(footOf(game, Garden.startingPlot));
      expect(taken.kind, PlantingTapKind.refused);
      expect(taken.why, 'Something is already here');
      final low = await game.plantingTapAt(footOf(game, 'r6c2'));
      expect(low.why, 'Too tall for here');
      expect(game.plantingPick, isNull);
      expect(game.plants, hasLength(1));
      expect(game.planting, mushroom);
      expect(saved, hasLength(1), reason: 'only the first jar, at load');
    },
  );

  testWithGame<TerrariumGame>(
    'with Reduce Motion it just appears, and the plots hold still',
    jar,
    (game) async {
      game.reduceMotion = true;
      await game.ready();
      game.startPlanting('mushroom');
      await game.ready();
      final guide = guideOf(game);
      final a = guide.opacity, ghost = guide.ghost;
      guide.update(PlantingGuide.pulse / 2);
      expect(guide.opacity, a);
      expect(guide.ghost, ghost);
      await game.plantOn(mushroom, inFront);
      expect(game.plantSprites.last.popping, isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'taps on the screen plant through the view',
    jar,
    (game) async {
      await game.ready();
      final at = footOf(game, inFront);
      final fit = game.fit!;
      // Back from art pixels to the widget's logical pixels.
      final screen = (at - fit.cameraTopLeft) * fit.zoom;
      final idle = await game.plantTap(screen);
      expect(idle.kind, PlantingTapKind.missed, reason: 'not planting');
      expect(game.plants, hasLength(1));
      game.startPlanting('mushroom');
      await game.ready();
      expect((await game.plantTap(screen)).kind, PlantingTapKind.picked);
      expect((await game.plantTap(screen)).kind, PlantingTapKind.planted);
      expect(game.plants.last.plot, inFront);
      expect(PlantSprite.pop, isNotEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'taps on the screen place a thing through the view too',
    jar,
    (game) async {
      await game.ready();
      final kind = game.content.thing('trampoline')!;
      final plot = game.openSpotsFor(kind).first;
      final fit = game.fit!;
      final screen = (footOf(game, plot) - fit.cameraTopLeft) * fit.zoom;
      game.startPlanting(kind.id);
      await game.ready();
      expect(game.placing, kind);
      expect((await game.plantTap(screen)).kind, PlantingTapKind.picked);
      expect((await game.plantTap(screen)).kind, PlantingTapKind.planted);
      expect(game.beingBuilt!.thing.plot, plot);
      expect(game.placing, isNull);
    },
  );
}
