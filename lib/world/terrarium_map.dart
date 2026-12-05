import 'dart:collection';
import 'dart:ui';

import 'moss_bed.dart';

/// A point on the walk paths.
class PathNode {
  const PathNode(this.id, this.at);
  final String id;
  final Offset at;
}

/// A stretch of path between two nodes. Paths may run behind hills: what
/// hides a critter is the hill fronts ([Occluder]), not the path.
class PathEdge {
  const PathEdge(this.from, this.to);
  final String from;
  final String to;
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

  /// Whether [p] is inside the outline (even-odd).
  bool contains(Offset p) {
    var inside = false;
    for (var i = 0, j = outline.length - 1; i < outline.length; j = i++) {
      final a = outline[i], b = outline[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// The terrarium's layout as data, in art pixels: walk paths, the moss bed's
/// levels (where plants grow) and hill fronts. None of it is baked into the art, so it can be edited,
/// drawn for debugging (Settings.showMap) and tested.
class TerrariumMap {
  const TerrariumMap({
    required this.nodes,
    required this.edges,
    required this.levels,
    required this.occluders,
  });

  final List<PathNode> nodes;
  final List<PathEdge> edges;

  /// Where plants grow: rows of squares along the hills' tops ([MossBed]).
  final List<MossLevel> levels;
  final List<Occluder> occluders;

  PathNode node(String id) => nodes.firstWhere((n) => n.id == id);

  /// The planting rules over [levels].
  MossBed get bed => MossBed(levels);

  Occluder occluder(String id) => occluders.firstWhere((o) => o.id == id);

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
        final nd = d + (node(id).at - node(next).at).distance;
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
    nodes: [
      PathNode('leftNook', Offset(24, 161)),
      PathNode('left', Offset(42, 165)),
      PathNode('leftMid', Offset(60, 163)),
      PathNode('back', Offset(113, 155)),
      PathNode('backRight', Offset(140, 161)),
      PathNode('middleWest', Offset(79, 181)),
      PathNode('middle', Offset(100, 184)),
      PathNode('middleSouth', Offset(110, 191)),
      PathNode('rockSouth', Offset(132, 187)),
      PathNode('rockEast', Offset(152, 177)),
      PathNode('rightBend', Offset(163, 170)),
      PathNode('front', Offset(90, 201)),
      PathNode('frontWest', Offset(56, 208)),
    ],
    edges: [
      PathEdge('leftNook', 'left'),
      PathEdge('left', 'leftMid'),
      PathEdge('leftMid', 'middleWest'),
      PathEdge('leftMid', 'back'),
      PathEdge('back', 'backRight'),
      PathEdge('backRight', 'rightBend'),
      PathEdge('rightBend', 'rockEast'),
      PathEdge('rockEast', 'rockSouth'),
      PathEdge('rockSouth', 'middle'),
      PathEdge('middleWest', 'middle'),
      PathEdge('middle', 'middleSouth'),
      PathEdge('middleSouth', 'front'),
      PathEdge('front', 'frontWest'),
    ],
    // Traced on the hills' tops, so a plant on any square stands on that
    // hill's moss, clear of the hills in front. maxHeight keeps the back
    // rows under the window (its bottom is row 119) and the front rows low.
    levels: [
      MossLevel(
        'backLeft',
        hill: 'backLeftHill',
        left: 16,
        right: 68,
        y: 143,
        slope: 0.12,
        maxHeight: 22,
      ),
      MossLevel(
        'backCenter',
        hill: 'backCenterHill',
        left: 98,
        right: 124,
        y: 147,
        maxHeight: 26,
      ),
      MossLevel(
        'backRight',
        hill: 'backRightHill',
        left: 136,
        right: 162,
        y: 149,
        maxHeight: 28,
      ),
      MossLevel(
        'centerBack',
        hill: 'centerHill',
        left: 72,
        right: 150,
        y: 165,
        maxHeight: 40,
      ),
      MossLevel(
        'centerFront',
        hill: 'centerHill',
        left: 62,
        right: 114,
        y: 173,
        maxHeight: 32,
      ),
      MossLevel(
        'leftMid',
        hill: 'leftMidHill',
        left: 14,
        right: 53,
        y: 180,
        slope: 0.2,
        maxHeight: 32,
      ),
      MossLevel(
        'rightMid',
        hill: 'rightMidHill',
        left: 142,
        right: 168,
        y: 184,
        maxHeight: 32,
      ),
      MossLevel(
        'frontLeft',
        hill: 'frontLeftHill',
        left: 14,
        right: 66,
        y: 200,
        maxHeight: 24,
      ),
      MossLevel(
        'frontRight',
        hill: 'frontRightHill',
        left: 106,
        right: 158,
        y: 203,
        maxHeight: 24,
      ),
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
        Offset(19, 157),
        Offset(23, 155),
        Offset(32, 155),
        Offset(35, 158),
        Offset(37, 162.5),
        Offset(19, 162.5),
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
        Offset(147, 183),
        Offset(140, 185.5),
        Offset(121, 185.5),
        Offset(119, 182),
      ], baseY: 185),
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
