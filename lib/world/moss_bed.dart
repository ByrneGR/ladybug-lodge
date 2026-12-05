import 'dart:ui';

/// What a plant needs from the moss bed: how many squares it takes side by
/// side, and how tall it stands above its foot.
abstract interface class Footprint {
  /// Squares taken side by side, from the leftmost.
  int get span;

  /// How far it reaches above its foot, in art pixels.
  double get height;
}

/// A stretch of a hill's top where plants grow: a row of squares, each
/// [MossBed.square] art pixels wide, from [left] to [right], with plants'
/// feet on a line through ([left], [y]) that falls [slope] rows per column
/// (hill tops lean). Traced from the background, so a plant on any square
/// stands on the moss of [hill] and in front of everything behind it.
class MossLevel {
  const MossLevel(
    this.id, {
    required this.hill,
    required this.left,
    required this.right,
    required this.y,
    this.slope = 0,
    required this.maxHeight,
  });

  final String id;

  /// The `Occluder` whose top it's on, or null on the open floor (the
  /// stress test's strips): plants on it sort just in front of that hill
  /// and haze like it.
  final String? hill;

  final double left;
  final double right;

  /// The row plants' feet are on at [left].
  final double y;

  /// How many rows further down the feet are per column to the right.
  final double slope;

  /// The tallest plant that may grow here, in art pixels above its foot:
  /// low at the front, so plants there don't hide the jar, and at the
  /// back, so they don't cover the town in the window.
  final double maxHeight;

  int get columns => ((right - left) / MossBed.square).round();

  /// The foot on this level's line in column [x], on the art's grid.
  Offset footAt(double x) =>
      Offset(x.roundToDouble(), (y + slope * (x - left)).roundToDouble());
}

/// One square of the bed. A plant wider than one square takes
/// [Footprint.span] squares from this one rightward.
typedef PlotCell = ({String level, int column});

/// The planting rules: every plant takes whole squares on a level, so the
/// squares are the one answer to how much room is left. Shared by anything
/// that places plants (the scene now; planting, the shop and the save
/// later), so they always agree. Ported from v1's `MossBed`.
class MossBed {
  const MossBed(this.levels);

  final List<MossLevel> levels;

  /// A square's width in art pixels: half the soil patch, so a small plant
  /// takes two.
  static const square = 13.0;

  MossLevel level(String id) => levels.firstWhere((l) => l.id == id);

  /// The squares [plant] takes with its leftmost square at [anchor].
  static List<PlotCell> cellsOf(Footprint plant, PlotCell anchor) => [
    for (var i = 0; i < plant.span; i++)
      (level: anchor.level, column: anchor.column + i),
  ];

  /// Where the foot of [plant] goes with its leftmost square at [anchor]:
  /// under the middle of the squares it takes.
  Offset footOf(Footprint plant, PlotCell anchor) {
    final l = level(anchor.level);
    return l.footAt(l.left + square * (anchor.column + plant.span / 2));
  }

  /// Whether [plant] fits with its leftmost square at [anchor]: the level
  /// exists and has the headroom, and every square it needs is free of
  /// [taken].
  bool canPlace(Footprint plant, PlotCell anchor, Set<PlotCell> taken) =>
      whyNot(plant, anchor, taken) == null;

  /// Why [plant] can't go with its leftmost square at [anchor], in a few
  /// words for the player; null when it fits. A row of four squares with
  /// a plant in its middle has a square free at each end, which looks open
  /// but can't take a two-square plant.
  String? whyNot(Footprint plant, PlotCell anchor, Set<PlotCell> taken) {
    final l = levels.where((l) => l.id == anchor.level).firstOrNull;
    if (l == null) return 'No room to grow here';
    if (plant.height > l.maxHeight) return 'Too tall for here';
    final cells = cellsOf(plant, anchor);
    final inside = cells.where((c) => c.column >= 0 && c.column < l.columns);
    final free = inside.where((c) => !taken.contains(c)).length;
    if (free == cells.length) return null;
    if (plant.span > 1 && free > 0) {
      return 'Needs ${plant.span} open squares side by side';
    }
    if (inside.isEmpty) return 'No room to grow here';
    return 'Something is already here';
  }

  /// Every square [plant] could start on.
  List<PlotCell> openSpots(Footprint plant, Set<PlotCell> taken) => [
    for (final l in levels)
      for (var column = 0; column < l.columns; column++)
        if (canPlace(plant, (level: l.id, column: column), taken))
          (level: l.id, column: column),
  ];

  /// Squares nothing has taken.
  int freeSquares(Set<PlotCell> taken) => levels.fold(
    0,
    (sum, l) => sum + l.columns - taken.where((c) => c.level == l.id).length,
  );

