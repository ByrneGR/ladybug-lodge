import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';

/// A plant for the rules: [span] squares, [height] tall.
class Shape implements Footprint {
  const Shape(this.span, [this.height = 10]);
  @override
  final int span;
  @override
  final double height;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.sunsetJar;
  final bed = map.bed;
  const one = Shape(1), two = Shape(2);

  group('the jar\'s levels', () {
    test('every square\'s foot stands on its level\'s hill, in reach', () {
      for (final l in map.levels) {
        expect(l.columns, greaterThanOrEqualTo(2), reason: l.id);
        for (final span in [1, 2]) {
          for (var c = 0; c + span <= l.columns; c++) {
            final foot = bed.footOf(Shape(span), (level: l.id, column: c));
            final why = '${l.id} column $c, span $span: $foot';
            expect(foot.dx, foot.dx.roundToDouble(), reason: why);
            expect(foot.dy, foot.dy.roundToDouble(), reason: why);
            // On its hill's moss, not a hill in front (which would cover
            // it) or the wall behind.
            expect(map.standingOn(foot)?.id, l.hill, reason: why);
            // A row back (where nestling may stagger it) too.
            expect(
              map.standingOn(foot.translate(0, -Nestling.stagger))?.id,
              l.hill,
              reason: why,
            );
            expect(TerrariumArt.glass.contains(foot), isTrue, reason: why);
            expect(TerrariumArt.groundBand.contains(foot), isTrue);
            // Always on screen: the view fits the jar's core.
            expect(
              foot.dx,
              inInclusiveRange(TerrariumArt.core.left, TerrariumArt.core.right),
              reason: why,
            );
          }
        }
      }
    });

    test('the tallest plant a level takes stays under the window', () {
      final sill = TerrariumArt.windowPanes.last.bottom;
      for (final l in map.levels) {
        for (var c = 0; c < l.columns; c++) {
          final foot = bed.footOf(one, (level: l.id, column: c));
          expect(
            foot.dy - Nestling.stagger - l.maxHeight,
            greaterThan(sill),
            reason: l.id,
          );
        }
      }
    });

    test('every kind of plant fits, and the bed holds a jar\'s worth', () {
      for (final type in testContent.plants) {
        expect(type.span, greaterThanOrEqualTo(1), reason: type.id);
        expect(bed.openSpots(type, const {}), isNotEmpty, reason: type.id);
      }
      final squares = bed.freeSquares(const {});
      expect(squares, inInclusiveRange(24, 40));
      // Filled with mushrooms, one at a time where findSpot likes.
      final mushroom = testContent.plant('mushroom');
      final taken = <PlotCell>{};
      var planted = 0;
      for (PlotCell? c; (c = bed.findSpot(mushroom, taken)) != null;) {
        taken.addAll(MossBed.cellsOf(mushroom, c!));
        planted++;
      }
      // The grown mushroom is as tall as the ladybug, so it only fits the
      // roomy levels in the jar's middle: a handful, not a crowd.
      expect(planted, inInclusiveRange(4, 8));
    });

    test('the mushroom fits the levels its kind is drawn for', () {
      final mushroom = testContent.plant('mushroom');
      expect(mushroom.span, 2);
      expect(mushroom.height, 32);
      // The soil patch is two squares wide.
      expect(mushroom.patch.size.width, MossBed.square * 2);
    });
  });

