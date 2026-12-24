import 'dart:ui';

import 'terraces.dart';

/// A side of a plant: a critter eating it stands on that side ([Plot.eatAt]),
/// and the bite comes out of that side of its cap.
enum PlantSide { left, right }

/// What a plant needs from the moss bed: how tall it stands above its foot.
abstract interface class Footprint {
  /// How far it reaches above its foot, in art pixels.
  double get height;
}

/// Something that goes on a plot: a kind of plant, or a thing. What the
/// planting guide needs to show it there.
abstract interface class Placeable implements Footprint {
  String get id;

  /// What the player calls it.
  String get name;

  /// Its canvas, and where on it it stands on its plot.
  Size get size;
  Offset get foot;

  /// The image whose first [size] is how it looks placed, for the guide's
  /// ghost of it.
  String get ghostSprite;

  /// The patch of moss it takes on its plot, and where on it its foot is.
  Size get patchSize;
  Offset get patchFoot;
}

/// Something that may stand only against a terrace wall (the waterfall):
/// on two plots side by side right under one ([Plot.wallBase],
/// [Plot.wallNext]), once the terrace above it is open too.
abstract interface class WallBound {
  /// Whether it goes only against a wall.
  bool get againstWall;
}

/// Whether [plant] goes only against a wall ([WallBound]).
bool _wallBound(Footprint plant) => switch (plant) {
  final WallBound w => w.againstWall,
  _ => false,
};

/// One spot on the moss where one plant grows: its soil patch's size.
class Plot {
  const Plot(
    this.id, {
    required this.foot,
    required this.maxHeight,
    this.terrace = 0,
    this.wallBase,
    this.wallNext,
  });

  /// The `baseY` of the terrace wall right behind it, if it's the left of
  /// two plots a waterfall may stand on ([WallBound]: `WALL_SPOTS` in
  /// `build_planter.py`); null for any other plot.
  final double? wallBase;

  /// The id of the plot to its right, which a waterfall standing here
  /// takes too; null if none may stand here.
  final String? wallNext;

  /// Saved with the plant on it, so it never changes.
  final String id;

  /// Where the plant's foot stands, on the art's grid.
  final Offset foot;

  /// The tallest plant that may grow here, in art pixels above its foot:
  /// low at the front, so plants there don't hide the planter.
  final double maxHeight;

  /// Which terrace it's on: 0 the front, open from the start, then the
  /// middle and the back, which open as the caretaker levels up
  /// ([Terraces]).
  final int terrace;

  /// Where a critter eating its plant from [side] stands: [MossBed.eatReach]
  /// to that side of its foot, a coarse row in front, so its head leaning in
  /// reaches the cap's edge and it draws in front of the plant.
  Offset eatAt(PlantSide side) =>
      foot +
      Offset(side == PlantSide.left ? -MossBed.eatReach : MossBed.eatReach, 2);

  /// Its soil patch: [MossBed.plotWidth] wide and a few rows deep about
  /// its foot. A finger on it picks the plot ([MossBed.plotNear]).
  Rect get patch => Rect.fromLTRB(
    foot.dx - MossBed.plotWidth / 2,
    foot.dy - 6,
    foot.dx + MossBed.plotWidth / 2,
    foot.dy + 8,
  );
}

/// The planting rules: the jar has a fixed set of [plots], one plant each,
/// so the plots are the one answer to how much room is left. Shared by
/// anything that places plants (planting, the save, the stress test), so
/// they always agree.
class MossBed {
  const MossBed(this.plots);

  final List<Plot> plots;

  /// A plot's width in art pixels: its soil patch's.
  static const plotWidth = 52.0;

  /// How far to the side of a plant's foot a critter eating it stands
  /// ([Plot.eatAt]), in art pixels: the ladybug leaning in (`CritterPose.reach`)
  /// reaches the cap's edge from there, clear of its stem.
  static const eatReach = 38.0;

  Plot plot(String id) => plots.firstWhere((p) => p.id == id);

  /// The plot called [id], or null if there's none.
  Plot? plotOrNull(String id) => plots.where((p) => p.id == id).firstOrNull;

  /// Where a plant's foot goes on the plot called [id].
  Offset footOf(String id) => plot(id).foot;

  /// The plots [plant] takes standing on the one called [id]: just that
  /// one, or it and the one to its right ([Plot.wallNext]) for a
  /// [WallBound] thing.
  List<String> plotsFor(Footprint plant, String id) => [
    id,
    if (_wallBound(plant)) ?plotOrNull(id)?.wallNext,
  ];

