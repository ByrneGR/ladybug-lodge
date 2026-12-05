import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'glow_and_grade.dart';
import 'layers/dust_motes.dart';
import 'layers/glass_shine.dart';
import 'layers/light_beams.dart';
import 'layers/sun_glow.dart';
import 'layers/town_glow.dart';
import 'lighting.dart';
import 'lit_art.dart';
import 'map_debug.dart';
import 'occluders.dart';
import 'pixel_fit.dart';
import 'scene_light.dart';

/// The terrarium scene. World coordinates are art pixels (the background's
/// top-left is 0, 0); the camera scales them up by a whole number of
/// physical pixels ([PixelFit]) so the art stays crisp.
///
/// Layers, back to front ([Depth]): the room, the art, the depth-sorted
/// ground band (hill fronts and rocks now; plants and critters later), then
/// the light: glow and shade, beams, town lights, dust and the glass.
class TerrariumGame extends FlameGame {
  TerrariumGame({
    this.map = TerrariumMap.sunsetJar,
    TimeOfDay time = TimeOfDay.sunset,
  }) : clock = LightingClock(time);

  final TerrariumMap map;
  final LightingClock clock;

  Lighting get lighting => clock.current;

  /// Set from the widget (MediaQuery) before layout.
  double devicePixelRatio = 1;

  /// Reduce Motion: the light holds still and the dust doesn't drift.
  bool reduceMotion = false;

  PixelFit? fit;
  late final LitArt litArt;
  LightBeams? _beams;
  LightBeams get beams => _beams!;

  /// The sunbeams as the light shader sees them now (none before load).
  List<BeamLight> get beamLights => _beams?.lights ?? const [];
  final occluderSprites = <OccluderSprite>[];

  static final crisp = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  ui.Color backgroundColor() => Palette.wood0;

  @override
  Future<void> onLoad() async {
    final art = await images.load(TerrariumArt.artFile);
    final normal = await images.load(TerrariumArt.normalFile);
    final ramps = await images.load(TerrariumArt.rampsFile);
    final occlusion = await images.load(TerrariumArt.occlusionFile);
    final depth = await images.load(TerrariumArt.depthFile);
    final room = await images.load(TerrariumArt.roomFile);
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.postProcess = GlowAndGrade(this);
    _applyFit();

    world.add(
      SpriteComponent(
        sprite: Sprite(room),
        position: Vector2(
          TerrariumArt.roomOrigin.dx,
          TerrariumArt.roomOrigin.dy,
        ),
        paint: crisp,
        priority: Depth.room,
      ),
    );
    world.add(
      litArt = LitArt(
        albedo: art,
        normal: normal,
        ramps: ramps,
        occlusion: occlusion,
        depth: depth,
        program: await _program(),
      ),
    );

    final rgba = (await art.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
    for (final o in map.occluders) {
      final cut = OccluderCut.of(
        o,
        rgba,
        art.width,
        art.height,
        mossOnly: !o.id.endsWith('Rock'),
      );
      final sprite = OccluderSprite(
        o,
        await cut.toImage(),
        position: Vector2(cut.left.toDouble(), cut.top.toDouble()),
        source: () => litArt.image,
      );
      occluderSprites.add(sprite);
    }
    world.addAll(occluderSprites);

    world.addAll([
      SunGlow(),
      _beams = LightBeams(),
      TownGlow(),
      DustMotes(),
      GlassShine(),
    ]);
  }

  /// The light shader, or null if it can't load (the art is drawn unlit).
  static Future<ui.FragmentProgram?> _program() async {
    try {
      return await ui.FragmentProgram.fromAsset(shaderAsset);
    } on Object {
      return null;
    }
  }

  static const shaderAsset = 'shaders/light.frag';

  bool _showMap = false;
  MapDebug? _mapDebug;
  DepthProbe? _probe;

  bool get showMap => _showMap;

  /// Debug: shows the paths, planting spots and hill fronts, with a probe
  /// walking the paths.
  set showMap(bool show) {
    if (show == _showMap) return;
    _showMap = show;
    if (show) {
      world.addAll([_mapDebug = MapDebug(), _probe = DepthProbe()]);
    } else {
      _mapDebug?.removeFromParent();
      _probe?.removeFromParent();
      _mapDebug = _probe = null;
    }
  }

  /// Updates the screen's pixel density, refitting if it changed.
  void setDevicePixelRatio(double ratio) {
    if (ratio == devicePixelRatio) return;
    devicePixelRatio = ratio;
    _applyFit();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _applyFit();
  }

  /// How far the view is slid sideways, in art pixels (positive looks
  /// right). Kept within the fit's limits.
  double get pan => fit?.pan ?? _pan;
  double _pan = 0;

  /// Whether the view is easing back to the middle after a drag.
  bool _returning = false;

  /// How quickly the view eases back to the middle (the gap shrinks to
  /// about a third every 1 / [returnRate] seconds).
  static const returnRate = 5.0;

  /// Slides the view by a drag of [dx] logical pixels (a drag to the right
  /// moves the jar right, showing its left side).
  void dragBy(double dx) {
    _returning = false;
    final zoom = fit?.zoom ?? 1;
    _setPan(_pan - dx / zoom);
  }

  /// Lets go of a drag: the view eases back to the middle, so the jar rests
  /// centered (with Reduce Motion it's back at once).
  void releaseDrag() {
    if (reduceMotion) {
      _setPan(0);
    } else {
      _returning = true;
    }
  }

  void _setPan(double value) {
    final (min, max) = fit?.panLimits ?? (0.0, 0.0);
    _pan = value.clamp(min, max);
    _applyFit();
  }

  void _applyFit() {
    if (!hasLayout) return;
    final f = fit = PixelFit.of(
      ui.Size(size.x, size.y),
      devicePixelRatio,
      pan: _pan,
    );
    _pan = _pan.clamp(f.panLimits.$1, f.panLimits.$2);
    camera.viewfinder.zoom = f.zoom;
    camera.viewfinder.position = Vector2(
      f.cameraTopLeft.dx,
      f.cameraTopLeft.dy,
    );
  }

  @override
  void update(double dt) {
    clock.update(dt);
    if (_returning) {
      final next = _pan * math.exp(-returnRate * dt);
      final scale = fit?.scale ?? 1;
      _setPan(next.abs() * scale < 0.5 ? 0 : next);
      if (_pan == 0) _returning = false;
    }
    super.update(dt);
  }
}
