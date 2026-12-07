import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';

/// A plant for the rules: [height] tall.
class Shape implements Footprint {
  const Shape([this.height = 10]);
  @override
  final double height;
}

/// A plot's soil patch, as `MossBed.plotNear` sees it.
Rect patchOf(Plot p) => Rect.fromLTRB(
  p.foot.dx - MossBed.plotWidth / 2,
  p.foot.dy - 6,
  p.foot.dx + MossBed.plotWidth / 2,
  p.foot.dy + 8,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.lodge;
  final bed = map.bed;

  group('the jar\'s plots', () {
    test('every plot stands on its hill, in reach', () {
      expect(map.plots.map((p) => p.id).toSet(), hasLength(map.plots.length));
      for (final p in map.plots) {
        final foot = p.foot, why = '${p.id}: $foot';
        expect(foot.dx, foot.dx.roundToDouble(), reason: why);
        expect(foot.dy, foot.dy.roundToDouble(), reason: why);
        // On its hill's moss, not a hill in front (which would cover it) or
        // the wall behind; a row back too.
        expect(map.standingOn(foot)?.id, p.hill, reason: why);
        expect(map.standingOn(foot.translate(0, -2))?.id, p.hill, reason: why);
        expect(TerrariumArt.glass.contains(foot), isTrue, reason: why);
        expect(TerrariumArt.groundBand.contains(foot), isTrue, reason: why);
        // Its whole soil patch is always on screen: the view fits the core.
        final patch = patchOf(p);
        expect(patch.left, greaterThanOrEqualTo(TerrariumArt.core.left));
        expect(patch.right, lessThanOrEqualTo(TerrariumArt.core.right));
      }
    });

    test('no two plots\' soil patches overlap', () {
      for (final a in map.plots) {
        for (final b in map.plots) {
          if (identical(a, b)) continue;
          final o = patchOf(a).intersect(patchOf(b));
          final overlaps = o.width > 0 && o.height > 0;
          expect(overlaps, isFalse, reason: '${a.id} and ${b.id}');
        }
      }
    });

    test('the tallest plant a plot takes stays under the window', () {
      final sill = TerrariumArt.windowPanes.last.bottom;
      for (final p in map.plots) {
        expect(p.foot.dy - p.maxHeight, greaterThan(sill), reason: p.id);
      }
    });

    test('the plots are on the open floor, in a grid of rows', () {
      // No hills in the planter: every plot is on the floor, none in a
      // back row behind another on its hill.
      for (final p in map.plots) {
        expect(p.hill, isNull, reason: p.id);
        expect(bed.inBackRow(p), isFalse, reason: p.id);
      }
      // Its columns far enough apart that a critter eating from either side
      // has room between two plants.
      for (final a in map.plots) {
        for (final b in map.plots) {
          if (a == b || (a.foot.dy - b.foot.dy).abs() > 12) continue;
          expect(
            (a.foot.dx - b.foot.dx).abs(),
            greaterThanOrEqualTo(2 * MossBed.eatReach),
            reason: '${a.id} ${b.id}',
          );
        }
      }
    });

    test('every kind of plant fits, and the grown mushroom has room', () {
      for (final type in testContent.plants) {
        expect(bed.openSpots(type, const {}), isNotEmpty, reason: type.id);
      }
      expect(bed.freePlots(const {}), map.plots.length);
      // As tall as the ladybug: it fits every plot.
      final mushroom = testContent.plant('mushroom');
      final open = bed.openSpots(mushroom, const {});
      expect(open, hasLength(map.plots.length));
      // Filled one at a time where findSpot likes, every plot it fits.
      final taken = <String>{};
      for (String? p; (p = bed.findSpot(mushroom, taken)) != null;) {
        taken.add(p!);
      }
      expect(taken, unorderedEquals(open));
    });

    test('the mushroom\'s soil patch is a plot wide', () {
      final mushroom = testContent.plant('mushroom');
      expect(mushroom.height, 64);
      expect(mushroom.patch.size.width, MossBed.plotWidth);
    });
  });

  group('MossBed', () {
    const small = MossBed([
      Plot('a', foot: Offset(40, 200), hill: 'h', maxHeight: 40),
      Plot('b', foot: Offset(92, 200), hill: 'h', maxHeight: 40),
      Plot('c', foot: Offset(66, 214), hill: 'h', maxHeight: 24),
      Plot('far', foot: Offset(240, 200), hill: null, maxHeight: 80),
    ]);
    const short = Shape(20), tall = Shape(32);

    test('a plant takes a plot of its own, if it\'s low enough', () {
      expect(small.canPlace(short, 'a', const {}), isTrue);
      expect(
        small.whyNot(short, 'a', const {'a'}),
        'Something is already here',
      );
      expect(small.whyNot(tall, 'c', const {}), 'Too tall for here');
      expect(small.whyNot(short, 'nowhere', const {}), 'No room to grow here');
      expect(small.openSpots(short, const {'b'}), ['a', 'c', 'far']);
      expect(small.openSpots(tall, const {'b'}), ['a', 'far']);
      expect(small.freePlots(const {'a', 'b'}), 2);
    });

    test('the back row is behind another plot on its hill', () {
      expect(small.inBackRow(small.plot('a')), isTrue);
      expect(small.inBackRow(small.plot('c')), isFalse);
      expect(small.inBackRow(small.plot('far')), isFalse, reason: 'no hill');
    });

    test('settling finds the nearest open plot it fits', () {
      expect(small.nearestSpot(short, const Offset(80, 200), const {}), 'b');
      expect(small.nearestSpot(short, const Offset(80, 200), const {'b'}), 'c');
      expect(small.nearestSpot(tall, const Offset(80, 200), const {'b'}), 'a');
      expect(
        small.nearestSpot(short, Offset.zero, const {'a', 'b', 'c', 'far'}),
        isNull,
      );
      expect(small.findSpot(short, const {}, middle: 220), 'far');
    });

    test('a finger picks the plot whose patch it\'s on, or near', () {
      expect(small.plotNear(const Offset(40, 200)), 'a');
      expect(
        small.plotNear(const Offset(18, 196)),
        'a',
        reason: 'in its patch',
      );
      expect(small.plotNear(const Offset(8, 200)), 'a', reason: 'in reach');
      expect(small.plotNear(const Offset(8, 200), reach: 0), isNull);
      expect(small.plotNear(const Offset(160, 200)), isNull);
      // Just below one patch and in another, the one it's in.
      expect(small.plotNear(const Offset(62, 210)), 'c');
      expect(small.plotNear(const Offset(50, 198)), 'a');
    });
  });

  testWithGame<TerrariumGame>(
    'plants stand on their plots, the front row over the back',
    () => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: const [
        Plant('mushroom', plot: 'r3c1'),
        Plant('mushroom', plot: 'r2c1'),
        Plant('mushroom', plot: 'r3c2'),
      ],
    ),
    (game) async {
      await game.ready();
      final mushroom = testContent.plant('mushroom');
      expect(game.plantFeet, [
        for (final id in ['r3c1', 'r2c1', 'r3c2']) map.bed.footOf(id),
      ]);
      final byPlot = {for (final s in game.plantSprites) s.plant.plot: s};
      expect(byPlot['r3c1']!.priority, greaterThan(byPlot['r2c1']!.priority));
      // Two on one row tie in depth.
      expect(byPlot['r3c1']!.priority, byPlot['r3c2']!.priority);
      for (final s in game.plantSprites) {
        expect(s.position.x + mushroom.foot.dx, s.foot.dx);
      }
    },
  );
}
