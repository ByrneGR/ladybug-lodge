import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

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

  Rect get bounds {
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
  static const footReach = 6.0;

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
  bool contains(Offset p) => _inside(outline, p);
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

/// The top of a hill a critter can walk on, to eat what grows there: its
/// [area], in art pixels. Standing in it, something sorts just in front of
/// its [hill] (whose front would otherwise cover it), by its row among the
/// plants there ([TerrariumMap.standingRow]), and hazes like the hill.
///
/// A top's paths join the rest by one ramp from the dirt behind it, where
/// the hill's top edge meets the dirt with no face between, so walks
/// between the dirt's nodes never cross it, and critters go up only to eat
/// ([TerrariumMap.restNodes]).
class Hilltop {
  const Hilltop(this.hill, this.area);

  /// The `Occluder` it's the top of.
  final String hill;
  final List<Offset> area;

  bool contains(Offset p) => _inside(area, p);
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
    this.tops = const [],
  });

  /// Every path node: the dirt's, where critters rest and land
  /// ([restNodes]), and the hilltops' ([tops]), where they go to eat.
  final List<PathNode> nodes;
  final List<PathEdge> edges;

  /// The hills' tops critters can walk on, to eat.
  final List<Hilltop> tops;

  /// Where plants grow: one plant to a plot, on the hills' tops ([MossBed]).
  final List<Plot> plots;
  final List<Occluder> occluders;

  PathNode node(String id) => nodes.firstWhere((n) => n.id == id);

  /// The planting rules over [plots].
  MossBed get bed => MossBed(plots);

  Occluder occluder(String id) => occluders.firstWhere((o) => o.id == id);

  /// The hilltop [p] is on, or null.
  Hilltop? topAt(Offset p) {
    for (final t in tops) {
      if (t.contains(p)) return t;
    }
    return null;
  }

  /// The nodes on the dirt, not on a hilltop: where critters rest, start
  /// out and land. They go up a hilltop only to eat.
  List<PathNode> get restNodes => [
    for (final n in nodes)
      if (topAt(n.at) == null) n,
  ];

  /// The id of the node a critter stands on to eat the plant on [plot] from
  /// [side] (at [Plot.eatAt]).
  static String spotId(String plot, PlantSide side) =>
      '$plot${side == PlantSide.left ? 'Left' : 'Right'}';

  /// The node to eat the plant on [plot] from [side], or null if critters
  /// can't get there (its hill has no walkable top yet).
  PathNode? spotNode(String plot, PlantSide side) {
    final id = spotId(plot, side);
    return nodes.where((n) => n.id == id).firstOrNull;
  }

  /// Sort steps ([Depth.of]'s sixteenths of a row) per art row on a hilltop,
  /// and where a plant and a critter at the same row sit: a critter beside
  /// a plant draws in front of it (and its shadow, a step behind it, too),
  /// and each one's soil patch, a step behind its plant, behind both.
  static const rowSteps = 4.0, plantSteps = 4.0, critterSteps = 6.0;

  /// The row something standing on [hill]'s top at [row] sorts by: just in
  /// front of the hill (whose front would otherwise cover it), then by row
  /// among what stands there ([rowSteps] steps a row from the hill's
  /// back row of plots, plus [steps]), never so far forward that it passes
  /// the next hill or rock in front, nor less than two steps in front of
  /// its own hill (so a critter's shadow is too).
  double standingRow(Occluder hill, double row, double steps) {
    var first = double.infinity, next = double.infinity;
    for (final p in plots) {
      if (p.hill == hill.id) first = math.min(first, p.foot.dy);
    }
    for (final o in occluders) {
      if (o.baseY > hill.baseY) next = math.min(next, o.baseY);
    }
    if (first.isInfinite) first = row;
    final most = next.isInfinite
        ? double.infinity
        : (next - hill.baseY) * 16 - 1;
    final at = (steps + rowSteps * (row - first)).clamp(2.0, most);
    return hill.baseY + at / 16;
  }

  /// The row whose haze something at [p] takes: on a hilltop, its hill's
  /// `baseY`, like the plants there; elsewhere its own (paths run behind
  /// hills, so never a hill's `baseY` there).
  double hazeRowAt(Offset p) => switch (topAt(p)) {
    final t? => occluder(t.hill).baseY,
    null => p.dy,
  };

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
  /// (Two steps in front, so its shadow, a step behind it, is too.) On a
  /// hilltop, by [standingRow].
  double sortRowAt(Offset p) {
    if (topAt(p) case final top?) {
      return standingRow(occluder(top.hill), p.dy, critterSteps);
    }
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

  /// Each node's neighbors along the paths.
  Map<String, List<String>> get links {
    final out = {for (final n in nodes) n.id: <String>[]};
    for (final e in edges) {
      out[e.from]!.add(e.to);
      out[e.to]!.add(e.from);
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

  /// The sunset jar's layout, traced from `assets/images/terrarium.png`.
  static const sunsetJar = TerrariumMap(
    // Traced on the painted dirt. Where a path goes behind a hill it stays
    // behind it; where it comes out in front, it bends round the hill's end
    // (or under its foot) rather than through its face.
    nodes: [
      PathNode('leftNook', Offset(29, 164)),
      PathNode('left', Offset(42, 165)),
      PathNode('leftMid', Offset(60, 163)),
      PathNode('back', Offset(113, 155)),
      PathNode('middleWest', Offset(79, 181)),
      PathNode('middle', Offset(100, 184)),
      PathNode('middleSouth', Offset(115, 193)),
      PathNode('rockSouth', Offset(132, 187)),
      PathNode('rockEast', Offset(158, 176.5)),
      PathNode('rightBend', Offset(163, 170)),
      PathNode('front', Offset(90, 202)),
      PathNode('frontWest', Offset(56, 208)),
      // On the center hill's top: where critters stand to eat each plot's
      // plant, either side of it ([Plot.eatAt]), a row in front of its foot.
      PathNode('bed1Left', Offset(59, 167)),
      PathNode('bed2Left', Offset(85, 167)),
      PathNode('bed1Right', Offset(97, 167)),
      PathNode('bed3Left', Offset(111, 167)),
      PathNode('bed2Right', Offset(123, 167)),
      PathNode('bed3Right', Offset(149, 167)),
      PathNode('bed4Left', Offset(72, 174)),
      PathNode('bed5Left', Offset(98, 174)),
      PathNode('bed4Right', Offset(110, 174)),
      PathNode('bed5Right', Offset(136, 174)),
    ],
    edges: [
      PathEdge('leftNook', 'left'),
      PathEdge('left', 'leftMid'),
      // Down the narrowing dirt behind the left hill, under the center
      // hill's foot, coming out in front of it past its end.
      PathEdge(
        'left',
        'middleWest',
        via: [Offset(49, 169.5), Offset(57, 176.5), Offset(67, 179)],
      ),
      // Behind the center hill all the way.
      PathEdge('leftMid', 'back', via: [Offset(93, 160)]),
      // No path from the back to the right bend: between them is only the
      // center hill's mossy top and the crease under the back right hill.
      PathEdge('rightBend', 'rockEast'),
      // Round the big rock's far end.
      PathEdge(
        'rockEast',
        'rockSouth',
        via: [Offset(149, 182), Offset(146.5, 186.8)],
      ),
      // Under the big rock's near end, in front of it.
      PathEdge('rockSouth', 'middle', via: [Offset(120, 187.5)]),
      PathEdge('middleWest', 'middle'),
      PathEdge('middle', 'middleSouth'),
      // Behind the front right hill, round the left middle hill's tip.
      PathEdge('middleSouth', 'front', via: [Offset(114, 198)]),
      // Through the gap where the front hills meet, then along the crease
      // behind the front lip.
      PathEdge(
        'front',
        'frontWest',
        via: [
          Offset(88.5, 205.5),
          Offset(88.3, 207.3),
          Offset(88, 208.4),
          Offset(72, 209.1),
          Offset(61, 208.4),
        ],
      ),
      // Up onto the center hill's top from the back, where its top edge
      // meets the dirt, down behind the back row's middle plants.
      PathEdge('back', 'bed3Left'),
      // Along the back row's spots and the front row's, joined at the ends
      // (clear of the front row's plants).
      PathEdge('bed1Left', 'bed2Left'),
      PathEdge('bed2Left', 'bed1Right'),
      PathEdge('bed1Right', 'bed3Left'),
      PathEdge('bed3Left', 'bed2Right'),
      PathEdge('bed2Right', 'bed3Right'),
      PathEdge('bed4Left', 'bed5Left'),
      PathEdge('bed5Left', 'bed4Right'),
      PathEdge('bed4Right', 'bed5Right'),
      PathEdge('bed1Left', 'bed4Left'),
      PathEdge('bed3Right', 'bed5Right'),
    ],
    // On the hills' tops, so a plant on any plot stands on that hill's
    // moss, clear of the hills in front, its soil patch (26 wide) inside
    // the jar's core. In rows: the back hills under the window (their
    // feet low enough that a plant as tall as the ladybug stays under the
    // window's bottom panes, row 119), the center bed (three at the back,
    // two in front between them), a ledge on the left hill, and the front
    // hills, kept for short plants so they don't hide the jar.
    plots: [
      Plot('back1', foot: Offset(30, 152), hill: 'backLeftHill', maxHeight: 32),
      Plot('back2', foot: Offset(62, 153), hill: 'backLeftHill', maxHeight: 32),
      Plot(
        'back3',
        foot: Offset(100, 152),
        hill: 'backCenterHill',
        maxHeight: 32,
      ),
      Plot(
        'back4',
        foot: Offset(136, 153),
        hill: 'backRightHill',
        maxHeight: 32,
      ),
      Plot('bed1', foot: Offset(78, 166), hill: 'centerHill', maxHeight: 40),
      Plot('bed2', foot: Offset(104, 166), hill: 'centerHill', maxHeight: 40),
      Plot('bed3', foot: Offset(130, 166), hill: 'centerHill', maxHeight: 40),
      Plot('bed4', foot: Offset(91, 173), hill: 'centerHill', maxHeight: 36),
      Plot('bed5', foot: Offset(117, 173), hill: 'centerHill', maxHeight: 36),
      Plot(
        'leftLedge',
        foot: Offset(32, 181),
        hill: 'leftMidHill',
        maxHeight: 32,
      ),
      Plot(
        'front1',
        foot: Offset(32, 199),
        hill: 'frontLeftHill',
        maxHeight: 24,
      ),
      Plot(
        'front2',
        foot: Offset(58, 201),
        hill: 'frontLeftHill',
        maxHeight: 24,
      ),
      Plot(
        'front3',
        foot: Offset(118, 203),
        hill: 'frontRightHill',
        maxHeight: 24,
      ),
      Plot(
        'front4',
        foot: Offset(144, 200),
        hill: 'frontRightHill',
        maxHeight: 24,
      ),
    ],
    // The center hill's top, below the back path (which runs hidden just
    // inside its top edge) but reaching up to the dirt at the ramp from
    // [back], and down to just above its face.
    tops: [
      Hilltop('centerHill', [
        Offset(57, 165.5),
        Offset(93, 162),
        Offset(108, 158.3),
        Offset(111, 156.2),
        Offset(116, 156.2),
        Offset(119, 158.3),
        Offset(149, 160.5),
        Offset(152.5, 167),
        Offset(149, 175.5),
        Offset(120, 176),
        Offset(100, 177.5),
        Offset(75, 177.5),
        Offset(60, 175),
        Offset(54, 170),
      ]),
    ],
    occluders: [
      Occluder('backCenterHill', [
        Offset(86, 147),
        Offset(100, 139),
        Offset(118, 138),
        Offset(132, 143),
        Offset(136, 148),
        Offset(124, 153.5),
        Offset(106, 153.5),
        Offset(90, 152),
      ], baseY: 153),
      Occluder('backLeftHill', [
        Offset(0, 124),
        Offset(40, 132),
        Offset(76, 142),
        Offset(90, 152),
        Offset(90, 156),
        Offset(64, 162),
        Offset(50, 162.5),
        Offset(37, 160),
        Offset(32, 155),
        Offset(19, 158),
        Offset(0, 159),
      ], baseY: 160),
      Occluder('leftRock', [
        Offset(19, 159),
        Offset(23, 156.5),
        Offset(31, 156.5),
        Offset(35, 159),
        Offset(36.5, 163),
        Offset(19, 163),
      ], baseY: 162),
      Occluder('backRightHill', [
        Offset(122, 152),
        Offset(140, 139),
        Offset(160, 132),
        Offset(177, 128),
        Offset(177, 166),
        Offset(166, 166),
        Offset(152, 163),
        Offset(140, 162.5),
        Offset(124, 157),
      ], baseY: 164),
      Occluder('centerHill', [
        Offset(64, 162),
        Offset(80, 157.5),
        Offset(110, 157.5),
        Offset(140, 157),
        Offset(150, 162),
        Offset(152, 168),
        Offset(147, 174.5),
        Offset(120, 175),
        Offset(100, 179.5),
        Offset(75, 179.5),
        Offset(60, 176),
        Offset(50, 170),
        Offset(52, 167),
        Offset(58, 165),
      ], baseY: 179),
      Occluder('bigRock', [
        Offset(122, 177),
        Offset(130, 173.5),
        Offset(141, 173.5),
        Offset(147, 178),
        Offset(147.5, 184),
        Offset(141, 186.5),
        Offset(121, 186.5),
        Offset(119, 183),
      ], baseY: 186),
      Occluder('rightMidHill', [
        Offset(150, 179),
        Offset(160, 176.5),
        Offset(168, 174),
        Offset(177, 171),
        Offset(177, 189),
        Offset(140, 191),
        Offset(118, 195),
        Offset(116, 192.5),
        Offset(128, 188.5),
        Offset(140, 186.5),
      ], baseY: 190),
      Occluder('leftMidHill', [
        Offset(0, 160),
        Offset(18, 161.5),
        Offset(24, 164),
        Offset(36, 167.5),
        Offset(46, 169.5),
        Offset(56, 172),
        Offset(66, 177),
        Offset(74, 180),
        Offset(80, 182.5),
        Offset(90, 185.5),
        Offset(100, 188.5),
        Offset(106, 192),
        Offset(112, 195.5),
        Offset(100, 199),
        Offset(76, 199),
        Offset(40, 195),
        Offset(0, 196),
      ], baseY: 197),
      Occluder('frontLeftHill', [
        Offset(0, 192),
        Offset(20, 190),
        Offset(40, 191),
        Offset(60, 194),
        Offset(76, 199.5),
        Offset(84, 203),
        Offset(88, 207.5),
        Offset(70, 208.5),
        Offset(55, 206.5),
        Offset(45, 207),
        Offset(30, 210),
        Offset(0, 211),
      ], baseY: 207),
      Occluder('frontRightHill', [
        Offset(104, 196),
        Offset(116, 194),
        Offset(140, 190),
        Offset(177, 188),
        Offset(177, 212),
        Offset(100, 212),
        Offset(88, 207.5),
        Offset(95, 203.5),
        Offset(104, 200),
      ], baseY: 211),
      Occluder('frontLip', [
        Offset(0, 208),
        Offset(40, 207.5),
        Offset(70, 209.5),
        Offset(177, 209.5),
        Offset(177, 216),
        Offset(0, 216),
      ], baseY: 215),
    ],
  );
}
