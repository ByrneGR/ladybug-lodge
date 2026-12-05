import 'dart:ui';

import 'plants.dart';

/// What a critter is doing in one frame of its sheet. A sheet holds one
/// frame per pose, side by side, in this order.
enum CritterPose {
  /// Standing still: most of the time.
  rest,

  /// Settled a pixel lower, as if breathing out.
  breathe,

  /// Eyes shut.
  blink,

  /// An antenna stretched up a pixel.
  twitch,

  /// The walk cycle, four frames, legs in two sets that take turns: one
  /// set forward while the other's back, then passing (one set lifted).
  /// Each frame moves the critter one pixel on, so the planted feet stay
  /// put on the ground.
  walk0,
  walk1,
  walk2,
  walk3;

  /// The walk cycle, in order.
  static const walk = [walk0, walk1, walk2, walk3];
}

/// Which way a critter faces. Sheets are drawn facing right; the pipeline
/// writes each one facing left too ([CritterLook.facing]).
enum Facing { right, left }

/// A critter's sprite sheet and the maps the light shader reads, as image
/// files under `assets/images/` (written by `art/pipeline/build_critters.py`):
/// one frame per [CritterPose], side by side, each on the critter's canvas.
class CritterLook {
  /// `critters/<name>`: the sprite and its maps, named as the pipeline
  /// writes them.
  const CritterLook.named(this.name);

  final String name;

  String get sprite => 'critters/$name.png';
  String get normal => 'critters/${name}_normal.png';

  /// Its contact shadows (the body's underside), in shares of
  /// `SceneLight.shadeSteps`.
  String get occlusion => 'critters/${name}_occlusion.png';

  /// How much of the critter's haze each pixel takes (the outline and its
  /// dark marks none).
  String get haze => 'critters/${name}_haze.png';

  /// The same critter facing [facing]: its sheets as drawn (facing right),
  /// or `<name>_left`, which the pipeline writes mirrored with its painted
  /// light kept on the sun's side (`face_left` in `build_critters.py`).
  CritterLook facing(Facing facing) =>
      facing == Facing.right ? this : CritterLook.named('${name}_left');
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

  /// One frame's canvas, in art pixels (the sheet is one per pose).
  final Size size;

  /// Where it meets the ground on the canvas, in art pixels from its
  /// top-left: on a path node, this lands on the node's `at`.
  final Offset foot;

  final CritterLook look;

  /// The shadow it casts around its feet.
  final FootShadow shadow;

  /// Where [pose]'s frame starts on the sheet, in art pixels.
  double frameLeft(CritterPose pose) => pose.index * size.width;

  /// Where its feet are on a frame facing [facing]: mirrored for left.
  Offset footFacing(Facing facing) =>
      facing == Facing.right ? foot : Offset(size.width - foot.dx, foot.dy);

  /// A ladybug, facing right: a glossy red shell with five spots, a big
  /// head with a cream face, and red-tipped antennae.
  static const ladybug = CritterType(
    id: 'ladybug',
    size: Size(23, 17),
    foot: Offset(11, 17),
    look: CritterLook.named('ladybug'),
    shadow: FootShadow(halfWidth: 10, halfHeight: 2.5, offset: Offset(1, 0)),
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
