import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import 'planter_map.dart';
import 'moss_bed.dart';

/// A point on the walk paths.
class PathNode {
  const PathNode(this.id, this.at);
  final String id;
  final Offset at;
}

/// A stretch of path between two nodes, bending through [via] on the way
/// (from [from] to [to]), so it can follow the painted dirt round a hill's
/// end. Paths may run behind hills: what hides a critter is the hill fronts
/// ([Occluder]), not the path. Where a path comes out from behind a hill it
/// does so past the hill's end, never through its face (a test checks).
class PathEdge {
  const PathEdge(this.from, this.to, {this.via = const []});
  final String from;
  final String to;
  final List<Offset> via;
}

/// The front of a hill or rock, cut from the background so things standing
/// behind it are hidden. Anything whose foot is above [baseY] (further back)
/// draws behind it; anything below draws in front.
///
/// Only the moss and stone pixels inside [outline] are cut out, so the
/// outline can be rough along the top where the hill meets the wall.
class Occluder {
  const Occluder(this.id, this.outline, {required this.baseY});
  final String id;
  final List<Offset> outline;
  final double baseY;

  /// The outline's bounding box, measured once (the map is const data,
  /// asked about every frame by each walking critter).
  Rect get bounds => _bounds[this] ??= _measure();
  static final _bounds = Expando<Rect>();

  Rect _measure() {
    var l = outline.first.dx, t = outline.first.dy, r = l, b = t;
    for (final p in outline) {
      if (p.dx < l) l = p.dx;
      if (p.dx > r) r = p.dx;
      if (p.dy < t) t = p.dy;
      if (p.dy > b) b = p.dy;
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  /// The top of the outline in column [x] (the row of its topmost pixel
  /// there, sampled at pixel middles), or null if the column misses it.
  double? topAt(double x) {
    final b = bounds;
    final col = x.floorToDouble() + 0.5;
    if (col < b.left || col > b.right) return null;
    for (var y = b.top.floorToDouble(); y <= b.bottom; y++) {
      if (contains(Offset(col, y + 0.5))) return y;
    }
    return null;
  }

  /// Whether the outline's whole column at [p] (and the ones [footReach]
  /// either side, as its feet are planted apart) is above [p], with [p]
  /// itself outside it: [p] is on the ground below this hill's foot there,
  /// in front of it, even if it's above [baseY] (a hill's foot slopes;
  /// [baseY] is one row for all of it).
  bool holdsAbove(Offset p) {
    // Above its top, or clear of its sides by more than its feet reach, no
    // column of it is above [p].
    final b = bounds;
    if (p.dy <= b.top ||
        p.dx + footReach < b.left ||
        p.dx - footReach > b.right) {
      return false;
    }
    if (contains(p)) return false;
    for (final dx in const [
      -footReach,
      -footReach / 2,
      0.0,
      footReach / 2,
      footReach,
    ]) {
      if (_wholeColumnAbove(p.dx + dx, p.dy)) return true;
    }
    return false;
  }

  /// How far either side of a critter's middle its feet reach, in art
  /// pixels, for [holdsAbove].
  static const footReach = 12.0;

  bool _wholeColumnAbove(double x, double y) {
    var crossed = false;
    for (var i = 0, j = outline.length - 1; i < outline.length; j = i++) {
      final a = outline[i], b = outline[j];
      if ((a.dx > x) == (b.dx > x)) continue;
      if (a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx) >= y) return false;
      crossed = true;
    }
    return crossed;
  }

  /// Whether [p] is inside the outline (even-odd).
  bool contains(Offset p) {
    final b = bounds;
    if (p.dx < b.left || p.dx > b.right || p.dy < b.top || p.dy > b.bottom) {
      return false;
    }
    return _inside(outline, p);
  }
}

/// Whether [p] is inside [polygon] (even-odd).
bool _inside(List<Offset> polygon, Offset p) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i], b = polygon[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) &&
        p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}

/// The terrarium's layout as data, in art pixels: walk paths, the moss bed's
/// plots (where plants grow) and hill fronts. None of it is baked into the art, so it can be edited,
/// drawn for debugging (Settings.showMap) and tested.
class TerrariumMap {
  const TerrariumMap({
    required this.nodes,
    required this.edges,
    required this.plots,
    required this.occluders,
    this.closed = const {},
  });

  /// This map with the path nodes [ids] closed ([closed]): a pool's (a
  /// waterfall's, `ThingKind.pool`), where no bug walks.
  TerrariumMap closing(Set<String> ids) => TerrariumMap(
    nodes: nodes,
    edges: edges,
    plots: plots,
    occluders: occluders,
    closed: ids,
  );

  /// The path nodes no bug walks to: in a waterfall's pool ([closing]).
  /// No route leads into one, and none is picked to go to ([openNodes]);
  /// a bug already on one can still walk off it.
  final Set<String> closed;

  /// Whether a bug may walk to the node [id] (it isn't [closed]).
  bool isOpen(String id) => !closed.contains(id);

  /// The path nodes a bug may walk to: all but the [closed].
  Iterable<PathNode> get openNodes =>
      closed.isEmpty ? nodes : nodes.where((n) => !closed.contains(n.id));

  /// Every path node: where critters walk, rest and land.
  final List<PathNode> nodes;
  final List<PathEdge> edges;

  /// Where plants grow: one plant to a plot ([MossBed]).
  final List<Plot> plots;
  final List<Occluder> occluders;

