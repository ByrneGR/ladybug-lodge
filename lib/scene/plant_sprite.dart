import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/plants.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'light_pass.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// A plant standing on its planting spot, in the depth-sorted band.
///
/// It's lit like the jar's art ([LightPass]): through its stage's normal
/// and occlusion maps, at its own size, relit only when the light changes,
/// drawn crisp, with the sprite light ramps ([LightPass.spriteRampsFile]).
/// The whole plant is one distance back for the haze ([hazeDepth]); its
/// haze map says how much of it each pixel takes (the outline less), and
/// it takes less of the haze's cool tint ([SceneLight.forSprites]). The
/// shadow it casts on the ground ([FootShadow]) is drawn into the art's
/// occlusion map (`withFootShadows`).
class PlantSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  PlantSprite({
    required this.plant,
    required TerrariumMap map,
    required ui.Image albedo,
    required ui.Image normal,
    required ui.Image occlusion,
    required ui.Image haze,
    required ui.Image ramps,
    ui.FragmentProgram? program,
  }) : spot = map.spot(plant.spot),
       groundRow = map.groundRowAt(map.spot(plant.spot).at),
       onHill = map.standingOn(map.spot(plant.spot).at) != null {
    final topLeft = spot.at - plant.type.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    size = Vector2(plant.type.size.width, plant.type.size.height);
    _depth = LightPass.scaled(haze, hazeDepth);
    pass = LightPass(
      albedo: albedo,
      normal: normal,
      ramps: ramps,
      occlusion: occlusion,
      depth: _depth,
      offset: topLeft,
      sprite: true,
      program: program,
    );
    updateDepth();
  }

  final Plant plant;
  final PlantingSpot spot;

  /// The row of ground it stands on: the `baseY` of the hill whose top
  /// its spot is on, or the spot's own row on the open floor
  /// ([TerrariumMap.groundRowAt]).
  final double groundRow;

  /// Whether its spot is on a hill's top ([TerrariumMap.standingOn]).
  final bool onHill;

  late final LightPass pass;
  late final ui.Image _depth;

  /// One step of [Depth.of]: on a hill, it sorts just in front of it.
  static const _inFront = 1 / 16;

  /// On the open floor, its foot's row; on a hill's top, just in front of
  /// that hill (whose front would otherwise cover it), behind anything
  /// standing further forward.
  @override
  double get footY => onHill ? groundRow + _inFront : groundRow;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// ground it stands on, so it hazes like the hill under it. Its depth map
  /// is its haze map times this.
  double get hazeDepth => SceneLight.depthOfRow(groundRow);

  @override
  void onLoad() => pass.update(game, 0);

  @override
  void update(double dt) => pass.update(game, dt);

  @override
  void render(ui.Canvas canvas) =>
      canvas.drawImage(pass.image, ui.Offset.zero, TerrariumGame.crisp);

  @override
  void onRemove() {
    pass.dispose();
    _depth.dispose();
    super.onRemove();
  }
}
