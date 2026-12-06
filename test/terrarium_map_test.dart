import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

double distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final t =
      (((p - a).dx * ab.dx + (p - a).dy * ab.dy) /
              (ab.dx * ab.dx + ab.dy * ab.dy))
          .clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

/// Points every [step] art pixels along [points].
List<Offset> samplesAlong(List<Offset> points, {double step = 0.25}) {
  final out = <Offset>[];
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    final n = math.max(1, ((b - a).distance / step).ceil());
    for (var k = 0; k < n; k++) {
      out.add(Offset.lerp(a, b, k / n)!);
    }
  }
  return [...out, points.last];
}

/// Where a walk along [points] goes through a hill's face: wherever its
/// feet are behind [o] (above its `baseY`; on a hilltop, sorted so,
/// [TerrariumMap.sortRowAt]) and inside its outline on a stretch that
/// comes out in front of it, or came from in front, right up to where it does. (Behind a hill, a critter
/// may go inside its outline: it's hidden, as long as it's out in the clear
/// before it comes out in front. On a hilltop it sorts in front of its
/// hill.)
List<Offset> throughFace(TerrariumMap map, List<Offset> points, Occluder o) {
  final samples = samplesAlong(points);
  bool behind(Offset p) =>
      (map.topAt(p) == null ? p.dy : map.sortRowAt(p)) < o.baseY;
  final bad = <Offset>[];
  var start = 0;
  while (start < samples.length) {
    var end = start;
    while (end + 1 < samples.length &&
        behind(samples[end + 1]) == behind(samples[start])) {
      end++;
    }
    // Behind it, where the walk comes out in front (or came from in
    // front): its feet inside the outline right up to where it flips is
    // walking through the face. (Hidden behind it earlier on, then out in
    // the clear before it flips, is fine: it comes out from behind.)
    if (behind(samples[start])) {
      if (start > 0) {
        for (var k = start; k <= end && o.contains(samples[k]); k++) {
          bad.add(samples[k]);
        }
      }
      if (end < samples.length - 1) {
        for (var k = end; k >= start && o.contains(samples[k]); k--) {
          bad.add(samples[k]);
        }
      }
    }
    start = end + 1;
  }
  return bad;
}

/// Where a walk along [points] looks like it goes through [o]: its feet
/// show (outside the outline) but [o], sorted in front of it
/// ([TerrariumMap.sortRowAt]), covers it higher up in the columns of its
/// lower body ([bodyHalf] either side), while its bottom row there shows.
/// Its feet in the dirt along a hill's foot, with the hill's moss over its
/// shell, read as walking through the hill.
List<Offset> coveredAboveFeet(
  TerrariumMap map,
  List<Offset> points,
  Occluder o,
) {
  const bodyHalf = 6, bodyHeight = 22;
  final bad = <Offset>[];
  for (final p in samplesAlong(points, step: 0.5)) {
    if (map.sortRowAt(p) >= o.baseY || o.contains(p)) continue;
    columns:
    for (var dx = -bodyHalf; dx <= bodyHalf; dx++) {
      final x = p.dx + dx;
      final bottom = Offset(x, p.dy - 1);
      // Its bottom row there hidden (by this hill or another in front):
      // it's behind, not through.
      if (map.occluders.any(
        (h) => map.sortRowAt(p) < h.baseY && h.contains(bottom),
      )) {
        continue;
      }
      for (var up = 3; up <= bodyHeight; up++) {
        if (o.contains(Offset(x, p.dy - up))) {
          bad.add(p);
          break columns;
        }
      }
    }
  }
  return bad;
}

