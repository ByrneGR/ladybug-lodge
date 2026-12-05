import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/critters.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'light_pass.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// A critter standing on its path node, in the depth-sorted band.
///
/// It's lit like a plant ([LightPass] with the sprite ramps): through its
/// normal and occlusion maps, at its own size, relit only when the light
/// changes, drawn crisp. The whole critter is one distance back for the
/// haze ([hazeDepth], the ground it stands on); its haze map says how much
/// of it each pixel takes. Its shadow on the ground ([CritterType.shadow])
/// is drawn into the art's occlusion map at load, like a plant's: critters
/// stand still for now.
class CritterSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  CritterSprite({
    required this.critter,
    required TerrariumMap map,
    required ui.Image albedo,
    required ui.Image normal,
    required ui.Image occlusion,
    required ui.Image haze,
    required ui.Image ramps,
    ui.FragmentProgram? program,
  }) : at = map.node(critter.node).at,
       groundRow = map.groundRowAt(map.node(critter.node).at) {
    final topLeft = at - critter.type.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    size = Vector2(critter.type.size.width, critter.type.size.height);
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

  final Critter critter;

  /// Where its feet are, in art pixels.
  final ui.Offset at;

  /// The row of ground it stands on ([TerrariumMap.groundRowAt]).
  final double groundRow;

  late final LightPass pass;
  late final ui.Image _depth;

  @override
  double get footY => at.dy;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// ground it stands on.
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
