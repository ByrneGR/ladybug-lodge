import 'dart:ui' as ui;

import 'package:flame/components.dart';

import 'critter_sprite.dart';
import 'depth.dart';
import 'light_pass.dart';
import 'occluders.dart';
import 'offscreen.dart';
import 'terrarium_game.dart';
import 'water.dart';

/// The jar's art, lit by the scene's lights through its normal map
/// (`shaders/light.frag`, `SceneLight`), with its contact shadows from the
/// occlusion map and the haze over the far hills from the depth map.
///
/// The light is worked out at the art's own size into [image] by a
/// [LightPass], one shader fragment per pixel of the art, and that image
/// is drawn crisp at art size, so the
/// light stays on the pixel grid. It's relit ([relight], after
/// everything has moved each frame) only when the light, the sunbeams or a
/// critter's shadow change (with Reduce Motion the beams hold still, so a
/// still jar is lit once). Critters' shadows ([CritterShadow]) are added to
/// its contact shadows ([shadows]), with the hills in front of each cut out
/// of it. Without the shader (it failed to load) the art is drawn as
/// painted.
class LitArt extends Component {
  LitArt({
    required this.albedo,
    required this.index,
    required this.normal,
    required this.ramps,
    required ui.Image occlusion,
    required this.depth,
    this.program,
  }) : _occlusion = occlusion,
       _pass = LightPass(
         albedo: index,
         normal: normal,
         ramps: ramps,
         occlusion: occlusion,
         depth: depth,
         program: program,
       ),
       super(priority: Depth.art);

  /// The art as painted.
  final ui.Image albedo;

  /// The same as palette indices ([PaletteIndex]), as the shader reads it.
  final ui.Image index;

  /// Its normal map (`art/pipeline/build_lodge.py`).
  final ui.Image normal;

  /// The palette's light ramps (`light_ramps.png`).
  final ui.Image ramps;

  /// Its contact shadows and ambient occlusion (`build_lodge.py`), with
  /// the plants' shadows: without the critters'. Set anew when a plant
  /// grows (its shadow changes); the critters' shadows are added over it
  /// again at the next [relight]. Whoever sets it owns the old one.
  ui.Image get occlusion => _occlusion;
  ui.Image _occlusion;
  set occlusion(ui.Image image) {
    if (identical(image, _occlusion)) return;
    final composed = _pass.occlusion;
    if (!identical(composed, _occlusion)) composed.dispose();
    _occlusion = image;
    _pass.occlusion = image;
    _shadowKeys = null;
  }

  /// How far back each pixel of the ground is, for the haze
  /// (`build_lodge.py`).
  final ui.Image depth;

  /// The art's size in art pixels: the world's units.
  ui.Rect get bounds =>
      ui.Rect.fromLTWH(0, 0, albedo.width.toDouble(), albedo.height.toDouble());

  /// The light shader, or null to draw the art unlit.
  final ui.FragmentProgram? program;

  final LightPass _pass;

  /// The contact shadows it's lit with now: [occlusion] with the critters'
  /// shadows added.
  ui.Image get shadows => _pass.occlusion;

  /// The art as lit now (as painted until the first light, or without the
  /// shader, with the water's frame). Occluders cut their pixels from this.
  ui.Image get image => _pass.lit ?? _waterPainted ?? albedo;

  /// The palette index image it's lit from now: [index] with the water's
  /// frame, if it shows one.
  ui.Image get litFrom => _pass.albedo;

  /// The water's frame in the art now, or null for the painting.
  int? get waterFrame => _waterFrame;
  int? _waterFrame;

  /// The art with the water's frame: as indices (to light), or as painted
  /// (without the shader).
  ui.Image? _waterIndex, _waterPainted;

  /// Takes [water]'s frame into the art if it changed, so the next light
  /// shows it.
  void _showWater(Water? water) {
    final frame = water?.frame;
    if (frame == _waterFrame) return;
    _waterFrame = frame;
    final oldIndex = _waterIndex, oldPainted = _waterPainted;
    _waterIndex = _waterPainted = null;
    if (frame != null) {
      if (_pass.hasShader) {
        _waterIndex = water!.over(index, water.index, frame);
      } else {
        _waterPainted = water!.over(albedo, water.colors, frame);
      }
    }
    _pass.albedo = _waterIndex ?? index;
    oldIndex?.dispose();
    oldPainted?.dispose();
  }

  /// How many times the art has been lit (for tests).
  int get relights => _pass.relights;

  /// See [LightPass.devRelightRate].
  static const devRelightRate = LightPass.devRelightRate;

  /// The critters' shadows as last added, or null to add them again.
  List<(ui.Offset, double, bool, int)>? _shadowKeys = const [];

  /// Adds the critters' [casts] to the contact shadows if any moved, takes
  /// in the [water]'s frame if it changed, then relights if anything
  /// changed. [occluders] cut each shadow where they're in front of it.
  void relight(
    TerrariumGame game,
    double dt, {
    List<CritterShadow> casts = const [],
    List<OccluderSprite> occluders = const [],
    Water? water,
  }) {
    _showWater(water);
    final keys = [for (final c in casts) c.look];
    final last = _shadowKeys;
    if (last == null || !_sameKeys(keys, last)) {
      _shadowKeys = keys;
      final old = _pass.occlusion;
      _pass.occlusion = casts.isEmpty
          ? occlusion
          : _withShadows(casts, occluders);
      if (!identical(old, occlusion)) old.dispose();
    }
    _pass.update(game, dt);
  }

  /// [occlusion] with each shadow added (the darker of the two), less the
  /// occluders sorted in front of it.
  ui.Image _withShadows(
    List<CritterShadow> casts,
    List<OccluderSprite> occluders,
  ) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawImage(occlusion, ui.Offset.zero, TerrariumGame.crisp);
    final add = ui.Paint()..blendMode = ui.BlendMode.lighten;
    final cut = ui.Paint()
      ..blendMode = ui.BlendMode.dstOut
      ..filterQuality = ui.FilterQuality.none;
    for (final cast in casts) {
      final area = cast.area;
      canvas.saveLayer(area, add);
      cast.paint(canvas);
      for (final o in occluders) {
        if (o.priority <= cast.priority) continue;
        final rect = o.bounds;
        if (!rect.overlaps(area)) continue;
        canvas.drawImageRect(o.image, o.imageRect, rect, cut);
      }
      canvas.restore();
    }
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, occlusion.width, occlusion.height);
    picture.dispose();
    return out;
  }

  static bool _sameKeys(
    List<(ui.Offset, double, bool, int)> a,
    List<(ui.Offset, double, bool, int)> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void render(ui.Canvas canvas) {
    final shown = image;
    canvas.drawImageRect(
      shown,
      ui.Rect.fromLTWH(0, 0, shown.width.toDouble(), shown.height.toDouble()),
      bounds,
      TerrariumGame.crisp,
    );
  }

  @override
  void onRemove() {
    if (!identical(_pass.occlusion, occlusion)) _pass.occlusion.dispose();
    _pass.dispose();
    _waterIndex?.dispose();
    _waterPainted?.dispose();
    super.onRemove();
  }
}