/// Every stretch a critter may walk without stopping: each part of each
/// shortest route, as [Wander] smooths it, cut back into one piece per edge
/// (at the point nearest each node it passes), since corners are rounded.
/// Smoothing ([Wander.smooth], two passes of corner cutting) bends an edge
/// only by the edges either side of it, so parts of up to three edges hold
/// every shape a walk takes.
Iterable<(String, List<Offset>)> walkedStretches(TerrariumMap map) sync* {
  final seen = <String>{};
  for (final a in map.nodes) {
    for (final b in map.nodes) {
      final route = map.route(a.id, b.id);
      if (route == null) continue;
      for (var i = 0; i < route.length; i++) {
        for (var j = i + 1; j < route.length && j <= i + 3; j++) {
          final part = route.sublist(i, j + 1);
          if (!seen.add(part.join('>'))) continue;
          final walk = samplesAlong(Wander.smooth(map.pathOf(part)));
          var from = 0;
          for (var k = 1; k < part.length; k++) {
            var to = walk.length - 1;
            if (k < part.length - 1) {
              final node = map.node(part[k]).at;
              to = from;
              for (var q = from; q < walk.length; q++) {
                if ((walk[q] - node).distance < (walk[to] - node).distance) {
                  to = q;
                }
              }
            }
            yield (
              '${part.join('>')} (${part[k - 1]}>${part[k]})',
              walk.sublist(from, to + 1),
            );
            from = to;
          }
        }
      }
    }
  }
}

