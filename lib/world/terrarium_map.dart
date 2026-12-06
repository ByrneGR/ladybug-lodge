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

  /// Sort steps ([Depth.of]'s sixteenths of a row) per row on a hilltop (as
  /// many to a coarse row as there were when rows were coarse),
  /// and where a plant and a critter at the same row sit: a critter beside
  /// a plant draws in front of it (and its shadow, a step behind it, too),
  /// and each one's soil patch, a step behind its plant, behind both.
  static const rowSteps = 2.0, plantSteps = 4.0, critterSteps = 6.0;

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
      PathNode('leftNook', Offset(58, 328)),
      PathNode('left', Offset(84, 330)),
      PathNode('leftMid', Offset(120, 326)),
      PathNode('back', Offset(226, 310)),
      PathNode('middleWest', Offset(158, 362)),
      PathNode('middle', Offset(200, 368)),
      PathNode('middleSouth', Offset(230, 386)),
      PathNode('rockSouth', Offset(264, 374)),
      PathNode('rockEast', Offset(316, 353)),
      PathNode('rightBend', Offset(326, 340)),
      PathNode('front', Offset(180, 404)),
      PathNode('frontWest', Offset(112, 416)),
      // On the center hill's top: where critters stand to eat each plot's
      // plant, either side of it ([Plot.eatAt]), a row in front of its foot.
      PathNode('bed1Left', Offset(118, 334)),
      PathNode('bed2Left', Offset(170, 334)),
      PathNode('bed1Right', Offset(194, 334)),
      PathNode('bed3Left', Offset(222, 334)),
      PathNode('bed2Right', Offset(246, 334)),
      PathNode('bed3Right', Offset(298, 334)),
      PathNode('bed4Left', Offset(144, 348)),
      PathNode('bed5Left', Offset(196, 348)),
      PathNode('bed4Right', Offset(220, 348)),
      PathNode('bed5Right', Offset(272, 348)),
    ],
    edges: [
      PathEdge('leftNook', 'left'),
      PathEdge('left', 'leftMid'),
      // Down the narrowing dirt behind the left hill, under the center
      // hill's foot, coming out in front of it past its end.
      PathEdge(
        'left',
        'middleWest',
        via: [Offset(98, 339), Offset(114, 353), Offset(134, 358)],
      ),
      // Behind the center hill all the way.
      PathEdge('leftMid', 'back', via: [Offset(186, 320)]),
      // No path from the back to the right bend: between them is only the
      // center hill's mossy top and the crease under the back right hill.
      PathEdge('rightBend', 'rockEast'),
      // Round the big rock's far end.
      PathEdge(
        'rockEast',
        'rockSouth',
        via: [Offset(298, 364), Offset(293, 373.6)],
      ),
      // Under the big rock's near end, in front of it.
      PathEdge('rockSouth', 'middle', via: [Offset(240, 375)]),
      PathEdge('middleWest', 'middle'),
      PathEdge('middle', 'middleSouth'),
      // Behind the front right hill, round the left middle hill's tip.
      PathEdge('middleSouth', 'front', via: [Offset(228, 396)]),
      // Through the gap where the front hills meet, then along the crease
      // behind the front lip.
      PathEdge(
        'front',
        'frontWest',
        via: [
          Offset(177, 411),
          Offset(176.6, 414.6),
          Offset(176, 416.8),
          Offset(144, 418.2),
          Offset(122, 416.8),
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
    // moss, clear of the hills in front, its soil patch (52 wide) inside
    // the jar's core. In rows: the back hills under the window (their
    // feet low enough that a plant as tall as the ladybug stays under the
    // window's bottom panes, row 238), the center bed (three at the back,
    // two in front between them), a ledge on the left hill, and the front
    // hills, kept for short plants so they don't hide the jar.
    plots: [
      Plot('back1', foot: Offset(60, 304), hill: 'backLeftHill', maxHeight: 64),
      Plot(
        'back2',
        foot: Offset(124, 306),
        hill: 'backLeftHill',
        maxHeight: 64,
      ),
      Plot(
        'back3',
        foot: Offset(200, 304),
        hill: 'backCenterHill',
        maxHeight: 64,
      ),
      Plot(
        'back4',
        foot: Offset(272, 306),
        hill: 'backRightHill',
        maxHeight: 64,
      ),
      Plot('bed1', foot: Offset(156, 332), hill: 'centerHill', maxHeight: 80),
      Plot('bed2', foot: Offset(208, 332), hill: 'centerHill', maxHeight: 80),
      Plot('bed3', foot: Offset(260, 332), hill: 'centerHill', maxHeight: 80),
      Plot('bed4', foot: Offset(182, 346), hill: 'centerHill', maxHeight: 72),
      Plot('bed5', foot: Offset(234, 346), hill: 'centerHill', maxHeight: 72),
      Plot(
        'leftLedge',
        foot: Offset(64, 362),
        hill: 'leftMidHill',
        maxHeight: 64,
      ),
      Plot(
        'front1',
        foot: Offset(64, 398),
        hill: 'frontLeftHill',
        maxHeight: 48,
      ),
      Plot(
        'front2',
        foot: Offset(116, 402),
        hill: 'frontLeftHill',
        maxHeight: 48,
      ),
      Plot(
        'front3',
        foot: Offset(236, 406),
        hill: 'frontRightHill',
        maxHeight: 48,
      ),
      Plot(
        'front4',
        foot: Offset(288, 400),
        hill: 'frontRightHill',
        maxHeight: 48,
      ),
    ],
    // The center hill's top, below the back path (which runs hidden just
    // inside its top edge) but reaching up to the dirt at the ramp from
    // [back], and down to just above its face.
    tops: [
      Hilltop('centerHill', [
        Offset(114, 331),
        Offset(186, 324),
        Offset(216, 316.6),
        Offset(222, 312.4),
        Offset(232, 312.4),
        Offset(238, 316.6),
        Offset(298, 321),
        Offset(305, 334),
        Offset(298, 351),
        Offset(240, 352),
        Offset(200, 355),
        Offset(150, 355),
        Offset(120, 350),
        Offset(108, 340),
      ]),
    ],
    occluders: [
      Occluder('backCenterHill', [
        Offset(172, 294),
        Offset(200, 278),
        Offset(236, 276),
        Offset(264, 286),
        Offset(272, 296),
        Offset(248, 307),
        Offset(212, 307),
        Offset(180, 304),
      ], baseY: 306),
      Occluder('backLeftHill', [
        Offset(0, 248),
        Offset(80, 264),
        Offset(152, 284),
        Offset(180, 304),
        Offset(180, 312),
        Offset(128, 324),
        Offset(100, 325),
        Offset(74, 320),
        Offset(64, 310),
        Offset(38, 316),
        Offset(0, 318),
      ], baseY: 320),
      Occluder('leftRock', [
        Offset(38, 318),
        Offset(46, 313),
        Offset(62, 313),
        Offset(70, 318),
        Offset(73, 326),
        Offset(38, 326),
      ], baseY: 324),
      Occluder('backRightHill', [
        Offset(244, 304),
        Offset(280, 278),
        Offset(320, 264),
        Offset(354, 256),
        Offset(354, 332),
        Offset(332, 332),
        Offset(304, 326),
        Offset(280, 325),
        Offset(248, 314),
      ], baseY: 328),
      Occluder('centerHill', [
        Offset(128, 324),
        Offset(160, 315),
        Offset(220, 315),
        Offset(280, 314),
        Offset(300, 324),
        Offset(304, 336),
        Offset(294, 349),
        Offset(240, 350),
        Offset(200, 359),
        Offset(150, 359),
        Offset(120, 352),
        Offset(100, 340),
        Offset(104, 334),
        Offset(116, 330),
      ], baseY: 358),
      Occluder('bigRock', [
        Offset(244, 354),
        Offset(260, 347),
        Offset(282, 347),
        Offset(294, 356),
        Offset(295, 368),
        Offset(282, 373),
        Offset(242, 373),
        Offset(238, 366),
      ], baseY: 372),
      Occluder('rightMidHill', [
        Offset(300, 358),
        Offset(320, 353),
        Offset(336, 348),
        Offset(354, 342),
        Offset(354, 378),
        Offset(280, 382),
        Offset(236, 390),
        Offset(232, 385),
        Offset(256, 377),
        Offset(280, 373),
      ], baseY: 380),
      Occluder('leftMidHill', [
        Offset(0, 320),
        Offset(36, 323),
        Offset(48, 328),
        Offset(72, 335),
        Offset(92, 339),
        Offset(112, 344),
        Offset(132, 354),
        Offset(148, 360),
        Offset(160, 365),
        Offset(180, 371),
        Offset(200, 377),
        Offset(212, 384),
        Offset(224, 391),
        Offset(200, 398),
        Offset(152, 398),
        Offset(80, 390),
        Offset(0, 392),
      ], baseY: 394),
      Occluder('frontLeftHill', [
        Offset(0, 384),
        Offset(40, 380),
        Offset(80, 382),
        Offset(120, 388),
        Offset(152, 399),
        Offset(168, 406),
        Offset(176, 415),
        Offset(140, 417),
        Offset(110, 413),
        Offset(90, 414),
        Offset(60, 420),
        Offset(0, 422),
      ], baseY: 414),
      Occluder('frontRightHill', [
        Offset(208, 392),
        Offset(232, 388),
        Offset(280, 380),
        Offset(354, 376),
        Offset(354, 424),
        Offset(200, 424),
        Offset(176, 415),
        Offset(190, 407),
        Offset(208, 400),
      ], baseY: 422),
      Occluder('frontLip', [
        Offset(0, 416),
        Offset(80, 415),
        Offset(140, 419),
        Offset(354, 419),
        Offset(354, 432),
        Offset(0, 432),
      ], baseY: 430),
    ],
  );
}
