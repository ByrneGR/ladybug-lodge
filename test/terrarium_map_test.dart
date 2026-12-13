import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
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
/// before it comes out in front.)
List<Offset> throughFace(TerrariumMap map, List<Offset> points, Occluder o) {
  final samples = samplesAlong(points);
  bool behind(Offset p) => p.dy < o.baseY;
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
  final b = o.bounds;
  for (final p in samplesAlong(points, step: 0.5)) {
    // The part of its body checked below (its columns, from 3 to
    // [bodyHeight] up) clear of [o]'s box: [o] can't cover any of it.
    if (p.dx + bodyHalf < b.left ||
        p.dx - bodyHalf > b.right ||
        p.dy - 3 < b.top ||
        p.dy - bodyHeight > b.bottom) {
      continue;
    }
    final row = map.sortRowAt(p);
    if (row >= o.baseY || o.contains(p)) continue;
    columns:
    for (var dx = -bodyHalf; dx <= bodyHalf; dx++) {
      final x = p.dx + dx;
      final bottom = Offset(x, p.dy - 1);
      // Its bottom row there hidden (by this hill or another in front):
      // it's behind, not through.
      if (map.occluders.any((h) => row < h.baseY && h.contains(bottom))) {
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
  const map = TerrariumMap.planter;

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
      // A critter takes off and lands on the nodes: sorted the same either
      // way, so it never pops behind or in front of a prop as it does.
      for (final n in map.nodes) {
        expect(map.sortRowAt(n.at), n.at.dy, reason: n.id);
      }
    });

    test('no node sits inside a prop', () {
      final bad = [
        for (final n in map.nodes)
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
    // Down the stairs, step by step.
    expect(map.route('upperStairsTop', 'upperStairsFoot'), [
      'upperStairsTop',
      'upperStairs',
      'upperStairsFoot',
    ]);
    // From the top terrace to the front one, down both stairs in turn:
    // the walls are the only way down.
    final route = map.route('back', 'front')!;
    expect(route.first, 'back');
    expect(route.last, 'front');
    final upper = route.indexOf('upperStairs');
    final lower = route.indexOf('lowerStairs');
    expect(upper, greaterThan(0));
    expect(lower, greaterThan(upper));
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
}
