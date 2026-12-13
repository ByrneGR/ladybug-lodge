import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/scene/debris_sprite.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/litter.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TerrariumGame jar({bool withLitter = true}) => TerrariumGame(
    content: testContent,
    now: FakeClock(planted).call,
    litterPlots: Litter.everyPlot(TerrariumMap.planter.bed),
    withLitter: withLitter,
  );

  /// Sweeps every piece on [plot]'s patch off the moss's left side.
  void sweep(TerrariumGame game, String plot) {
    for (final d in game.litter.on(game.map.bed.plot(plot))) {
      game.litter.push(d.id, ui.Offset(-10, d.at.dy), game.takenPlots);
    }
  }

  group('the kinds of debris', () {
    test('every kind litter lays has a manifest, with its looks', () {
      for (final id in Litter.kinds) {
        final kind = testContent.debrisKind(id);
        expect(kind, isNotNull, reason: id);
        expect(kind!.looks, Litter.looks, reason: id);
        expect(kind.name, isNot(id), reason: 'a name for the player');
      }
    });

    test('their sheets and maps exist', () {
      for (final kind in testContent.debris) {
        for (final f in [kind.sheet, kind.normal, kind.occlusion, kind.haze]) {
          expect(File('assets/images/$f').existsSync(), isTrue, reason: f);
        }
      }
    });

    test('a flipped piece shows its look in the mirrored row', () {
      final leaf = testContent.debrisKind('leaf')!;
      Debris piece({int look = 0, bool flip = false}) => Debris(
        id: 0,
        kind: 'leaf',
        at: ui.Offset.zero,
        look: look,
        flip: flip,
      );
      expect(leaf.cellOf(piece()), 0);
      expect(leaf.cellOf(piece(look: 1)), 1);
      expect(leaf.cellOf(piece(flip: true)), leaf.looks);
      expect(leaf.cellOf(piece(look: 9, flip: true)), 2 * leaf.looks - 1);
    });
  });

  testWithGame<TerrariumGame>(
    'a first jar\'s empty plots lie under litter, each piece drawn',
    jar,
    (game) async {
      await game.ready();
      final empty = game.map.plots.length - 1;
      expect(game.coveredPlots, hasLength(empty));
      expect(game.debrisSprites, hasLength(empty * Litter.perPlot));
      final mushroom = game.map.bed.plot(Garden.startingPlot);
      expect(game.litter.on(mushroom), isEmpty);
      // One batch per kind, a slot per piece.
      for (final kind in testContent.debris) {
        final batch = game.batches['debris:${kind.id}']!;
        final count = game.litter.pieces.where((d) => d.kind == kind.id);
        expect(batch.slots, hasLength(count.length), reason: kind.id);
      }
    },
  );

  testWithGame<TerrariumGame>(
    'a piece is drawn where it lies, on whole pixels, under what stands there',
    jar,
    (game) async {
      await game.ready();
      final sprite = game.debrisSprites.values.first;
      final d = sprite.debris;
      final kind = sprite.kind;
      expect(sprite.topLeft, d.at - kind.middle);
      expect(sprite.slot.cell, kind.cellOf(d));
      // Behind a critter's feet on its row; in front of the row above.
      expect(sprite.priority, lessThan(Depth.of(d.at.dy)));
      expect(sprite.priority, greaterThan(Depth.of(d.at.dy - 1)));
    },
  );

  testWithGame<TerrariumGame>(
    'a raked plot stays clear, saved, the rest of the day; its litter comes '
    'back at midnight',
    jar,
    (game) async {
      await game.ready();
      const plot = 'r4c2';
      final pieces = game.debrisSprites.length;
      sweep(game, plot);
      game.update(0);
      expect(game.debrisSprites, hasLength(pieces - Litter.perPlot));
      final midnight = PlotClearing.nextDay(game.gardenTime);
      expect(game.gardenNow.cleared, {plot: midnight});
      expect(game.gardenNow.toJson()['cleared'], {
        plot: midnight.toUtc().toIso8601String(),
      });
      await game.skipAhead(
        midnight.difference(game.gardenTime) - const Duration(seconds: 1),
      );
      game.update(1);
      expect(game.litter.clearing.isClear(plot), isTrue);
      await game.skipAhead(const Duration(seconds: 1));
      game.update(1);
      expect(game.litter.clearing.isClear(plot), isFalse);
      expect(game.gardenNow.cleared, isEmpty);
      expect(game.debrisSprites.length, greaterThanOrEqualTo(pieces));
    },
  );

  testWithGame<TerrariumGame>(
    'a plot raked clear and saved is still clear when the jar opens that day',
    () => TerrariumGame(
      content: testContent,
      now: FakeClock(planted).call,
      litterPlots: Litter.everyPlot(TerrariumMap.planter.bed),
      cleared: {'r4c2': PlotClearing.nextDay(planted)},
    ),
    (game) async {
      await game.ready();
      expect(game.litter.clearing.isClear('r4c2'), isTrue);
      expect(game.coveredPlots, isNot(contains('r4c2')));
      expect(game.litter.on(game.map.bed.plot('r4c2')), isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'a plot under litter is planted once raked, and stays bare',
    jar,
    (game) async {
      await game.ready();
      // Not in front of the first plant (a fern on r3c2): a mushroom is
      // taller and would hide it (`MossBed.crowding`).
      const plot = 'r4c3';
      final mushroom = testContent.plant('mushroom');
      final pieces = game.debrisSprites.length;
      expect(await game.plantOn(mushroom, plot), 'Rake it clear first');
      expect(
        game.litter.on(game.map.bed.plot(plot)),
        hasLength(Litter.perPlot),
      );
      // Swept off the side, as a rake would.
      for (final d in game.litter.on(game.map.bed.plot(plot))) {
        game.litter.push(d.id, Offset(-100, d.at.dy), game.takenPlots);
      }
      game.update(0);
      expect(game.debrisSprites, hasLength(pieces - Litter.perPlot));
      expect(await game.plantOn(mushroom, plot), isNull);
      expect(game.litter.on(game.map.bed.plot(plot)), isEmpty);
      for (var i = 0; i < 60; i++) {
        game.update(1);
      }
      expect(game.litter.on(game.map.bed.plot(plot)), isEmpty);
      expect(
        game.world.children.whereType<DebrisSprite>(),
        hasLength(game.debrisSprites.length),
      );
    },
  );

  testWithGame<TerrariumGame>(
    'a jar without litter has none',
    () => jar(withLitter: false),
    (game) async {
      await game.ready();
      expect(game.litter.pieces, isEmpty);
      expect(game.coveredPlots, isEmpty);
      expect(game.batches.keys.where((k) => k.startsWith('debris:')), isEmpty);
    },
  );

  test('a launch skims off flat and fast, fanned a little', () {
    // A gentle flick to the left still goes at least flingMin.
    final v = DebrisSprite.flingOf(const ui.Offset(-130, 0), 0.5, 0.5);
    expect(v.dx, lessThan(-DebrisSprite.flingMin * 0.9));
    expect(v.dy, lessThan(0), reason: 'a little pop up');
    expect(v.dy.abs(), lessThan(v.dx.abs() / 10), reason: 'mostly flat');
    final a = DebrisSprite.flingOf(const ui.Offset(-130, 0), 0.5, 0);
    final b = DebrisSprite.flingOf(const ui.Offset(-130, 0), 0.5, 1);
    expect(a.dy, isNot(b.dy), reason: 'fanned out');
    expect(DebrisSprite.flingOf(ui.Offset.zero, 0.5, 0.5), ui.Offset.zero);
  });
}