  PathNode node(String id) => nodes.firstWhere((n) => n.id == id);

  /// The planting rules over [plots].
  MossBed get bed => MossBed(plots);

  Occluder occluder(String id) => occluders.firstWhere((o) => o.id == id);

  /// The terrace [p] is on (0 the front, as `Plot.terrace`): the one whose
  /// plots' rows come nearest it, so a stair's foot is the terrace below.
  int terraceOf(Offset p) {
    var best = 0;
    var nearest = double.infinity;
    final terraces = {for (final plot in plots) plot.terrace};
    for (final t in terraces) {
      final rows = [
        for (final plot in plots)
          if (plot.terrace == t) plot.foot.dy,
      ];
      final top = rows.reduce(math.min), bottom = rows.reduce(math.max);
      final off = p.dy < top
          ? top - p.dy
          : p.dy > bottom
          ? p.dy - bottom
          : 0.0;
      if (off < nearest) (best, nearest) = (t, off);
    }
    return best;
  }

  /// The id of the node a critter stands on to eat the plant on [plot] from
  /// [side] (at [Plot.eatAt]).
  static String spotId(String plot, PlantSide side) =>
      '$plot${side == PlantSide.left ? 'Left' : 'Right'}';

  /// The node to eat the plant on [plot] from [side], or null if critters
  /// has none).
  PathNode? spotNode(String plot, PlantSide side) {
    final id = spotId(plot, side);
    return nodes.where((n) => n.id == id).firstOrNull;
  }

  /// The hill or rock whose top [p] stands on: the front-most (largest
  /// `baseY`) whose outline holds it, or null on the open floor. Something
  /// standing there sorts in front of that hill, not by its own row, or the
  /// hill's front would cover it.
  Occluder? standingOn(Offset p) {
    Occluder? on;
    for (final o in occluders) {
      if (o.contains(p) && (on == null || o.baseY > on.baseY)) on = o;
    }
    return on;
  }

  /// The row on the ground [p] stands on, for depth sorting and the haze:
  /// the `baseY` of the hill it stands on ([standingOn]), or its own row.
  double groundRowAt(Offset p) => standingOn(p)?.baseY ?? p.dy;

  /// The row something walking with its feet at [p] sorts by: its own row,
  /// or just in front of each hill it stands below ([Occluder.holdsAbove])
  /// while above that hill's `baseY`. On the dirt along a hill's sloping
  /// foot its feet show, so the hill's moss mustn't cover the rest of it.
  /// (Two steps in front, so its shadow, a step behind it, is too.)
  double sortRowAt(Offset p) {
    var row = p.dy;
    for (final o in occluders) {
      if (o.baseY > p.dy && o.holdsAbove(p)) {
        row = math.max(row, o.baseY + 2 / 16);
      }
    }
    return row;
  }

  /// The edge joining nodes [a] and [b] (either way round), or null.
  PathEdge? edgeBetween(String a, String b) {
    for (final e in edges) {
      if ((e.from == a && e.to == b) || (e.from == b && e.to == a)) return e;
    }
    return null;
  }

  /// The points of the edge from [a] to [b], ends and bends, in that order.
  List<Offset> edgePoints(String a, String b) {
    final e = edgeBetween(a, b)!;
    final via = e.from == a ? e.via : e.via.reversed;
    return [node(a).at, ...via, node(b).at];
  }

  /// The polyline a walk along [route] (node ids) follows, through every
  /// edge's bends.
  List<Offset> pathOf(List<String> route) {
    if (route.isEmpty) return const [];
    final out = [node(route.first).at];
    for (var i = 1; i < route.length; i++) {
      out.addAll(edgePoints(route[i - 1], route[i]).skip(1));
    }
    return out;
  }

  /// How far it is from [a] to [b] along their edge, bends and all.
  double edgeLength(String a, String b) {
    final p = edgePoints(a, b);
    var d = 0.0;
    for (var i = 1; i < p.length; i++) {
      d += (p[i] - p[i - 1]).distance;
    }
    return d;
  }

  /// Each node's neighbors along the paths (never into a [closed] one).
  Map<String, List<String>> get links {
    final out = {for (final n in nodes) n.id: <String>[]};
    for (final e in edges) {
      if (!closed.contains(e.to)) out[e.from]!.add(e.to);
      if (!closed.contains(e.from)) out[e.to]!.add(e.from);
    }
    return out;
  }

  /// The shortest walk from [from] to [to] as node ids, or null if the paths
  /// don't join them.
  List<String>? route(String from, String to) {
    final links = this.links;
    final dist = <String, double>{from: 0};
    final prev = <String, String>{};
    final open = SplayTreeSet<(double, String)>(
      (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
    )..add((0, from));
    while (open.isNotEmpty) {
      final (d, id) = open.first;
      open.remove(open.first);
      if (id == to) break;
      for (final next in links[id] ?? const <String>[]) {
        final nd = d + edgeLength(id, next);
        if (nd < (dist[next] ?? double.infinity)) {
          if (dist.containsKey(next)) open.remove((dist[next]!, next));
          dist[next] = nd;
          prev[next] = id;
          open.add((nd, next));
        }
      }
    }
    if (!dist.containsKey(to)) return null;
    final path = [to];
    while (path.last != from) {
      path.add(prev[path.last]!);
    }
    return path.reversed.toList();
  }

  /// The terraced planter's layout (`planter_map.dart`, generated by
  /// `art/pipeline/build_planter.py`).
  static const planter = planterMap;
}
