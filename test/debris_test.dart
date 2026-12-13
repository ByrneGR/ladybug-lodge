import 'dart:io';
import 'dart:math' as math;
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

  group('falling in', () {
    test('leaves and fronds flutter; twigs drop', () {
      expect(testContent.debrisKind('leaf')!.fall, DebrisFall.flutter);
      expect(testContent.debrisKind('frond')!.fall, DebrisFall.flutter);
      expect(testContent.debrisKind('twig')!.fall, DebrisFall.drop);
    });

    /// Steps [sprite] in 60ths of a second until it's landed (at most
    /// [most] seconds), calling [each] after every step.
    void fall(DebrisSprite sprite, void Function() each, {double most = 6}) {
      for (var i = 0; i < most * 60 && sprite.dropping; i++) {
        sprite.update(1 / 60);
        each();
      }
    }

    for (final kind in ['leaf', 'twig']) {
      testWithGame<TerrariumGame>(
        'a $kind waits its turn, falls in on whole pixels and lands as it '
        'lies',
        jar,
        (game) async {
          await game.ready();
          final sprite = game.debrisSprites.values.firstWhere(
            (s) => s.kind.id == kind,
          );
          final lies = sprite.debris;
          final cell = sprite.slot.cell;
          var landed = 0;
          sprite
            ..onLanded = ((at) {
              landed++;
              expect(at, lies.at);
            })
            ..fallIn(delay: 0.5);
          expect(sprite.waiting, isTrue);
          expect(sprite.shadowShare, 0, reason: 'no shadow before it falls');
          final flutter = kind == 'leaf';
          final top = flutter
              ? DebrisSprite.flutterHeight.$2
              : DebrisSprite.dropHeight.$2;
          var t = 0.0, flips = 0, highest = 0.0, lastShare = 0.0;
          var lastCell = cell;
          fall(sprite, () {
            t += 1 / 60;
            if (t < 0.5 - 1e-9) {
              expect(sprite.waiting, isTrue, reason: 'at $t');
              return;
            }
            final at = sprite.topLeft;
            expect(at.dx, at.dx.roundToDouble());
            expect(at.dy, at.dy.roundToDouble());
            expect(sprite.lift, lessThanOrEqualTo(top));
            expect(sprite.lift, greaterThanOrEqualTo(0));
            highest = sprite.lift > highest ? sprite.lift : highest;
            if (sprite.slot.cell != lastCell) flips++;
            lastCell = sprite.slot.cell;
            if (sprite.lift > 2) {
              expect(
                sprite.shadowShare,
                greaterThanOrEqualTo(lastShare),
                reason: 'its shadow grows as it comes down',
              );
              lastShare = sprite.shadowShare;
            }
          });
          expect(sprite.dropping, isFalse);
          expect(landed, 1);
          expect(sprite.at, lies.at, reason: 'where it lies');
          expect(sprite.slot.cell, cell, reason: 'as it lies');
          expect(sprite.shadowShare, 1);
          expect(highest, greaterThan(top * 0.6), reason: 'from up high');
          if (flutter) {
            expect(flips, greaterThanOrEqualTo(4), reason: 'it turns over');
            expect(t, greaterThan(DebrisSprite.flutterTime.$1));
          } else {
            expect(flips, 0, reason: 'a twig drops straight');
            expect(t, lessThan(1.5), reason: 'faster than a leaf');
          }
        },
      );
    }

    testWithGame<TerrariumGame>(
      'opening the jar, its litter is already lying there',
      jar,
      (game) async {
        await game.ready();
        game.update(1 / 60);
        expect(game.debrisSprites.values.where((s) => s.dropping), isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'a new day\'s litter falls in one piece after another',
      () => TerrariumGame(
        content: testContent,
        now: FakeClock(planted).call,
        litterPlots: Litter.everyPlot(TerrariumMap.planter.bed),
        random: math.Random(3),
      ),
      (game) async {
        await game.ready();
        final before = game.debrisSprites.keys.toSet();
        await game.skipAhead(const Duration(days: 1));
        game.update(0);
        final fresh = [
          for (final e in game.debrisSprites.entries)
            if (!before.contains(e.key)) e.value,
        ];
        expect(fresh, isNotEmpty);
        expect(fresh.every((s) => s.dropping), isTrue);
        final waiting = fresh.where((s) => s.waiting).length;
        expect(waiting, greaterThan(0), reason: 'staggered');
        expect(waiting, lessThan(fresh.length), reason: 'one starts at once');
        final most =
            fresh.length * TerrariumGame.fallStagger.$2 +
            DebrisSprite.flutterTime.$2 +
            1;
        for (var i = 0; i < most * 60; i++) {
          game.update(1 / 60);
        }
        expect(fresh.where((s) => s.dropping), isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion a new day\'s litter is just there',
      jar,
      (game) async {
        await game.ready();
        game.reduceMotion = true;
        await game.skipAhead(const Duration(days: 1));
        game.update(0);
        expect(game.debrisSprites.values.where((s) => s.dropping), isEmpty);
      },
    );
  });
}
