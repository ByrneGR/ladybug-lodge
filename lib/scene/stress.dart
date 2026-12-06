import 'dart:math' as math;
import 'dart:ui';

import '../world/critters.dart';
import '../world/moss_bed.dart';
import '../world/plants.dart';
import '../world/terrarium_map.dart';

/// Debug: a jar filled with many ladybugs and mushrooms, to measure how
/// the scene holds up full (`docs/spike-plan.md`, step 0). Never saved.
class StressScene {
  const StressScene({
    required this.map,
    required this.plants,
    required this.critters,
  });

  /// [critters] ladybugs on random path nodes, and three mushrooms for
  /// every four of them spread along the paths, each on a plot of its own
  /// on the open floor (more than the jar's real plots hold), seeded so a
  /// run can be repeated.
  factory StressScene.of(
    int critters, {
    TerrariumMap base = TerrariumMap.sunsetJar,
    int seed = 1,
  }) {
    final random = math.Random(seed);
    // On the dirt, not the hilltops (where critters only go to eat).
    final rest = base.restNodes;
    final plantCount = critters * 3 ~/ 4;
    final strips = [
      for (var i = 0; i < plantCount; i++)
        Plot(
          'stress$i',
          foot: _alongPaths(base, random),
          hill: null,
          maxHeight: double.infinity,
        ),
    ];
    final map = TerrariumMap(
      nodes: base.nodes,
      edges: base.edges,
      plots: [...base.plots, ...strips],
      occluders: base.occluders,
      tops: base.tops,
    );
    return StressScene(
      map: map,
      plants: [for (final s in strips) Plant('mushroom', plot: s.id, stage: 3)],
      critters: [
        for (var i = 0; i < critters; i++)
          Critter('ladybug', node: rest[random.nextInt(rest.length)].id),
      ],
    );
  }

  final TerrariumMap map;
  final List<Plant> plants;
  final List<Critter> critters;

  /// The levels the debug button steps through: 0 is the normal jar (with
  /// the frame stats shown), then this many ladybugs.
  static const levels = [0, 10, 20, 40];

  /// A whole-pixel point a little to one side of a random path edge on the
  /// dirt (not up a hilltop).
  static Offset _alongPaths(TerrariumMap map, math.Random random) {
    final rest = {for (final n in map.restNodes) n.id};
    final edges = [
      for (final e in map.edges)
        if (rest.contains(e.from) && rest.contains(e.to)) e,
    ];
    final e = edges[random.nextInt(edges.length)];
    final points = map.edgePoints(e.from, e.to);
    final i = random.nextInt(points.length - 1);
    final p = Offset.lerp(points[i], points[i + 1], random.nextDouble())!;
    final side = (random.nextDouble() - 0.5) * 16;
    return Offset(p.dx.roundToDouble(), (p.dy + side).roundToDouble());
  }
}