  /// A good open square for [plant], or null when there's no room left:
  /// one with free neighbors, then near the jar's middle ([middle]).
  PlotCell? findSpot(
    Footprint plant,
    Set<PlotCell> taken, {
    double middle = 88,
  }) {
    PlotCell? best;
    var bestScore = double.negativeInfinity;
    for (final spot in openSpots(plant, taken)) {
      final mine = cellsOf(plant, spot);
      final crowded = taken
          .where(
            (t) =>
                t.level == spot.level &&
                mine.any((m) => (m.column - t.column).abs() <= 1),
          )
          .length;
      final score = -crowded * 1000 - (footOf(plant, spot).dx - middle).abs();
      if (score > bestScore) {
        bestScore = score;
        best = spot;
      }
    }
    return best;
  }

  /// The free square nearest [at] (art pixels) for [plant], for settling a
  /// plant whose square is taken or gone. Null when the bed is full.
  PlotCell? nearestSpot(Footprint plant, Offset at, Set<PlotCell> taken) {
    PlotCell? best;
    var nearest = double.infinity;
    for (final spot in openSpots(plant, taken)) {
      final d = (footOf(plant, spot) - at).distanceSquared;
      if (d < nearest) {
        nearest = d;
        best = spot;
      }
    }
    return best;
  }

  /// The square for [plant] nearest [at] (a finger, in art pixels), as its
  /// leftmost square so a wide plant centers on the point: on the level
  /// whose line is closest, or null when none is within [reach].
  PlotCell? cellNear(Footprint plant, Offset at, {double reach = 8}) {
    MossLevel? nearest;
    var gap = double.infinity;
    for (final l in levels) {
      if (at.dx < l.left - reach || at.dx > l.right + reach) continue;
      final x = at.dx.clamp(l.left, l.right);
      final d = (at.dy - (l.y + l.slope * (x - l.left))).abs();
      if (d < gap) {
        gap = d;
        nearest = l;
      }
    }
    if (nearest == null || gap > reach) return null;
    final span = plant.span.clamp(1, nearest.columns);
    final column = ((at.dx - nearest.left) / square - span / 2).round().clamp(
      0,
      nearest.columns - span,
    );
    return (level: nearest.id, column: column);
  }
}

/// Where plants are drawn, so neighbors grow into each other like plants in
/// a real terrarium instead of standing in a line. The squares don't
/// change; only the drawing moves. Ported from v1's `Nestling`.
///
/// - Plants side by side on a level (one's squares end where the next one's
///   start) form a cluster, and each is drawn [pull] of the way toward the
///   cluster's middle, so their edges overlap. A plant on its own stays put.
/// - Every other pair of squares sits [stagger] rows back, so one neighbor
///   tucks behind the next.
abstract final class Nestling {
  /// How far toward its cluster's middle each plant is drawn: neighbors end
  /// up about a fifth closer.
  static const pull = 0.2;

  /// How many art rows back a plant on an odd pair of squares is drawn.
  static const stagger = 1.0;

  /// The drawn foot of each of [plants] (its leftmost square and its
  /// footprint), in order, on whole art pixels.
  static List<Offset> feet(
    MossBed bed,
    List<({PlotCell cell, Footprint footprint})> plants,
  ) {
    final out = List<Offset>.filled(plants.length, Offset.zero);
    final byLevel = <String, List<int>>{};
    for (var i = 0; i < plants.length; i++) {
      (byLevel[plants[i].cell.level] ??= []).add(i);
    }
    for (final row in byLevel.values) {
      row.sort(
        (a, b) => plants[a].cell.column.compareTo(plants[b].cell.column),
      );
      var cluster = <int>[];
      void settle() {
        if (cluster.isEmpty) return;
        final feet = [
          for (final i in cluster)
            bed.footOf(plants[i].footprint, plants[i].cell),
        ];
        final middle = feet.fold(0.0, (sum, f) => sum + f.dx) / feet.length;
        for (var k = 0; k < cluster.length; k++) {
          final p = plants[cluster[k]];
          final l = bed.level(p.cell.level);
          final at = l.footAt(feet[k].dx + (middle - feet[k].dx) * pull);
          final back = (p.cell.column ~/ 2).isOdd ? stagger : 0.0;
          out[cluster[k]] = at.translate(0, -back);
        }
        cluster = [];
      }

      for (final i in row) {
        final last = cluster.lastOrNull;
        if (last != null &&
            plants[last].cell.column + plants[last].footprint.span !=
                plants[i].cell.column) {
          settle();
        }
        cluster.add(i);
      }
      settle();
    }
    return out;
  }
}
