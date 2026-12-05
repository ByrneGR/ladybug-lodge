import 'dart:ui' as ui;

import 'package:flame/components.dart';

import 'depth.dart';
import 'light_pass.dart';
import 'terrarium_game.dart';

/// The jar's art, lit by the scene's lights through its normal map
/// (`shaders/light.frag`, `SceneLight`), with its contact shadows from the
/// occlusion map and the haze over the far hills from the depth map.
///
/// The light is worked out at the art's own size into [image] by a
/// [LightPass], one shader fragment per art pixel, and that image is drawn
/// crisp, so the light stays on the pixel grid. It's relit only when the
/// light or the sunbeams change (with Reduce Motion the beams hold still, so
/// it's lit once). Without the shader (it failed to load) the art is drawn
/// as painted.
class LitArt extends Component with HasGameReference<TerrariumGame> {
  LitArt({
    required this.albedo,
    required this.normal,
    required this.ramps,
    required this.occlusion,
    required this.depth,
    this.program,
  }) : super(priority: Depth.art);

  /// The art as painted.
  final ui.Image albedo;

  /// Its normal map (`art/pipeline/build_lighting.py`).
  final ui.Image normal;

  /// The palette's light ramps (`light_ramps.png`).
  final ui.Image ramps;

  /// Its contact shadows and ambient occlusion (`build_lighting.py`).
  final ui.Image occlusion;

  /// How far back each pixel of the ground is, for the haze
  /// (`build_lighting.py`).
  final ui.Image depth;

  /// The light shader, or null to draw the art unlit.
  final ui.FragmentProgram? program;

  late final LightPass _pass = LightPass(
    albedo: albedo,
    normal: normal,
    ramps: ramps,
    occlusion: occlusion,
    depth: depth,
    program: program,
  );

  /// The art as lit now (as painted until the first light, or without the
  /// shader). Occluders cut their pixels from this.
  ui.Image get image => _pass.image;

  /// How many times the art has been lit (for tests).
  int get relights => _pass.relights;

  /// See [LightPass.devRelightRate].
  static const devRelightRate = LightPass.devRelightRate;

  @override
  void onLoad() => _pass.update(game, 0);

  @override
  void update(double dt) => _pass.update(game, dt);

  @override
  void render(ui.Canvas canvas) =>
      canvas.drawImage(image, ui.Offset.zero, TerrariumGame.crisp);

  @override
  void onRemove() {
    _pass.dispose();
    super.onRemove();
  }
}
