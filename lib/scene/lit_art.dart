import 'dart:ui' as ui;

import 'package:flame/components.dart';

import 'critter_sprite.dart';
import 'depth.dart';
import 'light_pass.dart';
import 'occluders.dart';
import 'offscreen.dart';
import 'terrarium_game.dart';

/// The jar's art, lit by the scene's lights through its normal map
/// (`shaders/light.frag`, `SceneLight`), with its contact shadows from the
/// occlusion map and the haze over the far hills from the depth map.
///
/// The light is worked out at the art's own size into [image] by a
/// [LightPass], one shader fragment per pixel of the art ([density] to an
/// art pixel each way), and that image is drawn crisp at art size, so the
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
    this.density = 1,
    this.program,
  }) : _occlusion = occlusion,
       _pass = LightPass(
         albedo: index,
         normal: normal,
         ramps: ramps,
         occlusion: occlusion,
         depth: depth,
         density: density,
         program: program,
       ),
       super(priority: Depth.art);

  /// The art as painted.
  final ui.Image albedo;

  /// The same as palette indices ([PaletteIndex]), as the shader reads it.
  final ui.Image index;

  /// Its normal map (`art/pipeline/build_lighting.py`).
  final ui.Image normal;

  /// The palette's light ramps (`light_ramps.png`).
  final ui.Image ramps;

  /// Its contact shadows and ambient occlusion (`build_lighting.py`), with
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
  /// (`build_lighting.py`).
  final ui.Image depth;

  /// How many of the art's pixels make an art pixel each way
  /// ([TerrariumArt.densityOf]): its maps are the same size as it.
  final int density;

  /// The art's size in art pixels: the world's units.
  ui.Rect get bounds =>
      ui.Rect.fromLTWH(0, 0, albedo.width / density, albedo.height / density);

  /// The light shader, or null to draw the art unlit.
  final ui.FragmentProgram? program;

  final LightPass _pass;

  /// The contact shadows it's lit with now: [occlusion] with the critters'
  /// shadows added.
  ui.Image get shadows => _pass.occlusion;

  /// The art as lit now (as painted until the first light, or without the
  /// shader). Occluders cut their pixels from this.
  ui.Image get image => _pass.lit ?? albedo;

  /// How many times the art has been lit (for tests).
  int get relights => _pass.relights;

  /// See [LightPass.devRelightRate].
  static const devRelightRate = LightPass.devRelightRate;

  /// The critters' shadows as last added, or null to add them again.
  List<(ui.Offset, double, bool, int)>? _shadowKeys = const [];

  /// Adds the critters' [casts] to the contact shadows if any moved, then
  /// relights if anything changed. [occluders] cut each shadow where they're
  /// in front of it.
  void relight(
    TerrariumGame game,
    double dt, {
    List<CritterShadow> casts = const [],
    List<OccluderSprite> occluders = const [],
  }) {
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
      ..drawImage(occlusion, ui.Offset.zero, TerrariumGame.crisp)
      // The shadows and cuts are in art pixels.
      ..scale(density.toDouble());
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
    super.onRemove();
  }
}
