import 'dart:ui' as ui;

import 'package:flame/components.dart';

import 'depth.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// The jar's art, lit by the scene's lights through its normal map
/// (`shaders/light.frag`, [SceneLight]), with its contact shadows from the
/// occlusion map and the haze over the far hills from the depth map.
///
/// The light is worked out at the art's own size into [image], one shader
/// fragment per art pixel, and that image is drawn crisp, so the light stays
/// on the pixel grid. It's relit only when the light or the sunbeams change
/// (with Reduce Motion the beams hold still, so it's lit once). Without the
/// shader (it failed to load) the art is drawn as painted.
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

  ui.FragmentShader? _shader;
  ui.Image? _lit;
  SceneLight? _litWith;
  List<BeamLight> _litBeams = const [];

  /// The art as lit now (as painted until the first light, or without the
  /// shader). Occluders cut their pixels from this.
  ui.Image get image => _lit ?? albedo;

  /// How many times the art has been lit (for tests).
  int relights = 0;

  @override
  void onLoad() {
    _shader = program?.fragmentShader();
    _relightIfChanged();
  }

  @override
  void update(double dt) => _relightIfChanged();

  void _relightIfChanged() {
    final light = game.lighting.scene;
    final beams = game.beamLights;
    if (_shader == null ||
        (identical(light, _litWith) && _sameBeams(beams, _litBeams))) {
      return;
    }
    _litWith = light;
    _litBeams = beams;
    final shader = _shader!;
    final size = ui.Size(albedo.width.toDouble(), albedo.height.toDouble());
    light.apply(
      shader,
      size: size,
      albedo: albedo,
      normal: normal,
      ramps: ramps,
      occlusion: occlusion,
      depth: depth,
      beams: beams,
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
        .drawRect(ui.Offset.zero & size, ui.Paint()..shader = shader);
    final picture = recorder.endRecording();
    final lit = picture.toImageSync(albedo.width, albedo.height);
    picture.dispose();
    _lit?.dispose();
    _lit = lit;
    relights++;
  }

  static bool _sameBeams(List<BeamLight> a, List<BeamLight> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void render(ui.Canvas canvas) =>
      canvas.drawImage(image, ui.Offset.zero, TerrariumGame.crisp);

  @override
  void onRemove() {
    _lit?.dispose();
    _lit = null;
    _shader?.dispose();
    super.onRemove();
  }
}
