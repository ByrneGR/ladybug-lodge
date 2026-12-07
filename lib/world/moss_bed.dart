import 'dart:ui';

/// A side of a plant: a critter eating it stands on that side ([Plot.eatAt]),
/// and the bite comes out of that side of its cap.
enum PlantSide { left, right }

/// What a plant needs from the moss bed: how tall it stands above its foot.
abstract interface class Footprint {
  /// How far it reaches above its foot, in art pixels.
  double get height;
}

/// One spot on the moss bed where one plant grows: its soil patch's size,
/// on a hill's top. Traced from the background, so a plant on it stands on
/// the moss of [hill] and in front of everything behind it.
class Plot {
  const Plot(
    this.id, {
    required this.foot,
    required this.hill,
    required this.maxHeight,
  });

  /// Saved with the plant on it, so it never changes.
  final String id;

  /// Where the plant's foot stands, on the art's grid.
  final Offset foot;

  /// The `Occluder` whose top it's on, or null on the open floor (the
  /// stress test's): a plant on it sorts just in front of that hill and
  /// hazes like it.
  final String? hill;

  /// The tallest plant that may grow here, in art pixels above its foot:
  /// low at the front, so plants there don't hide the jar.
  final double maxHeight;

  /// Where a critter eating its plant from [side] stands: [MossBed.eatReach]
  /// to that side of its foot, a coarse row in front, so its head leaning in
  /// reaches the cap's edge and it draws in front of the plant.
  Offset eatAt(PlantSide side) =>
      foot +
      Offset(side == PlantSide.left ? -MossBed.eatReach : MossBed.eatReach, 2);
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

  /// Whether [plot] is one of a back row on its hill: another plot on the
  /// same hill stands more than a row in front of it. Its plant draws
  /// behind theirs.
  bool inBackRow(Plot plot) =>
      plot.hill != null &&
      plots.any((p) => p.hill == plot.hill && p.foot.dy > plot.foot.dy + 4);

  /// Whether [plant] fits on the plot called [id], none of [taken].
  bool canPlace(Footprint plant, String id, Set<String> taken) =>
      whyNot(plant, id, taken) == null;

  /// Why [plant] can't go on the plot called [id], in a few words for the
  /// player; null when it fits.
  String? whyNot(Footprint plant, String id, Set<String> taken) {
    final p = plotOrNull(id);
    if (p == null) return 'No room to grow here';
    if (taken.contains(id)) return 'Something is already here';
    if (plant.height > p.maxHeight) return 'Too tall for here';
    return null;
  }

  /// Every plot [plant] could go on now, in order.
  List<String> openSpots(Footprint plant, Set<String> taken) => [
    for (final p in plots)
      if (canPlace(plant, p.id, taken)) p.id,
  ];

  /// Plots nothing has taken.
  int freePlots(Set<String> taken) =>
      plots.where((p) => !taken.contains(p.id)).length;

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
      final d = (footOf(id) - at).distanceSquared;
      if (d < nearest) {
        nearest = d;
        best = id;
      }
    }
    return best;
  }

  /// The plot under a finger at [at] (art pixels): the one whose soil patch
  /// is nearest, if within [reach] of it; null otherwise. A patch is
  /// [plotWidth] wide and a few rows deep about its foot.
  String? plotNear(Offset at, {double reach = 12}) {
    String? best;
    var nearest = double.infinity;
    for (final p in plots) {
      final patch = Rect.fromLTRB(
        p.foot.dx - plotWidth / 2,
        p.foot.dy - 6,
        p.foot.dx + plotWidth / 2,
        p.foot.dy + 8,
      );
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
