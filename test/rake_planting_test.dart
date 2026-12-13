import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/rake.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The plot these tests plant on: empty, so under litter at first.
  const spot = 'r4c1';

  late List<String> handedBack;
  late int picksLost;

  TerrariumGame jar() {
    handedBack = [];
    picksLost = 0;
    return TerrariumGame(
        content: testContent,
        now: FakeClock(planted).call,
        litterPlots: Litter.everyPlot(TerrariumMap.planter.bed),
      )
      ..onBackToPlanting = handedBack.add
      ..onPickLost = () => picksLost++;
  }

  ui.Offset screen(TerrariumGame game, ui.Offset art) =>
      game.fit!.artOrigin + art * game.fit!.zoom;

  PlantingGuide guideOf(TerrariumGame game) =>
      game.world.children.query<PlantingGuide>().single;

  /// Pulls the rake along [plot]'s row toward the left side in short
  /// strokes, as you'd rake (a long one spills, [Rake.spillAfter]), the
  /// finger lifting between, until it's clear; the finger lifts after the
  /// last only with [lift].
  void strokes(TerrariumGame game, String plot, {bool lift = true}) {
    final p = game.map.bed.plot(plot);
    final row = p.foot.dy;
    const stroke = Rake.spillAfter - 6, frames = 20;
    var x = p.patch.right + 24;
    while (true) {
      final from = ui.Offset(x, row), to = ui.Offset(x - stroke, row);
      game.rakeStart(screen(game, from));
      for (var i = 1; i <= frames; i++) {
        game.update(1 / 60);
        game.rakeMove(screen(game, ui.Offset.lerp(from, to, i / frames)!));
      }
      x -= stroke;
      if (x < 0 || !game.coveredPlots.contains(plot)) break;
      game.rakeEnd();
      for (var i = 0; i < 10; i++) {
        game.update(1 / 60);
      }
      // Reach back a little, behind the heap.
      x += 4;
    }
    if (lift) game.rakeEnd();
  }

  /// Rakes [plot]'s row off the left side, then lifts the finger and lets
  /// a few frames pass.
  void rakeClear(TerrariumGame game, String plot) {
    strokes(game, plot);
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
  }

  testWithGame<TerrariumGame>(
    'the guide shows covered plots apart from clear ones',
    jar,
    (game) async {
      await game.ready();
      expect(game.coveredPlots, contains(spot));
      game.startRaking();
      rakeClear(game, spot);
      game.stopRaking();
      expect(game.coveredPlots, isNot(contains(spot)));
      game.startPlanting('mushroom');
      await game.ready();
      final looks = guideOf(game).looks;
      expect(looks[spot], PlotLook.open);
      final covered = game.coveredPlots.where(
        (id) => looks[id] != PlotLook.tooTall,
      );
      expect(covered, isNotEmpty);
      for (final id in covered) {
        expect(looks[id], PlotLook.covered, reason: id);
      }
    },
  );

  testWithGame<TerrariumGame>(
    'a covered plot can\'t be planted on: a tap says to rake it',
    jar,
    (game) async {
      await game.ready();
      final mushroom = game.content.plant('mushroom');
      expect(await game.plantOn(mushroom, spot), 'Rake it clear first');
      expect(game.takenPlots, isNot(contains(spot)));
      game.startPlanting('mushroom');
      final tap = await game.plantingTapAt(game.map.bed.footOf(spot));
      expect(tap.kind, PlantingTapKind.covered);
      expect(tap.plot, spot);
      expect(tap.why, 'Rake it clear first');
      expect(game.plantingPick, isNull);
    },
  );

  testWithGame<TerrariumGame>(
    'raking a covered plot clear hands back to planting with it picked',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('mushroom');
      expect(game.rakeFor(spot), isTrue);
      expect(game.raking, isTrue);
      expect(game.planting, isNull);
      expect(game.rakingFor?.plot, spot);
      // Not yet: the finger is still down once it clears.
      strokes(game, spot, lift: false);
      expect(game.coveredPlots, isNot(contains(spot)));
      game.update(1 / 60);
      expect(game.raking, isTrue, reason: 'the finger is still down');
      expect(handedBack, isEmpty);
      game.rakeEnd();
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(handedBack, [spot]);
      expect(game.raking, isFalse);
      expect(game.rakingFor, isNull);
      expect(game.planting?.id, 'mushroom');
      expect(game.plantingPick, spot);
      // A tap on it plants it.
      await game.ready();
      final tap = await game.plantingTapAt(game.map.bed.footOf(spot));
      expect(tap.kind, PlantingTapKind.planted);
      expect(game.takenPlots, contains(spot));
    },
  );

  testWithGame<TerrariumGame>(
    'putting the rake away drops the planting it was out for',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('mushroom');
      expect(game.rakeFor(spot), isTrue);
      game.stopRaking();
      expect(game.rakingFor, isNull);
      game.update(1 / 60);
      expect(game.planting, isNull);
      expect(handedBack, isEmpty);
      expect(game.rakeFor(spot), isFalse, reason: 'not planting');
    },
  );

  testWithGame<TerrariumGame>(
    'a picked plot whose clear runs out is dropped, its rim pulsing first',
    jar,
    (game) async {
      await game.ready();
      game.startRaking();
      rakeClear(game, spot);
      game.stopRaking();
      game.startPlanting('mushroom');
      await game.ready();
      final guide = guideOf(game);
      final tap = await game.plantingTapAt(game.map.bed.footOf(spot));
      expect(tap.kind, PlantingTapKind.picked);
      expect(guide.runningLow(spot), isFalse);
      // Just before midnight, when its litter comes back.
      final left = PlotClearing.nextDay(game.gardenTime)
          .difference(game.gardenTime);
      await game.skipAhead(
        left - Duration(seconds: PlantingGuide.lowTime.toInt() - 1),
      );
      game.update(0);
      expect(guide.runningLow(spot), isTrue);
      expect(game.plantingPick, spot);
      game.reduceMotion = true;
      expect(guide.lowShare, PlantingGuide.lowDip);
      await game.skipAhead(Duration(seconds: PlantingGuide.lowTime.toInt()));
      game.update(0);
      expect(game.coveredPlots, contains(spot));
      expect(game.plantingPick, isNull);
      expect(picksLost, 1);
      expect(guide.looks[spot], PlotLook.covered);
    },
  );

  testWithGame<TerrariumGame>(
    'one long pull spills some of its heap, which hops back over the tines',
    () => TerrariumGame(
      content: testContent,
      now: FakeClock(planted).call,
      litterPlots: Litter.everyPlot(TerrariumMap.planter.bed),
      random: math.Random(4),
    ),
    (game) async {
      await game.ready();
      expect(game.startRaking(), isTrue);
      // Right across the whole row, in one go.
      final p = game.map.bed.plot(spot);
      final from = ui.Offset(MossEdges.rightAt(p.foot.dy) - 4, p.foot.dy);
      final to = ui.Offset(MossEdges.leftAt(p.foot.dy) + 4, p.foot.dy);
      game.rakeStart(screen(game, from));
      final hopped = <int>{};
      for (var i = 1; i <= 240; i++) {
        game.update(1 / 60);
        game.rakeMove(screen(game, ui.Offset.lerp(from, to, i / 240)!));
        for (final MapEntry(key: id, value: s) in game.debrisSprites.entries) {
          if (s.dropping) hopped.add(id);
        }
      }
      expect(hopped, isNotEmpty, reason: 'some spilled and hopped');
      for (final id in hopped) {
        expect(game.rake.held, isNot(contains(id)));
      }
    },
  );
}
