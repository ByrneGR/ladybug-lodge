import 'dart:ui' as ui;

import 'package:flame/components.dart';

import 'depth.dart';
import 'ground_mark.dart';
import 'light_pass.dart';
import 'occluders.dart';
import 'offscreen.dart';
import 'terrarium_game.dart';

/// The jar's art, lit by the scene's lights through its normal map
/// (`shaders/light.frag`, `SceneLight`), with its contact shadows from the
/// occlusion map and the haze over the far hills from the depth map.
///
/// The light is worked out at the art's own size into [image] by a
/// [LightPass], one shader fragment per pixel of the art, and that image
/// is drawn crisp at art size, so the
/// light stays on the pixel grid. It's relit ([relight], after
/// everything has moved each frame) only when the light, the sunbeams or a
/// mark on the ground change (with Reduce Motion the beams hold still, so a
/// still jar is lit once). Marks on the ground ([GroundMark]: critters'
/// shadows, the debris's shadows, the rake's furrows) are added to its
/// contact shadows ([shadows]), with the hills in front of each cut out of
/// it. Without the shader (it failed to load) the art is drawn as
/// painted.
class LitArt extends Component {
  LitArt({
    required this.albedo,
    required ui.Image index,
    required ui.Image normal,
    required this.ramps,
    required ui.Image occlusion,
    required this.depth,
    this.program,
  }) : _occlusion = occlusion,
       _index = index,
       _normal = normal,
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

  /// The same as palette indices ([PaletteIndex]), as the shader reads it,
  /// with the Terrain tool's ground laid on (`TerrainGround`). Set anew
  /// when a patch changes; whoever sets it owns the old one.
  ui.Image get index => _index;
  ui.Image _index;
  set index(ui.Image image) {
    _index = image;
    _pass.albedo = image;
  }

  /// Its normal map (`art/pipeline/build_planter.py`), with the ground
  /// laid on as [index] is.
  ui.Image get normal => _normal;
  ui.Image _normal;
  set normal(ui.Image image) {
    _normal = image;
    _pass.normal = image;
  }

  /// The palette's light ramps (`light_ramps.png`).
  final ui.Image ramps;

  /// Its contact shadows and ambient occlusion (`build_planter.py`), with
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
  /// (`build_planter.py`).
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
  /// shader). Occluders cut their pixels from this.
  ui.Image get image => _pass.lit ?? albedo;

  /// The palette index image it's lit from.
  ui.Image get litFrom => _pass.albedo;

  /// How many times the art has been lit (for tests).
  int get relights => _pass.relights;

  /// See [LightPass.devRelightRate].
  static const devRelightRate = LightPass.devRelightRate;

  /// The marks on the ground as last added, or null to add them again.
  List<Object>? _shadowKeys = const [];

  /// Adds the [casts] to the contact shadows if any changed, then relights
  /// if anything changed.
  /// [occluders] cut each mark where they're in front of it.
  void relight(
    TerrariumGame game,
    double dt, {
    List<GroundMark> casts = const [],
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
    List<GroundMark> casts,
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

  static bool _sameKeys(List<Object> a, List<Object> b) {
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
