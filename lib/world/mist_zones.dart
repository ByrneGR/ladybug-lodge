import 'dart:math' as math;
import 'dart:ui' as ui;

/// Where a grown plant wants its mist: a few spots on its foliage, each to
/// be sprayed before it glows with dew (`TerrariumGame.sprayOn`), so it's
/// plain which part of it still wants mist. A bigger plant has more.
abstract final class MistZones {
  /// The fewest and most zones a plant has.
  static const fewest = 2, most = 4;

  /// Painted pixels of a grown plant per zone: its painted bounds' area
  /// over this, rounded, from [fewest] to [most].
  static const areaPerZone = 1300.0;

  /// How near the mist must settle to a zone's middle to fill it, in art
  /// pixels.
  static const reach = 9.0;

  /// Seconds of mist a zone takes to fill, so a sweep across it does but a
  /// flick past it doesn't.
  static const fillAfter = 0.08;

  /// How many zones a plant painted over [bounds] has.
  static int countFor(ui.Rect bounds) =>
      (bounds.width * bounds.height / areaPerZone).round().clamp(fewest, most);

  /// The zones of a grown plant whose mist settles on [spots] (canvas
  /// pixels, `TerrariumGame.mistSpots`) and is painted over [bounds]: each
  /// a spot on its foliage, spread as far apart as they go (farthest point
  /// first, then a few rounds of k-means, each middle snapped back onto
  /// the nearest spot), in order round the plant from its left over its
  /// top to its right, so they light in turn.
  static List<ui.Offset> of(List<math.Point<int>> spots, ui.Rect bounds) {
    if (spots.isEmpty) return const [];
    final points = [
      for (final s in spots) ui.Offset(s.x + 1.0, s.y + 1.0), // a bead's middle
    ];
    final k = math.min(countFor(bounds), points.length);
    // Farthest point first: from the topmost, each next the spot farthest
    // from those picked.
    var first = points.first;
    for (final p in points) {
      if (p.dy < first.dy) first = p;
    }
    final middles = [first];
    while (middles.length < k) {
      var best = points.first, far = -1.0;
      for (final p in points) {
        final d = middles.map((m) => (m - p).distanceSquared).reduce(math.min);
        if (d > far) {
          far = d;
          best = p;
        }
      }
      middles.add(best);
    }
    for (var round = 0; round < 6; round++) {
      final sums = List.filled(k, ui.Offset.zero), counts = List.filled(k, 0);
      for (final p in points) {
        final i = _nearest(middles, p);
        sums[i] += p;
        counts[i]++;
      }
      for (var i = 0; i < k; i++) {
        if (counts[i] > 0) middles[i] = sums[i] / counts[i].toDouble();
      }
    }
    final zones = [for (final m in middles) points[_nearest(points, m)]];
    final centre = bounds.bottomCenter;
    double angle(ui.Offset p) => math.atan2(p.dx - centre.dx, centre.dy - p.dy);
    return zones..sort((a, b) => angle(a).compareTo(angle(b)));
  }

  static int _nearest(List<ui.Offset> among, ui.Offset p) {
    var best = 0;
    var near = double.infinity;
    for (var i = 0; i < among.length; i++) {
      final d = (among[i] - p).distanceSquared;
      if (d < near) {
        near = d;
        best = i;
      }
    }
    return best;
  }
}

/// How far a plant's zones are filled this time the mister's out
/// (`TerrariumGame.mistFill`): the mist each has had, and those full.
class MistFill {
  MistFill(this.count);

  /// How many zones the plant has.
  final int count;

  final _soaked = <int, double>{};
  final filled = <int>{};

  /// Whether every zone is full.
  bool get done => filled.length >= count;

  /// [dt] seconds of mist on zone [zone]. Whether that just filled it.
  bool soak(int zone, double dt) {
    if (filled.contains(zone)) return false;
    final s = (_soaked[zone] ?? 0) + dt;
    _soaked[zone] = s;
    if (s < MistZones.fillAfter) return false;
    filled.add(zone);
    return true;
  }
}
