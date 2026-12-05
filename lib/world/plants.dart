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

  /// From [raisedFull] art pixels up, a shadow is [raisedSize] its size
  /// and [raisedSteps] as dark (`raised`).
  static const raisedFull = 30.0;
  static const raisedSize = 0.55;
  static const raisedSteps = 0.9;

  /// The shadow of something [lift] art pixels up off the ground (a
  /// critter flying): smaller and fainter the higher it is, down to
  /// [raisedSize] and [raisedSteps] of this one from [raisedFull] up. It
  /// stays put around the foot below it.
  FootShadow raised(double lift) {
    final k = (lift / raisedFull).clamp(0.0, 1.0);
    final size = 1 - (1 - raisedSize) * k;
    return FootShadow(
      halfWidth: halfWidth * size,
      halfHeight: halfHeight * size,
      offset: offset,
      steps: steps * (1 - (1 - raisedSteps) * k),
    );
  }

  /// The art pixels it can touch around [foot].
  Rect boundsAt(Offset foot) => Rect.fromCenter(
    center: foot + offset,
    width: halfWidth * 2,
    height: halfHeight * 2,
  );
}

/// The patch of turned earth a planted plant stands in, so it reads as
/// planted: drawn by `art/pipeline/build_plants.py` (`PATCHES`) in the
/// jar's soil browns, lit like the plant, just behind it. It belongs to the
/// planting, not a growth stage: every stage stands in the same soil.
class SoilPatch {
  const SoilPatch({required this.maps, required this.size, required this.foot});

  /// Its sprite and maps (`PlantStage.named`).
  final PlantStage maps;

  /// Its canvas, in art pixels.
  final Size size;

  /// Where the plant's foot lands on it: most of the patch shows in front
  /// of the stems, and a little at their sides.
  final Offset foot;

  /// The patch for small plants: a little wider than the mushroom's caps.
  static const small = SoilPatch(
    maps: PlantStage.named('soil_patch'),
    size: Size(26, 7),
    foot: Offset(13, 3),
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
    this.patch = SoilPatch.small,
  });

  final String id;

  /// Every stage's canvas, in art pixels.
  final Size size;

  /// Where the plant meets the ground on the canvas, in art pixels from its
  /// top-left: on a planting spot, this lands on the spot's `at`.
  final Offset foot;

  final List<PlantStage> stages;

  /// The shadow it casts around its foot (on the moss and its soil patch).
  final FootShadow shadow;

  /// The soil it's planted in.
  final SoilPatch patch;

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
