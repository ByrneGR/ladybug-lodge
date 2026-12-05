import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextStyle;

import '../world/moss_bed.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// Debug: draws the map's paths (cyan), the moss bed's levels (green) and hill
/// fronts (pink, with their base row dashed).
class MapDebug extends Component with HasGameReference<TerrariumGame> {
  MapDebug() : super(priority: Depth.debug);

  static const path = Color(0xFF5CE1E6);
  static const spot = Color(0xFF8CFF7A);
  static const hill = Color(0xFFFF6FB5);

  static final _label = TextPaint(
    style: const TextStyle(fontSize: 3.5, color: Color(0xFFFFFFFF)),
  );

  @override
  void render(Canvas canvas) {
    final map = game.map;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;

    for (final o in map.occluders) {
      line.color = hill.withValues(alpha: 0.8);
      canvas.drawPath(Path()..addPolygon(o.outline, true), line);
      final b = o.bounds;
      for (var x = b.left; x < b.right; x += 3) {
        canvas.drawLine(
          Offset(x, o.baseY),
          Offset(math.min(x + 1.5, b.right), o.baseY),
          line,
        );
      }
    }

    line
      ..color = path
      ..strokeWidth = 0.8;
    for (final e in map.edges) {
      canvas.drawPath(
        Path()..addPolygon(map.edgePoints(e.from, e.to), false),
        line,
      );
    }
    final dot = Paint()..color = path;
    for (final n in map.nodes) {
      canvas.drawRect(Rect.fromCenter(center: n.at, width: 2, height: 2), dot);
      _label.render(canvas, n.id, Vector2(n.at.dx + 1.5, n.at.dy - 4.5));
    }

    line
      ..color = spot
      ..strokeWidth = 0.6;
    // The moss bed: each plot's soil patch, a tick at its foot.
    for (final p in map.plots) {
      canvas
        ..drawRect(
          Rect.fromLTRB(
            p.foot.dx - MossBed.plotWidth / 2,
            p.foot.dy - 3,
            p.foot.dx + MossBed.plotWidth / 2,
            p.foot.dy + 4,
          ),
          line,
        )
        ..drawLine(
          p.foot - const Offset(0, 1.5),
          p.foot + const Offset(0, 1.5),
          line,
        );
    }
  }
}

/// Debug: a little block that wanders the paths while the map is shown, to
/// check depth sorting (it should slip behind hills and in front of them).
class DepthProbe extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  DepthProbe({int seed = 5}) : _random = math.Random(seed) {
    size = Vector2(3, 5);
    anchor = Anchor.bottomCenter;
  }

  final math.Random _random;
  static const speed = 9.0;
  List<Offset> _route = [];

  @override
  double get footY => position.y;

  @override
  Future<void> onLoad() async {
    final start = game.map.nodes.first.at;
    position = Vector2(start.dx, start.dy);
    updateDepth();
  }

  void _nextRoute(TerrariumMap map) {
    final from = map.nodes.reduce(
      (a, b) => (a.at - Offset(x, y)).distance < (b.at - Offset(x, y)).distance
          ? a
          : b,
    );
    final to = map.nodes[_random.nextInt(map.nodes.length)];
    _route = map.pathOf(map.route(from.id, to.id) ?? [from.id]);
  }

  @override
  void update(double dt) {
    if (_route.isEmpty) _nextRoute(game.map);
    var step = speed * dt;
    while (step > 0 && _route.isNotEmpty) {
      final target = _route.first;
      final here = Offset(x, y);
      final gap = target - here;
      if (gap.distance <= step) {
        position = Vector2(target.dx, target.dy);
        step -= gap.distance;
        _route.removeAt(0);
      } else {
        final move = gap / gap.distance * step;
        position = Vector2(here.dx + move.dx, here.dy + move.dy);
        step = 0;
      }
    }
    updateDepth();
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(size.toRect(), Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.x, 1),
      Paint()..color = const Color(0xFFFF6FB5),
    );
  }
}
