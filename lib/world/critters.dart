import 'dart:ui';

import 'plants.dart';

/// A critter's sprite and the maps the light shader reads, as image files
/// under `assets/images/` (written by `art/pipeline/build_critters.py`).
class CritterLook {
  const CritterLook({
    required this.sprite,
    required this.normal,
    required this.occlusion,
    required this.haze,
  });

  /// `critters/<name>`: the sprite and its maps, named as the pipeline
  /// writes them.
  const CritterLook.named(String name)
    : sprite = 'critters/$name.png',
      normal = 'critters/${name}_normal.png',
      occlusion = 'critters/${name}_occlusion.png',
      haze = 'critters/${name}_haze.png';

  final String sprite;
  final String normal;

  /// Its contact shadows (the body's underside), in shares of
  /// `SceneLight.shadeSteps`.
  final String occlusion;

  /// How much of the critter's haze each pixel takes (the outline and its
  /// dark marks none).
  final String haze;
}

/// A kind of critter: its look, on a canvas of [size] art pixels with its
/// feet at [foot], and the shadow it casts on the ground.
class CritterType {
  const CritterType({
    required this.id,
    required this.size,
    required this.foot,
    required this.look,
    required this.shadow,
  });

  final String id;

  /// Its canvas, in art pixels.
  final Size size;

  /// Where it meets the ground on the canvas, in art pixels from its
  /// top-left: on a path node, this lands on the node's `at`.
  final Offset foot;

  final CritterLook look;

  /// The shadow it casts around its feet.
  final FootShadow shadow;

  /// A ladybug, facing right: a glossy red shell with five spots, a big
  /// head with a cream face, and red-tipped antennae.
  static const ladybug = CritterType(
    id: 'ladybug',
    size: Size(23, 17),
    foot: Offset(11, 17),
    look: CritterLook.named('ladybug'),
    shadow: FootShadow(halfWidth: 10, halfHeight: 2.5, offset: Offset(1, -1)),
  );

  static const all = [ladybug];
}

/// A critter in the jar: which kind, standing on which path node.
class Critter {
  const Critter(this.type, {required this.node});
  final CritterType type;

  /// The path node's id (`TerrariumMap.nodes`).
  final String node;
}
