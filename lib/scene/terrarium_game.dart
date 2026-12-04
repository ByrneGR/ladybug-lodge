import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'layers/dust_motes.dart';
import 'layers/glass_shine.dart';
import 'layers/light_beams.dart';
import 'layers/sun_glow.dart';
import 'layers/town_glow.dart';
import 'lighting.dart';
import 'map_debug.dart';
import 'occluders.dart';
import 'pixel_fit.dart';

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
  late final LightBeams beams;
  final occluderSprites = <OccluderSprite>[];

  static final crisp = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  ui.Color backgroundColor() => Palette.wood0;

  @override
  Future<void> onLoad() async {
    final art = await images.load(TerrariumArt.artFile);
    final room = await images.load(TerrariumArt.roomFile);
    camera.viewfinder.anchor = Anchor.topLeft;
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
      SpriteComponent(sprite: Sprite(art), paint: crisp, priority: Depth.art),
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
      );
      occluderSprites.add(sprite);
    }
    world.addAll(occluderSprites);

    world.addAll([
      SunGlow(),
      beams = LightBeams(),
      TownGlow(),
      DustMotes(),
      GlassShine(),
    ]);
  }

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

  /// Sideways glide after a flick, in art pixels a second.
  double _glide = 0;

  /// How quickly a glide slows (its speed shrinks by this share a second).
  static const glideFriction = 0.004;

  /// Slides the view by a drag of [dx] logical pixels (a drag to the right
  /// moves the jar right, showing its left side), stopping any glide.
  void dragBy(double dx) {
    _glide = 0;
    final zoom = fit?.zoom ?? 1;
    _setPan(_pan - dx / zoom);
  }

  /// Lets go of a drag moving [velocity] logical pixels a second: the view
  /// glides on and slows to a stop (not with Reduce Motion).
  void releaseDrag(double velocity) {
    final zoom = fit?.zoom ?? 1;
    _glide = reduceMotion ? 0 : -velocity / zoom;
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
    if (_glide != 0) {
      final before = _pan;
      _setPan(_pan + _glide * dt);
      _glide *= math.pow(glideFriction, dt);
      if (_glide.abs() < 2 || _pan == before) _glide = 0;
    }
    super.update(dt);
  }
}