  group('MossBed', () {
    const level = MossLevel(
      'row',
      hill: null,
      left: 10,
      right: 62,
      y: 100,
      slope: 0.25,
      maxHeight: 30,
    );
    const small = MossBed([level]);
    const tall = Shape(2, 31);

    test('a level is split into squares, feet on its line', () {
      expect(level.columns, 4);
      // Two squares: the foot is under their middle, on the slope.
      expect(
        small.footOf(two, (level: 'row', column: 0)),
        const Offset(23, 103),
      );
      expect(
        small.footOf(one, (level: 'row', column: 3)),
        const Offset(56, 111),
      );
    });

    test('a plant fits where its squares are free and it has headroom', () {
      final taken = MossBed.cellsOf(two, (level: 'row', column: 1)).toSet();
      expect(taken, {(level: 'row', column: 1), (level: 'row', column: 2)});
      expect(small.canPlace(two, (level: 'row', column: 1), const {}), isTrue);
      expect(small.canPlace(two, (level: 'row', column: 3), const {}), isFalse);
      expect(small.canPlace(two, (level: 'row', column: 0), taken), isFalse);
      expect(small.canPlace(one, (level: 'row', column: 0), taken), isTrue);
      expect(
        small.canPlace(tall, (level: 'row', column: 0), const {}),
        isFalse,
      );
    });

    test('says why not in a few words', () {
      final taken = {(level: 'row', column: 1), (level: 'row', column: 2)};
      String? why(Footprint p, int column, [Set<PlotCell> t = const {}]) =>
          small.whyNot(p, (level: 'row', column: column), t);
      expect(why(two, 0), isNull);
      expect(why(tall, 0), 'Too tall for here');
      expect(why(one, 1, taken), 'Something is already here');
      expect(why(two, 1, taken), 'Something is already here');
      // One square free next to a taken one: looks open, isn't for two.
      expect(why(two, 0, taken), 'Needs 2 open squares side by side');
      expect(why(two, 3), 'Needs 2 open squares side by side');
      expect(why(one, 4), 'No room to grow here');
      expect(
        small.whyNot(one, (level: 'nowhere', column: 0), const {}),
        'No room to grow here',
      );
    });

    test('lists open squares and counts the free ones', () {
      final taken = {(level: 'row', column: 1)};
      expect(small.openSpots(two, taken), [(level: 'row', column: 2)]);
      expect(small.openSpots(tall, const {}), isEmpty);
      expect(small.freeSquares(taken), 3);
    });

    test('finds a spot with room around it, then near the middle', () {
      const wide = MossLevel(
        'wide',
        hill: null,
        left: 10,
        right: 114,
        y: 100,
        maxHeight: 30,
      );
      const bed = MossBed([wide]);
      // Empty: the two squares nearest the middle (88).
      expect(bed.findSpot(two, const {}), (level: 'wide', column: 5));
      // Something there: not right beside it, then nearest the middle.
      final taken = {(level: 'wide', column: 6)};
      expect(bed.findSpot(two, taken), (level: 'wide', column: 3));
      // Full: none.
      final full = {for (var c = 0; c < 8; c++) (level: 'wide', column: c)};
      expect(bed.findSpot(one, full), isNull);
    });

    test('settles a plant on the free square nearest a point', () {
      final taken = {(level: 'row', column: 0)};
      expect(small.nearestSpot(one, const Offset(10, 100), taken), (
        level: 'row',
        column: 1,
      ));
      expect(
        small.nearestSpot(two, const Offset(10, 100), {
          (level: 'row', column: 1),
          (level: 'row', column: 2),
        }),
        isNull,
      );
    });

    test('a finger near a level picks the square under it', () {
      expect(small.cellNear(one, const Offset(30, 105)), (
        level: 'row',
        column: 1,
      ));
      // A wide plant centers on the finger, and stays on the level.
      expect(small.cellNear(two, const Offset(36, 106)), (
        level: 'row',
        column: 1,
      ));
      expect(small.cellNear(two, const Offset(70, 113)), (
        level: 'row',
        column: 2,
      ));
      // Too far above or beside it: none.
      expect(small.cellNear(one, const Offset(30, 80)), isNull);
      expect(small.cellNear(one, const Offset(90, 100)), isNull);
    });

    test('on the jar, a finger on a hill\'s level picks that level', () {
      final at = bed.footOf(two, (level: 'frontRight', column: 1));
      expect(bed.cellNear(two, at), (level: 'frontRight', column: 1));
    });
  });

  group('Nestling', () {
    const level = MossLevel(
      'row',
      hill: null,
      left: 0,
      right: 104,
      y: 100,
      maxHeight: 30,
    );
    const bed = MossBed([level]);
    List<Offset> feet(List<(int, Footprint)> plants) => Nestling.feet(bed, [
      for (final (column, footprint) in plants)
        (cell: (level: 'row', column: column), footprint: footprint),
    ]);

    test('a plant on its own stays on its squares', () {
      expect(feet([(0, two)]), [const Offset(13, 100)]);
    });

    test('neighbors are drawn a fifth closer, back pairs a row back', () {
      // Squares 0-1 and 2-3: feet 13 and 39, middle 26.
      final out = feet([(2, two), (0, two)]);
      expect(out[1].dx, (13 + (26 - 13) * Nestling.pull).roundToDouble());
      expect(out[0].dx, (39 - (39 - 26) * Nestling.pull).roundToDouble());
      expect(out[1].dy, 100);
      expect(out[0].dy, 100 - Nestling.stagger, reason: 'an odd pair');
      expect(out[1].dx, greaterThan(13));
      expect(out[0].dx, lessThan(39));
    });

    test('a gap between them keeps them apart', () {
      expect(feet([(0, two), (4, two)]), [
        const Offset(13, 100),
        const Offset(65, 100),
      ]);
    });

    test('plants on other levels never pull together', () {
      final out = Nestling.feet(map.bed, [
        (cell: (level: 'centerBack', column: 0), footprint: two),
        (cell: (level: 'centerFront', column: 0), footprint: two),
      ]);
      expect(out, [
        map.bed.footOf(two, (level: 'centerBack', column: 0)),
        map.bed.footOf(two, (level: 'centerFront', column: 0)),
      ]);
    });
  });

  testWithGame<TerrariumGame>(
    'plants are drawn nestled, the one in front over the one behind',
    () => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: const [
        Plant('mushroom', cell: (level: 'centerFront', column: 0)),
        Plant('mushroom', cell: (level: 'centerBack', column: 0)),
        Plant('mushroom', cell: (level: 'centerBack', column: 2)),
      ],
    ),
    (game) async {
      await game.ready();
      final mushroom = testContent.plant('mushroom');
      // The two on the back row are neighbors: drawn closer together.
      final a = map.bed.footOf(mushroom, (level: 'centerBack', column: 0));
      final b = map.bed.footOf(mushroom, (level: 'centerBack', column: 2));
      expect(game.plantFeet[1].dx, greaterThan(a.dx));
      expect(game.plantFeet[2].dx, lessThan(b.dx));
      final sprites = {for (final s in game.plantSprites) s.foot: s};
      expect(sprites.keys, unorderedEquals(game.plantFeet));
      // All on one hill, so they tie in depth: the front row draws last.
      final front = sprites[game.plantFeet[0]]!;
      final back = sprites[game.plantFeet[1]]!;
      expect(front.priority, back.priority);
      final drawn = game.world.children.toList();
      expect(drawn.indexOf(front), greaterThan(drawn.indexOf(back)));
      // Their shadows are on the ground at the drawn feet.
      for (final s in game.plantSprites) {
        expect(s.position.x + mushroom.foot.dx, s.foot.dx);
      }
    },
  );
}