void main() {
  const map = TerrariumMap.sunsetJar;

  group('the paths stay on ground a critter could stand on', () {
    test('no edge goes through a hill\'s face', () {
      final bad = <String>[];
      for (final e in map.edges) {
        final points = map.edgePoints(e.from, e.to);
        for (final o in map.occluders) {
          final through = throughFace(map, points, o);
          if (through.isNotEmpty) {
            bad.add('${e.from}>${e.to} through ${o.id} at ${through.first}');
          }
        }
      }
      expect(bad, isEmpty);
    });

    test('no walk goes through a hill\'s face, corners and all', () {
      final bad = <String>[];
      for (final (name, points) in walkedStretches(map)) {
        for (final o in map.occluders) {
          final through = throughFace(map, points, o);
          if (through.isNotEmpty) {
            bad.add('$name through ${o.id} at ${through.first}');
          }
        }
      }
      expect(bad, isEmpty);
    });

    test('no hill covers a walking critter above its feet', () {
      final bad = <String>[];
      for (final (name, points) in walkedStretches(map)) {
        for (final o in map.occluders) {
          final covered = coveredAboveFeet(map, points, o);
          if (covered.isNotEmpty) {
            bad.add('$name: ${o.id} over it at ${covered.first}');
          }
        }
      }
      expect(bad, isEmpty);
    });

    test('a critter on the dirt below a hill\'s foot sorts in front of it', () {
      const hill = Occluder('hill', [
        Offset(0, 0),
        Offset(20, 0),
        Offset(20, 6),
        Offset(0, 12),
      ], baseY: 12);
      const map = TerrariumMap(
        nodes: [],
        edges: [],
        plots: [],
        occluders: [hill],
      );
      // Below the hill's sloping foot, above its base: in front.
      expect(map.sortRowAt(const Offset(16, 9)), greaterThan(hill.baseY));
      expect(coveredAboveFeet(map, [const Offset(16, 9)], hill), isEmpty);
      // Behind it, or hidden inside it: by its own row.
      expect(map.sortRowAt(const Offset(10, -1)), -1);
      expect(map.sortRowAt(const Offset(4, 8)), 8);
      // Beside its end, the hill's whole column is above it: in front.
      expect(map.sortRowAt(const Offset(22, 8)), greaterThan(hill.baseY));
    });

    test('no node is where walking sorts it differently from flying', () {
      // A critter takes off and lands on the dirt's nodes: sorted the same
      // either way, so it never pops behind or in front of a hill as it
      // does. (It never flies from or to a hilltop's.)
      for (final n in map.restNodes) {
        expect(map.sortRowAt(n.at), n.at.dy, reason: n.id);
      }
    });

    test('no node on the dirt sits inside a hill or rock', () {
      final bad = [
        for (final n in map.restNodes)
          for (final o in map.occluders)
            if (o.contains(n.at)) '${n.id} in ${o.id}',
      ];
      expect(bad, isEmpty);
    });

    test('every node and bend is on the ground band, inside the glass', () {
      for (final e in map.edges) {
        for (final p in map.edgePoints(e.from, e.to)) {
          expect(TerrariumArt.groundBand.contains(p), isTrue, reason: '$p');
          expect(TerrariumArt.glass.contains(p), isTrue, reason: '$p');
        }
      }
    });

    test('the graph is connected', () {
      for (final a in map.nodes) {
        for (final b in map.nodes) {
          expect(map.route(a.id, b.id), isNotNull, reason: '${a.id}>${b.id}');
        }
      }
    });

    test('the check catches a path through a hill\'s face', () {
      const hill = Occluder('hill', [
        Offset(0, 0),
        Offset(10, 0),
        Offset(10, 10),
        Offset(0, 10),
      ], baseY: 9);
      const map = TerrariumMap(
        nodes: [],
        edges: [],
        plots: [],
        occluders: [hill],
      );
      // Straight down through it: caught.
      expect(
        throughFace(map, [const Offset(5, -2), const Offset(5, 12)], hill),
        isNotEmpty,
      );
      // Round its end: fine.
      expect(
        throughFace(map, [
          const Offset(5, -2),
          const Offset(12, -2),
          const Offset(12, 10),
          const Offset(5, 12),
        ], hill),
        isEmpty,
      );
      // Hidden inside it, then out past its end before coming round in
      // front: fine.
      expect(
        throughFace(map, [
          const Offset(2, 5),
          const Offset(12, 5),
          const Offset(12, 12),
        ], hill),
        isEmpty,
      );
      // Behind it all the way, hidden inside it: fine.
      expect(
        throughFace(map, [const Offset(2, 5), const Offset(8, 6)], hill),
        isEmpty,
      );
    });
  });

  group('hilltops', () {
    final rest = {for (final n in map.restNodes) n.id};
    final onTop = [
      for (final n in map.nodes)
        if (!rest.contains(n.id)) n,
    ];

    test('every center bed plot has a spot each side, on its hill\'s top', () {
      for (final plot in map.plots.where((p) => p.hill == 'centerHill')) {
        for (final side in PlantSide.values) {
          final node = map.spotNode(plot.id, side);
          expect(node, isNotNull, reason: '${plot.id} $side');
          expect(node!.at, plot.eatAt(side), reason: node.id);
          expect(map.topAt(node.at)?.hill, plot.hill, reason: node.id);
          expect(map.occluder(plot.hill!).contains(node.at), isTrue);
        }
      }
      // A plot on a hill with no walkable top has none.
      expect(map.spotNode('front1', PlantSide.left), isNull);
    });

    test(
      'a spot is a reach to the side of its plant, a coarse row in front',
      () {
        final plot = map.bed.plot('bed2');
        expect(plot.eatAt(PlantSide.left), plot.foot + const Offset(-38, 2));
        expect(plot.eatAt(PlantSide.right), plot.foot + const Offset(38, 2));
      },
    );

    test('each top joins the dirt by one ramp, from outside its hill', () {
      for (final top in map.tops) {
        final hill = map.occluder(top.hill);
        final ramps =
            [
              for (final e in map.edges)
                if (rest.contains(e.from) != rest.contains(e.to)) e,
            ].where(
              (e) =>
                  top.contains(map.node(e.from).at) ||
                  top.contains(map.node(e.to).at),
            );
        expect(ramps, hasLength(1), reason: top.hill);
        final foot = rest.contains(ramps.single.from)
            ? ramps.single.from
            : ramps.single.to;
        expect(hill.contains(map.node(foot).at), isFalse);
      }
    });

    test('walks between the dirt\'s nodes never go up a hilltop', () {
      for (final a in rest) {
        for (final b in rest) {
          final route = map.route(a, b)!;
          expect(route.every(rest.contains), isTrue, reason: '$a>$b');
        }
      }
      // and the dirt's paths keep off the tops
      for (final e in map.edges) {
        if (!rest.contains(e.from) || !rest.contains(e.to)) continue;
        for (final p in samplesAlong(map.edgePoints(e.from, e.to))) {
          expect(map.topAt(p), isNull, reason: '${e.from}>${e.to} at $p');
        }
      }
      expect(onTop, isNotEmpty);
    });

    test('a critter eating sorts in front of its hill and the plant it '
        'eats, behind the plants in front and the next hill', () {
      final hill = map.occluder('centerHill');
      double plant(String plot) => map.standingRow(
        hill,
        map.bed.footOf(plot).dy,
        TerrariumMap.plantSteps,
      );
      double soil(String plot) => plant(plot) - 1 / 16;
      final bed1Right = map.bed.plot('bed1').eatAt(PlantSide.right);
      final eater = map.sortRowAt(bed1Right);
      expect(eater - 1 / 16, greaterThan(hill.baseY), reason: 'its shadow');
      expect(eater, greaterThan(plant('bed1')));
      // in front of its neighbor in the back row too, which it stands by
      expect(eater, greaterThan(plant('bed2')));
      // behind the front row and its soil
      expect(eater, lessThan(soil('bed4')));
      expect(eater, lessThan(soil('bed5')));
      // and the big rock, in front of the hill
      expect(eater, lessThan(map.occluder('bigRock').baseY));
      // Eating from the front row, it's in front of all of them.
      final bed5Right = map.bed.plot('bed5').eatAt(PlantSide.right);
      expect(map.sortRowAt(bed5Right), greaterThan(plant('bed5')));
      // Plants: the back row behind the front, each soil behind its plant.
      expect(plant('bed1'), lessThan(soil('bed4')));
      expect(soil('bed1'), greaterThan(hill.baseY));
      // Coming down the ramp, behind the back row, it's behind its plants
      // but still in front of the hill.
      final ramp = map.sortRowAt(const Offset(224, 320));
      expect(ramp, lessThan(soil('bed2')));
      expect(ramp - 1 / 16, greaterThan(hill.baseY));
    });

    test('on a hilltop a critter hazes like its hill', () {
      final spot = map.bed.plot('bed4').eatAt(PlantSide.left);
      expect(map.hazeRowAt(spot), map.occluder('centerHill').baseY);
      // on the dirt behind a hill, by its own row
      expect(map.hazeRowAt(map.node('back').at), map.node('back').at.dy);
    });
  });

  test('ids are unique and edges join known nodes', () {
    final ids = map.nodes.map((n) => n.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(map.plots.map((l) => l.id).toSet().length, map.plots.length);
    expect(map.occluders.map((o) => o.id).toSet().length, map.occluders.length);
    for (final e in map.edges) {
      expect(ids, containsAll([e.from, e.to]));
      expect(e.from, isNot(e.to));
    }
  });

  test('every node can reach every other along the paths', () {
    for (final n in map.nodes) {
      expect(map.route(map.nodes.first.id, n.id), isNotNull, reason: n.id);
    }
  });

  test('routes are shortest walks', () {
    final route = map.route('leftNook', 'frontWest')!;
    expect(route.first, 'leftNook');
    expect(route.last, 'frontWest');
    expect(route, [
      'leftNook',
      'left',
      'middleWest',
      'middle',
      'middleSouth',
      'front',
      'frontWest',
    ]);
    expect(map.route('back', 'back'), ['back']);
  });

  test('paths lie on the ground, inside the glass', () {
    for (final p in [for (final n in map.nodes) n.at]) {
      expect(TerrariumArt.groundBand.contains(p), isTrue, reason: '$p');
      expect(TerrariumArt.glass.contains(p), isTrue, reason: '$p');
    }
  });

  test('each hill front has its base at or below its outline', () {
    for (final o in map.occluders) {
      expect(o.outline.length, greaterThanOrEqualTo(3), reason: o.id);
      expect(o.baseY, greaterThan(o.bounds.top), reason: o.id);
      expect(o.baseY, lessThanOrEqualTo(o.bounds.bottom + 1), reason: o.id);
    }
  });

  test('Occluder.contains handles a simple square', () {
    const square = Occluder('sq', [
      Offset(0, 0),
      Offset(10, 0),
      Offset(10, 10),
      Offset(0, 10),
    ], baseY: 10);
    expect(square.contains(const Offset(5, 5)), isTrue);
    expect(square.contains(const Offset(15, 5)), isFalse);
    expect(square.bounds, const Rect.fromLTRB(0, 0, 10, 10));
  });

  test('the back path runs behind the center hill', () {
    const hill = 'centerHill';
    final center = map.occluders.firstWhere((o) => o.id == hill);
    final a = map.node('back').at, b = map.node('leftMid').at;
    final behind = [for (var t = 0.0; t <= 1; t += 0.05) Offset.lerp(a, b, t)!]
        .where((p) => center.contains(p) && p.dy < center.baseY);
    expect(behind, isNotEmpty);
    // The front path is in front of it.
    expect(map.node('front').at.dy, greaterThan(center.baseY));
  });
}
