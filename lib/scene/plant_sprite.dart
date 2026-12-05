import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/plants.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';

/// A plant standing on its planting spot, in the depth-sorted band.
///
/// It's lit like the jar's art, through its stage's normal and occlusion
/// maps with the sprite light ramps, by its kind's [SpriteBatch] (every
/// plant of a kind and stage is lit in one pass), and drawn crisp from its
/// [slot]. The whole plant is one distance back for the haze ([hazeDepth]);
/// its haze map says how much of it each pixel takes (the outline less),
/// and it takes less of the haze's cool tint ([SceneLight.forSprites]). The
/// shadow it casts on the ground ([FootShadow]) is drawn into the art's
/// occlusion map and its soil patch's ([SoilPatchSprite]) by
/// `withFootShadows`.
class PlantSprite extends PositionComponent with DepthSorted {
  PlantSprite({
    required this.plant,
    required this.type,
    required TerrariumMap map,
    required this.slot,
  }) : spot = map.spot(plant.spot),
       groundRow = map.groundRowAt(map.spot(plant.spot).at),
       onHill = map.standingOn(map.spot(plant.spot).at) != null {
    final topLeft = spot.at - type.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    size = Vector2(type.size.width, type.size.height);
    slot
      ..cell = plant.stage
      ..offset = topLeft
      ..depth = hazeDepth;
    updateDepth();
  }

  final Plant plant;
  final PlantType type;
  final PlantingSpot spot;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// The row of ground it stands on: the `baseY` of the hill whose top
  /// its spot is on, or the spot's own row on the open floor
  /// ([TerrariumMap.groundRowAt]).
  final double groundRow;

  /// Whether its spot is on a hill's top ([TerrariumMap.standingOn]).
  final bool onHill;

  /// One step of [Depth.of].
  static const step = 1 / 16;

  /// On the open floor, its foot's row; on a hill's top, just in front of
  /// that hill (whose front would otherwise cover it), behind anything
  /// standing further forward. Two steps, so its soil patch fits between.
  @override
  double get footY => onHill ? groundRow + 2 * step : groundRow;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// ground it stands on, so it hazes like the hill under it. Its depth map
  /// is its haze map times this.
  double get hazeDepth => SceneLight.depthOfRow(groundRow);

  @override
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}

/// The soil patch a plant stands in ([SoilPatch]): lit like the plant
/// (the same haze, the sprite ramps), sorted one step behind it, so the
/// stems stand in it and it still draws over the hill it's dug into.
class SoilPatchSprite extends PositionComponent with DepthSorted {
  SoilPatchSprite({required this.plant, required this.slot}) {
    final patch = plant.type.patch;
    final topLeft = plant.spot.at - patch.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    size = Vector2(patch.size.width, patch.size.height);
    slot
      ..offset = topLeft
      ..depth = plant.hazeDepth;
    updateDepth();
  }

  final PlantSprite plant;

  /// Where it's lit, in its batch (one per patch and kind of plant: the
  /// plant's shadow is drawn into the batch's occlusion map).
  final SpriteSlot slot;

  @override
  double get footY => plant.footY - PlantSprite.step;

  @override
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