  /// Where [plant]'s foot goes on the plot called [id]: the plot's own, or
  /// midway between the two it takes ([plotsFor]), on a whole pixel.
  Offset siteOf(Footprint plant, String id) {
    final on = plotsFor(plant, id);
    final a = footOf(on.first), b = footOf(on.last);
    return Offset(((a.dx + b.dx) / 2).floorToDouble(), a.dy);
  }

  /// The ground [plant] takes on the plot called [id]: every patch of
  /// [plotsFor] and what's between.
  Rect patchFor(Footprint plant, String id) =>
      [for (final p in plotsFor(plant, id)) plot(p).patch]
          .reduce((a, b) => a.expandToInclude(b));

  /// The most of a plant's height a taller neighbor in front of it may
  /// hide ([crowding]): a fern in front of a fittonia hides 38% (lost under
  /// the fronds). Plants as tall or shorter in front may hide more: a fern
  /// in front of a fern hides 34 to 38% (layered and lush).
  static const maxHidden = 0.3;

  /// How far apart sideways two plots' feet may be for one plant to hide
  /// the other: plots in a terrace's staggered rows are 38 or 39 apart (their
  /// leaves overlap); plots along a row, 77 (side by side).
  static const sideReach = 60.0;

  /// How much of [back], on [behind], [front] on [ahead] hides: how far it
  /// rises above [back]'s foot, as a share of [back]'s height. None if
  /// [ahead] isn't in front of [behind] within [sideReach].
  static double hiddenShare(
    Footprint front,
    Plot ahead,
    Footprint back,
    Plot behind,
  ) {
    final rows = ahead.foot.dy - behind.foot.dy;
    if (rows <= 0 || (ahead.foot.dx - behind.foot.dx).abs() >= sideReach) {
      return 0;
    }
    return ((front.height - rows) / back.height).clamp(0.0, 1.0);
  }

  /// Why [plant] on the plot called [id] would crowd what's [growing] (by
  /// plot) or be crowded by it, in a few words for the player: taller
  /// plants go behind shorter ones, so it mustn't be taller than a plant
  /// behind it and hide more than [maxHidden] of it, nor be shorter than
  /// one in front that hides that much of it. Null when it's fine.
  String? crowding(Footprint plant, String id, Map<String, Footprint> growing) {
    final here = plotOrNull(id);
    if (here == null) return null;
    final own = plotsFor(plant, id);
    if (own.length > 1) {
      for (final p in own) {
        final why = _crowdingOn(plant, plot(p), growing);
        if (why != null) return why;
      }
      return null;
    }
    return _crowdingOn(plant, here, growing);
  }

  /// [crowding], on the one plot [here].
  String? _crowdingOn(
    Footprint plant,
    Plot here,
    Map<String, Footprint> growing,
  ) {
    for (final MapEntry(key: other, value: neighbor) in growing.entries) {
      final there = plotOrNull(other);
      if (there == null || other == here.id) continue;
      if (plant.height > neighbor.height &&
          hiddenShare(plant, here, neighbor, there) > maxHidden) {
        return "It'd hide the plant behind it";
      }
      if (neighbor.height > plant.height &&
          hiddenShare(neighbor, there, plant, here) > maxHidden) {
        return 'The plant in front would hide it';
      }
    }
    return null;
  }

  /// Whether [plant] fits on the plot called [id], none of [taken], on
  /// one of the [open] terraces, and not crowding what's [growing].
  bool canPlace(
    Footprint plant,
    String id,
    Set<String> taken, {
    Map<String, Footprint> growing = const {},
    int? open,
  }) => whyNot(plant, id, taken, growing: growing, open: open) == null;

