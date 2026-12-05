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
  /// every four of them spread along the paths, each on a strip of moss
  /// bed of its own (more than the jar's real levels hold), seeded so a
  /// run can be repeated.
  factory StressScene.of(
    int critters, {
    TerrariumMap base = TerrariumMap.sunsetJar,
    int seed = 1,
  }) {
    final random = math.Random(seed);
    final plantCount = critters * 3 ~/ 4;
    final strips = [
      for (var i = 0; i < plantCount; i++)
        _strip('stress$i', _alongPaths(base, random)),
    ];
    final map = TerrariumMap(
      nodes: base.nodes,
      edges: base.edges,
      levels: [...base.levels, ...strips],
      occluders: base.occluders,
    );
    return StressScene(
      map: map,
      plants: [
        for (final s in strips)
          Plant('mushroom', cell: (level: s.id, column: 0), stage: 3),
      ],
      critters: [
        for (var i = 0; i < critters; i++)
          Critter(
            'ladybug',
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

  /// Two squares on the open floor, a two-square plant's foot on [at].
  static MossLevel _strip(String id, Offset at) => MossLevel(
    id,
    hill: null,
    left: at.dx - MossBed.square,
    right: at.dx + MossBed.square,
    y: at.dy,
    maxHeight: double.infinity,
  );

  /// A whole-pixel point a little to one side of a random path edge.
  static Offset _alongPaths(TerrariumMap map, math.Random random) {
    final e = map.edges[random.nextInt(map.edges.length)];
    final a = map.node(e.from).at, b = map.node(e.to).at;
    final p = Offset.lerp(a, b, random.nextDouble())!;
    final side = (random.nextDouble() - 0.5) * 8;
    return Offset(p.dx.roundToDouble(), (p.dy + side).roundToDouble());
  }
}
