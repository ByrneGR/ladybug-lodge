import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/terrarium_map.dart';

double distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final t =
      (((p - a).dx * ab.dx + (p - a).dy * ab.dy) /
              (ab.dx * ab.dx + ab.dy * ab.dy))
          .clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

void main() {
  const map = TerrariumMap.sunsetJar;

  test('ids are unique and edges join known nodes', () {
    final ids = map.nodes.map((n) => n.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(map.spots.map((s) => s.id).toSet().length, map.spots.length);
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
      'leftMid',
      'middleWest',
      'middle',
      'middleSouth',
      'front',
      'frontWest',
    ]);
    expect(map.route('back', 'back'), ['back']);
  });

  test('paths and spots lie on the ground, inside the glass', () {
    for (final p in [
      for (final n in map.nodes) n.at,
      for (final s in map.spots) s.at,
    ]) {
      expect(TerrariumArt.groundBand.contains(p), isTrue, reason: '$p');
      expect(TerrariumArt.glass.contains(p), isTrue, reason: '$p');
    }
  });

  test('planting spots keep off the paths', () {
    for (final s in map.spots) {
      for (final e in map.edges) {
        final d = distanceToSegment(
          s.at,
          map.node(e.from).at,
          map.node(e.to).at,
        );
        expect(
          d,
          greaterThan(s.radius * 0.5),
          reason: '${s.id} sits on ${e.from}-${e.to}',
        );
      }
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