  /// Why [plant] can't go on the plot called [id], in a few words for the
  /// player; null when it fits. Given what's [growing] on each
  /// plot, it mustn't hide a neighbor or be hidden by one ([crowding]);
  /// loading a save leaves that out, so a garden is never moved for it.
  /// Given how many terraces are [open] from the front ([Terraces]), a
  /// plot on a closed one says when it opens; loading leaves that out too
  /// (null: all open).
  String? whyNot(
    Footprint plant,
    String id,
    Set<String> taken, {
    Map<String, Footprint> growing = const {},
    int? open,
  }) {
    final p = plotOrNull(id);
    if (p == null) return 'No room to grow here';
    final wall = _wallBound(plant);
    if (wall && p.wallNext == null) return 'It goes against a wall';
    if (open != null && p.terrace >= open) {
      return Terraces.lockedNote(p.terrace);
    }
    // Against a wall, it reaches up onto the terrace behind: that one
    // must be open too.
    if (wall && open != null && p.terrace + 1 >= open) {
      return Terraces.lockedNote(p.terrace + 1);
    }
    final own = plotsFor(plant, id);
    if (own.any(taken.contains)) {
      return own.length > 1
          ? 'It needs two open spots here'
          : 'Something is already here';
    }
    if (own.any((o) => plant.height > plot(o).maxHeight)) {
      return 'Too tall for here';
    }
    if (crowding(plant, id, growing) case final why?) return why;
    return null;
  }

  /// The terrace that has to open for [plant] to go on [p]: its own, or
  /// the one behind it for one that stands against a wall ([WallBound]).
  int terraceNeeded(Footprint plant, Plot p) =>
      _wallBound(plant) ? p.terrace + 1 : p.terrace;

  /// Every plot [plant] could go on now, in order, on the [open]
  /// terraces (null: all).
  List<String> openSpots(
    Footprint plant,
    Set<String> taken, {
    Map<String, Footprint> growing = const {},
    int? open,
  }) => [
    for (final p in plots)
      if (canPlace(plant, p.id, taken, growing: growing, open: open)) p.id,
  ];

  /// Plots nothing has taken, on the [open] terraces (null: all).
  int freePlots(Set<String> taken, {int? open}) => plots
      .where((p) => !taken.contains(p.id) && (open == null || p.terrace < open))
      .length;

  /// A good open plot for [plant], or null when there's no room left: the
  /// one nearest the jar's middle ([middle]) and its center bed.
  String? findSpot(Footprint plant, Set<String> taken, {double middle = 176}) =>
      nearestSpot(plant, Offset(middle, 384), taken);

  /// The open plot for [plant] nearest [at] (art pixels), for settling a
  /// plant whose plot is taken or gone. Null when there's none.
  String? nearestSpot(Footprint plant, Offset at, Set<String> taken) {
    String? best;
    var nearest = double.infinity;
    for (final id in openSpots(plant, taken)) {
      final d = (siteOf(plant, id) - at).distanceSquared;
      if (d < nearest) {
        nearest = d;
        best = id;
      }
    }
    return best;
  }

  /// The plot [plant] would go on for a finger at [at] (art pixels):
  /// [plotNear]'s, or for a thing that takes two ([WallBound]) the left of
  /// the pair under the finger. A plot can be in two pairs: one that
  /// [fits] comes first, then the one whose middle is nearest.
  String? spotNear(
    Footprint plant,
    Offset at, {
    double reach = 12,
    bool Function(String id)? fits,
  }) {
    final under = plotNear(at, reach: reach);
    if (!_wallBound(plant)) return under;
    String? best;
    var nearest = double.infinity;
    var bestFits = false;
    for (final p in plots) {
      if (p.wallNext == null) continue;
      if (!patchFor(plant, p.id).inflate(reach).contains(at)) continue;
      final ok = fits?.call(p.id) ?? true;
      final d = (siteOf(plant, p.id) - at).distanceSquared;
      if (best == null ||
          (ok && !bestFits) ||
          (ok == bestFits && d < nearest)) {
        best = p.id;
        nearest = d;
        bestFits = ok;
      }
    }
    return best ?? under;
  }

  /// The plot under a finger at [at] (art pixels): the one whose soil patch
  /// is nearest, if within [reach] of it; null otherwise. A patch is
  /// [plotWidth] wide and a few rows deep about its foot.
  String? plotNear(Offset at, {double reach = 12}) {
    String? best;
    var nearest = double.infinity;
    for (final p in plots) {
      final patch = p.patch;
      final dx = at.dx < patch.left
          ? patch.left - at.dx
          : (at.dx > patch.right ? at.dx - patch.right : 0.0);
      final dy = at.dy < patch.top
          ? patch.top - at.dy
          : (at.dy > patch.bottom ? at.dy - patch.bottom : 0.0);
      // Inside a patch, the one whose foot is nearest wins.
      final d = dx * dx + dy * dy;
      final score = d == 0 ? -1 / (1 + (at - p.foot).distanceSquared) : d;
      if (d <= reach * reach && score < nearest) {
        nearest = score;
        best = p.id;
      }
    }
    return best;
  }
}
