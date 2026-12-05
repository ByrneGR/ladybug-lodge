import 'dart:ui';

/// One stage of a plant's growth: its sprite and the maps the light shader
/// reads, as image files under `assets/images/` (written by
/// `art/pipeline/build_plants.py`).
class PlantStage {
  const PlantStage({
    required this.sprite,
    required this.normal,
    required this.occlusion,
    required this.haze,
  });

  /// `plants/<name>`: the sprite and its maps, named as the pipeline
  /// writes them.
  const PlantStage.named(String name)
    : sprite = 'plants/$name.png',
      normal = 'plants/${name}_normal.png',
      occlusion = 'plants/${name}_occlusion.png',
      haze = 'plants/${name}_haze.png';

  final String sprite;
  final String normal;

  /// Its contact shadows (stems under their caps, and their feet), in
  /// shares of `SceneLight.shadeSteps`.
  final String occlusion;

  /// How much of the plant's haze each pixel takes (the outline less).
  final String haze;
}

/// The shadow a plant casts on the ground around its foot: an oval of
/// light-ramp steps darker, [steps] in its middle (about two once the haze
/// softens it, on a hill partway back) and fading to none at its
/// edge, [halfWidth] by [halfHeight] art pixels, its middle [offset] from
/// the foot (down and right, away from the sun, so most of it lands on the
/// moss in front of the foot rather than behind the stems). Drawn into the
/// art's occlusion map, so the moss under it steps darker along its ramps.
class FootShadow {
  const FootShadow({
    required this.halfWidth,
    this.halfHeight = 3,
    this.offset = const Offset(1.5, 0.5),
    this.steps = 2.4,
  });

  final double halfWidth;
  final double halfHeight;
  final Offset offset;
  final double steps;

  /// How many steps darker the ground at [p] is, for a plant whose foot is
  /// at [foot].
  double stepsAt(Offset foot, Offset p) {
    final d = p - (foot + offset);
    final r =
        (d.dx / halfWidth) * (d.dx / halfWidth) +
        (d.dy / halfHeight) * (d.dy / halfHeight);
    return r >= 1 ? 0 : steps * (1 - r);
  }

  /// The art pixels it can touch around [foot].
  Rect boundsAt(Offset foot) => Rect.fromCenter(
    center: foot + offset,
    width: halfWidth * 2,
    height: halfHeight * 2,
  );
}

/// A kind of plant: its growth stages, first to last, all drawn on one
/// canvas of [size] art pixels with the foot at [foot], so a plant stays put
/// on its spot as it grows.
class PlantType {
  const PlantType({
    required this.id,
    required this.size,
    required this.foot,
    required this.stages,
    required this.shadow,
  });

  final String id;

  /// Every stage's canvas, in art pixels.
  final Size size;

  /// Where the plant meets the ground on the canvas, in art pixels from its
  /// top-left: on a planting spot, this lands on the spot's `at`.
  final Offset foot;

  final List<PlantStage> stages;

  /// The shadow it casts around its foot.
  final FootShadow shadow;

  /// A cluster of rosy toadstools. One stage for now: grown.
  static const mushroomCluster = PlantType(
    id: 'mushroomCluster',
    size: Size(20, 20),
    foot: Offset(10, 20),
    stages: [PlantStage.named('mushroom_cluster')],
    shadow: FootShadow(halfWidth: 11),
  );

  static const all = [mushroomCluster];
}

/// A plant in the jar: which kind, on which planting spot, at which stage.
class Plant {
  const Plant(this.type, {required this.spot, this.stage = 0});
  final PlantType type;

  /// The planting spot's id (`TerrariumMap.spots`).
  final String spot;

  /// Index into [PlantType.stages].
  final int stage;

  PlantStage get current => type.stages[stage];
}
