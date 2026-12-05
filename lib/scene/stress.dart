import 'dart:math' as math;
import 'dart:ui';

import '../world/critters.dart';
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
  /// every four of them on spots spread along the paths (the jar has only
  /// a few real planting spots), seeded so a run can be repeated.
  factory StressScene.of(
    int critters, {
    TerrariumMap base = TerrariumMap.sunsetJar,
    int seed = 1,
  }) {
    final random = math.Random(seed);
    final plantCount = critters * 3 ~/ 4;
    final spots = [
      for (var i = 0; i < plantCount; i++)
        PlantingSpot('stress$i', _alongPaths(base, random)),
    ];
    final map = TerrariumMap(
      nodes: base.nodes,
      edges: base.edges,
      spots: [...base.spots, ...spots],
      occluders: base.occluders,
    );
    return StressScene(
      map: map,
      plants: [
        for (final s in spots) Plant(PlantType.mushroomCluster, spot: s.id),
      ],
      critters: [
        for (var i = 0; i < critters; i++)
          Critter(
            CritterType.ladybug,
            node: base.nodes[random.nextInt(base.nodes.length)].id,
          ),
      ],
    );
  }

  final TerrariumMap map;
  final List<Plant> plants;
  final List<Critter> critters;

  /// The levels the debug button steps through: 0 is the normal jar (with
  /// the frame stats shown), then this many ladybugs.
  static const levels = [0, 10, 20, 40];

  /// A whole-pixel point a little to one side of a random path edge.
  static Offset _alongPaths(TerrariumMap map, math.Random random) {
    final e = map.edges[random.nextInt(map.edges.length)];
    final a = map.node(e.from).at, b = map.node(e.to).at;
    final p = Offset.lerp(a, b, random.nextDouble())!;
    final side = (random.nextDouble() - 0.5) * 8;
    return Offset(p.dx.roundToDouble(), (p.dy + side).roundToDouble());
  }
}
