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
  const map = TerrariumMap.sunsetJar;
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

    test('the center bed has a back row and a front row', () {
      final bedPlots = map.plots.where((p) => p.hill == 'centerHill');
      final back = bedPlots.where(bed.inBackRow).map((p) => p.id);
      final front = bedPlots.where((p) => !bed.inBackRow(p)).map((p) => p.id);
      expect(back, ['bed1', 'bed2', 'bed3']);
      expect(front, ['bed4', 'bed5']);
      // The front row sits between the back row's plots.
      for (final id in ['bed4', 'bed5']) {
        final x = bed.footOf(id).dx;
        expect(
          back.any((b) => (bed.footOf(b).dx - x).abs() == 26),
          isTrue,
          reason: id,
        );
      }
    });

    test('every kind of plant fits, and the grown mushroom has room', () {
      for (final type in testContent.plants) {
        expect(bed.openSpots(type, const {}), isNotEmpty, reason: type.id);
      }
      expect(bed.freePlots(const {}), map.plots.length);
      // As tall as the ladybug: it fits the back hills and the center bed
      // and the ledge, but not the front hills, kept for short plants.
      final mushroom = testContent.plant('mushroom');
      final open = bed.openSpots(mushroom, const {});
      expect(open, hasLength(10));
      expect(open.where((id) => id.startsWith('front')), isEmpty);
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
        Plant('mushroom', plot: 'bed4'),
        Plant('mushroom', plot: 'bed1'),
        Plant('mushroom', plot: 'bed2'),
      ],
    ),
    (game) async {
      await game.ready();
      final mushroom = testContent.plant('mushroom');
      expect(game.plantFeet, [
        for (final id in ['bed4', 'bed1', 'bed2']) map.bed.footOf(id),
      ]);
      final byPlot = {for (final s in game.plantSprites) s.plant.plot: s};
      expect(byPlot['bed4']!.priority, greaterThan(byPlot['bed1']!.priority));
      // The back row's two tie in depth; drawn back to front by foot.
      expect(byPlot['bed1']!.priority, byPlot['bed2']!.priority);
      for (final s in game.plantSprites) {
        expect(s.position.x + mushroom.foot.dx, s.foot.dx);
      }
    },
  );
}
