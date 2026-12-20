import 'dart:ui' as ui;

import 'breeze.dart';
import 'offscreen.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// Lights one image through the light shader (`shaders/light.frag`) at its
/// own size, one fragment per pixel of it, into [image]: the jar's art
/// ([LitArt]), each pixel lit where it sits in the jar.
///
/// [update] relights only when the light or the sunbeams change (with
/// Reduce Motion the beams hold still, so it's lit once). Without the
/// shader (it failed to load) [image] is the albedo as painted.
class LightPass {
  LightPass({
    required this._albedo,
    required this._normal,
    required this.ramps,
    required this._occlusion,
    required this._depth,
    this._offset = ui.Offset.zero,
    this.sprite = false,
    ui.FragmentProgram? program,
  }) : _shader = program?.fragmentShader();

  /// A palette index image ([PaletteIndex]). A new one (the art with the
  /// water's next frame) relights at the next [update]; the caller owns
  /// and disposes it.
  ui.Image get albedo => _albedo;
  ui.Image _albedo;
  set albedo(ui.Image value) {
    if (identical(value, _albedo)) return;
    _albedo = value;
    _moved = true;
  }

  /// Its normal map (`lighting.py`'s format). A new one (the ground under
  /// a patch changed) relights at the next [update]; the caller owns and
  /// disposes it.
  ui.Image get normal => _normal;
  ui.Image _normal;
  set normal(ui.Image value) {
    if (identical(value, _normal)) return;
    _normal = value;
    _moved = true;
  }

  /// The palette's light ramps (`light_ramps.png`).
  final ui.Image ramps;

  /// Its contact shadows, in shares of `SceneLight.shadeSteps`. A new one
  /// relights at the next [update]; the caller owns and disposes it.
  ui.Image get occlusion => _occlusion;
  ui.Image _occlusion;
  set occlusion(ui.Image value) {
    if (identical(value, _occlusion)) return;
    _occlusion = value;
    _moved = true;
  }

  /// How far back each pixel is, for the haze (any size: it's sampled by
  /// the albedo's coordinates, so a 1 × 1 image is one depth for all). A
  /// new one (something walking forward or back) relights at the next
  /// [update]; the caller owns and disposes it.
  ui.Image get depth => _depth;
  ui.Image _depth;
  set depth(ui.Image value) {
    if (identical(value, _depth)) return;
    _depth = value;
    _moved = true;
  }

  /// Where the image's top-left sits in the jar, in art pixels, so each
  /// pixel is lit where it is. Moving it relights at the next [update].
  ui.Offset get offset => _offset;
  ui.Offset _offset;
  set offset(ui.Offset value) {
    if (value == _offset) return;
    _offset = value;
    _moved = true;
  }

  /// Moved, or a new albedo or depth, since it was last lit.
  bool _moved = false;

  /// Lit as a sprite ([SceneLight.forSprites]): a gentler haze tint.
  final bool sprite;

  ui.FragmentShader? _shader;
  ui.Image? _lit;
  SceneLight? _litWith;
  List<BeamLight> _litBeams = const [];
  BreezeLight _litBreeze = BreezeLight.still;
  double _sinceRelight = double.infinity;

  /// The light ramps for sprites (`art/pipeline/build_plants.py`): the
  /// palette's ramps with steps up kept within each color's own family, so
  /// the palest roses hold rather than turning orange. The jar's art uses
  /// `TerrariumArt.rampsFile`.
  static const spriteRampsFile = 'sprite_ramps.png';

  bool get hasShader => _shader != null;

  /// The image as lit now, or null before the first light (or without the
  /// shader).
  ui.Image? get lit => _lit;

  /// How many times it has been lit (for tests).
  int relights = 0;

  /// With `game.devSimulator`, how many times a second it's relit as the
  /// beams drift. They drift over many seconds, so this looks the same. A
  /// new time of day still relights at once.
  static const devRelightRate = 10.0;

  /// Relights if the light or the beams changed since the last time, or
  /// it moved ([offset], [depth]).
  void update(TerrariumGame game, double dt) {
    _sinceRelight += dt;
    final shader = _shader;
    if (shader == null) return;
    final light = game.lighting.scene;
    final beams = game.beamLights;
    final breeze = sprite ? game.breezeLight.forSprites : game.breezeLight;
    if (identical(light, _litWith) && !_moved) {
      if (_sameBeams(beams, _litBeams) && breeze == _litBreeze) return;
      if (game.devSimulator && _sinceRelight < 1 / devRelightRate) return;
    }
    _sinceRelight = 0;
    _moved = false;
    _litWith = light;
    _litBeams = beams;
    _litBreeze = breeze;
    final size = ui.Size(albedo.width.toDouble(), albedo.height.toDouble());
    (sprite ? light.forSprites : light).apply(
      shader,
      size: size,
      offset: offset,
      albedo: albedo,
      normal: normal,
      ramps: ramps,
      occlusion: occlusion,
      depth: depth,
      beams: beams,
      breeze: breeze,
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
        .drawRect(ui.Offset.zero & size, ui.Paint()..shader = shader);
    final picture = recorder.endRecording();
    final lit = Offscreen.image(picture, albedo.width, albedo.height);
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

  void dispose() {
    _lit?.dispose();
    _lit = null;
    _shader?.dispose();
    _shader = null;
  }

  /// [image] with its color scaled by [k] (0..1), opaque: a haze-share map
  /// times a plant's haze depth is its depth map.
  static ui.Image scaled(ui.Image image, double k) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImage(
      image,
      ui.Offset.zero,
      ui.Paint()
        ..filterQuality = ui.FilterQuality.none
        ..colorFilter = ui.ColorFilter.matrix([
          k, 0, 0, 0, 0, //
          0, k, 0, 0, 0, //
          0, 0, k, 0, 0, //
          0, 0, 0, 1, 0, //
        ]),
    );
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, image.width, image.height);
    picture.dispose();
    return out;
  }

  /// A [width] × [height] image of one gray (0..1, rounded to 1/255) in
  /// every channel, opaque: a flat occlusion or depth map.
  static ui.Image gray(double value, {int width = 1, int height = 1}) {
    final g = (value.clamp(0.0, 1.0) * 255).round();
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..color = ui.Color.fromARGB(255, g, g, g),
    );
    final picture = recorder.endRecording();
    final image = Offscreen.image(picture, width, height);
    picture.dispose();
    return image;
  }
}
