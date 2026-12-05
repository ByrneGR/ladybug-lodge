import 'dart:async' as async;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../content/content.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/critters.dart';
import '../world/moss_bed.dart';
import '../world/plants.dart';
import '../world/terrarium_map.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'foot_shadows.dart';
import 'glow_and_grade.dart';
import 'layers/birds.dart';
import 'layers/chimney_smoke.dart';
import 'layers/cloud_layer.dart';
import 'layers/dust_motes.dart';
import 'layers/glass_shine.dart';
import 'layers/haze_shimmer.dart';
import 'layers/light_beams.dart';
import 'layers/sun_glow.dart';
import 'layers/town_glow.dart';
import 'lighting.dart';
import 'light_pass.dart';
import 'lit_art.dart';
import 'map_debug.dart';
import 'occluders.dart';
import 'offscreen.dart';
import 'palette_index.dart';
import 'pixel_fit.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';

/// The terrarium scene. World coordinates are art pixels (the background's
/// top-left is 0, 0); the camera scales them up by a whole number of
/// physical pixels ([PixelFit]) so the art stays crisp.
///
/// Layers, back to front ([Depth]): the room, the art, the window's sky
/// (the haze shimmering over the far hills, drifting clouds, birds and
/// chimney smoke), the depth-sorted ground band (hill fronts, rocks, plants
/// and critters), then the light: glow and shade, beams, town lights, dust
/// and the glass.
class TerrariumGame extends FlameGame {
  TerrariumGame({
    this.map = TerrariumMap.sunsetJar,
    TimeOfDay time = TimeOfDay.sunset,
    this.plants = startingPlants,
    this.critters = startingCritters,
    this.random,
    ContentRegistry? content,
  }) : _givenContent = content,
       clock = LightingClock(time);

  final ContentRegistry? _givenContent;

  /// Every kind of plant and critter (`assets/content/`): the one given,
  /// or read from the app's assets at load.
  late final ContentRegistry content;

  final TerrariumMap map;

  /// The plants in the jar, each on its squares of the moss bed
  /// ([TerrariumMap.bed]).
  final List<Plant> plants;

  /// What grows in the jar before there are rules for planting: a grown
  /// mushroom on the middle hill.
  static const startingPlants = [
    Plant('mushroom', cell: (level: 'centerBack', column: 1), stage: 3),
  ];

  /// Where each of [plants] is drawn, in order: on its squares, nestled
  /// toward its neighbors ([Nestling]). Set at load.
  late final List<ui.Offset> plantFeet;

  /// The critters in the jar, each standing on a path node.
  final List<Critter> critters;

  /// Where critters' choices come from (seeded in tests).
  final math.Random? random;

  /// Who lives in the jar before there are rules for raising critters: a
  /// ladybug on the path by the mushroom.
  static const startingCritters = [Critter('ladybug', node: 'middleWest')];
  final LightingClock clock;

  Lighting get lighting => clock.current;

  /// Set from the widget (MediaQuery) before layout.
  double devicePixelRatio = 1;

  /// Reduce Motion: the light holds still, the dust and clouds don't
  /// drift, the haze doesn't shimmer, and no birds fly or smoke rises.
  bool reduceMotion = false;

  /// A debug build in the iOS Simulator, which draws on the Mac's CPU: it
  /// can't keep up with the phone's frame rate, so it would run flat out
  /// (and loud). With this on it draws [devFrameRate] frames a second
  /// instead. Each frame looks the same, the motion is just less smooth.
  /// Never set in a release build or on a phone (`isDebugInIosSimulator`).
  bool get devSimulator => _devSimulator;
  bool _devSimulator = false;
  set devSimulator(bool on) {
    if (on == _devSimulator) return;
    _devSimulator = on;
    if (isLoaded) _applyDevTicker();
  }

  /// Frames a second with [devSimulator].
  static const devFrameRate = 20.0;

  async.Timer? _devTicker;

  PixelFit? fit;
  late final LitArt litArt;

  /// The haze shimmering over the far hills in the window.
  late final HazeShimmer haze;

  /// The clouds drifting in the window's sky.
  late final CloudLayer clouds;

  /// Far birds now and then crossing the window.
  late final BirdLayer birds;

  /// Smoke rising from the town's chimneys.
  late final ChimneySmoke smoke;
  LightBeams? _beams;
  LightBeams get beams => _beams!;

  /// The sunbeams as the light shader sees them now (none before load).
  List<BeamLight> get beamLights => _beams?.lights ?? const [];
  final occluderSprites = <OccluderSprite>[];
  final plantSprites = <PlantSprite>[];
  final soilPatches = <SoilPatchSprite>[];
  final critterSprites = <CritterSprite>[];
  final critterShadows = <CritterShadow>[];

  static final crisp = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  ui.Color backgroundColor() => Palette.wood0;

  @override
  Future<void> onLoad() async {
    content = _givenContent ?? await ContentRegistry.load(rootBundle);
    plantFeet = Nestling.feet(map.bed, [
      for (final p in plants) (cell: p.cell, footprint: content.plant(p.type)),
    ]);
    final art = await images.load(TerrariumArt.artFile);
    final normal = await images.load(TerrariumArt.normalFile);
    final ramps = await images.load(TerrariumArt.rampsFile);
    // The plants' shadows on the ground are drawn into the art's own
    // contact shadows, so the moss under them steps darker on its ramps.
    final occlusion = await withFootShadows(
      await images.load(TerrariumArt.occlusionFile),
      [
        for (var i = 0; i < plants.length; i++)
          (
            content.plant(plants[i].type).shadowAt(plants[i].stage),
            plantFeet[i],
          ),
      ],
    );
    final depth = await images.load(TerrariumArt.depthFile);
    final room = await images.load(TerrariumArt.roomFile);
    final program = _program = await _loadProgram();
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
        index: await PaletteIndex.of(art),
        normal: normal,
        ramps: ramps,
        occlusion: occlusion,
        depth: depth,
        program: program,
      ),
    );
    final sky = await images.load(TerrariumArt.skyFile);
    world.addAll([
      haze = HazeShimmer(haze: await images.load(TerrariumArt.hazeFile)),
      clouds = CloudLayer(
        clouds: await images.load(TerrariumArt.cloudsFile),
        sky: sky,
      ),
      birds = BirdLayer(sky: sky, random: random),
      smoke = ChimneySmoke(random: random),
    ]);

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

    _spriteRamps = await images.load(LightPass.spriteRampsFile);
    // Back to front by foot, so where neighbors on one hill tie in depth,
    // the one in front draws over the other.
    final order = [for (var i = 0; i < plants.length; i++) i]
      ..sort((a, b) => plantFeet[a].dy.compareTo(plantFeet[b].dy));
    for (final i in order) {
      final plant = plants[i];
      final type = content.plant(plant.type);
      final sprite = PlantSprite(
        plant: plant,
        type: type,
        map: map,
        foot: plantFeet[i],
        slot: (await _plantBatch(type)).add(),
      );
      plantSprites.add(sprite);
      soilPatches.add(
        SoilPatchSprite(
          plant: sprite,
          slot: (await _patchBatch(type, plant.stage)).add(),
        ),
      );
    }
    world.addAll(soilPatches);
    world.addAll(plantSprites);

    for (final critter in critters) {
      final type = content.critter(critter.type);
      critterSprites.add(
        CritterSprite(
          critter: critter,
          type: type,
          map: map,
          slot: (await _critterBatch(type)).add(),
          plants: plantFeet,
          random: random,
        ),
      );
    }
    world.addAll(critterSprites);
    // Critters' shadows move with them: they're added to the art's contact
    // shadows as they go ([LitArt.relight]).
    critterShadows.addAll([
      for (final sprite in critterSprites) CritterShadow(critter: sprite),
    ]);
    world.addAll(critterShadows);

    world.addAll([
      SunGlow(),
      _beams = LightBeams(),
      TownGlow(),
      DustMotes(),
      GlassShine(),
    ]);
    _applyDevTicker();
  }

  ui.FragmentProgram? _program;
  late final ui.Image _spriteRamps;

  /// Every kind of sprite's batch ([SpriteBatch]), by kind: everything of
  /// one kind is lit in one pass.
  final batches = <String, SpriteBatch>{};

  Future<SpriteBatch> _batch(
    String key,
    Future<SpriteSheet> Function() sheet,
  ) async => batches[key] ??= SpriteBatch(
    await sheet(),
    ramps: _spriteRamps,
    program: _program,
  );

  /// A plant kind's stages, side by side.
  Future<SpriteBatch> _plantBatch(PlantType type) =>
      _batch('plant:${type.id}', () async {
        final stages = type.stages;
        Future<ui.Image> row(String Function(PlantStage) file) async =>
            _sideBySide([for (final s in stages) await images.load(file(s))]);
        final colors = await row((s) => s.sprite);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await row((s) => s.normal),
          occlusion: await row((s) => s.occlusion),
          haze: await row((s) => s.haze),
          cell: type.size,
          columns: stages.length,
        );
      });

  /// A plant kind's soil patch, with its shadow at [stage] drawn in.
  Future<SpriteBatch> _patchBatch(PlantType type, int stage) =>
      _batch('patch:${type.patch.id}:${type.id}:$stage', () async {
        final patch = type.patch;
        final colors = await images.load(patch.maps.sprite);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await images.load(patch.maps.normal),
          // The plant's shadow falls on its own soil too.
          occlusion: await withFootShadows(
            await images.load(patch.maps.occlusion),
            [(type.shadowAt(stage), patch.foot)],
          ),
          haze: await images.load(patch.maps.haze),
          cell: patch.size,
          columns: 1,
        );
      });

  /// A critter kind's sheets: every pose facing right, then (a row down)
  /// every pose facing left.
  Future<SpriteBatch> _critterBatch(CritterType type) =>
      _batch('critter:${type.id}', () async {
        final right = type.look, left = type.look.facing(Facing.left);
        Future<ui.Image> both(String Function(CritterLook) file) async =>
            _stacked(
              await images.load(file(right)),
              await images.load(file(left)),
            );
        final colors = await both((l) => l.sprite);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await both((l) => l.normal),
          occlusion: await both((l) => l.occlusion),
          haze: await both((l) => l.haze),
          cell: type.size,
          columns: CritterPose.values.length,
        );
      });

  /// [parts] drawn side by side, in one image.
  static ui.Image _sideBySide(List<ui.Image> parts) {
    if (parts.length == 1) return parts.single;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    var x = 0;
    for (final p in parts) {
      canvas.drawImage(p, ui.Offset(x.toDouble(), 0), crisp);
      x += p.width;
    }
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, x, parts.first.height);
    picture.dispose();
    return out;
  }

  /// [top] with [bottom] under it, in one image.
  static ui.Image _stacked(ui.Image top, ui.Image bottom) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawImage(top, ui.Offset.zero, crisp)
      ..drawImage(bottom, ui.Offset(0, top.height.toDouble()), crisp);
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, top.width, top.height + bottom.height);
    picture.dispose();
    return out;
  }

  /// The light shader, or null if it can't load (the art is drawn unlit).
  static Future<ui.FragmentProgram?> _loadProgram() async {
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

  /// The critter a tap at [point] (art pixels) lands on: the front-most
  /// whose [CritterSprite.hitBox] holds it, or null.
  CritterSprite? critterAt(ui.Offset point) {
    final zoom = fit?.zoom ?? 1;
    CritterSprite? best;
    for (final c in critterSprites) {
      if (!c.hitBox(zoom: zoom).contains(point)) continue;
      if (best == null || c.footY > best.footY) best = c;
    }
    return best;
  }

  /// A tap at [screenPoint] (logical pixels on the game's widget): a
  /// critter there turns to it, hops and beams. Returns whether one did.
  bool tapAt(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return false;
    return critterAt(f.toArt(screenPoint))?.tap(f.toArt(screenPoint)) ?? false;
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

  /// Whether the game is stepped by the [devSimulator] ticker.
  bool get devTicking => _devTicker != null;

  /// With [devSimulator], stops Flame's own loop (one frame per screen
  /// refresh) and steps the game [devFrameRate] times a second instead;
  /// without, gives the loop back.
  void _applyDevTicker() {
    if (!devSimulator) {
      if (_devTicker == null) return;
      _devTicker!.cancel();
      _devTicker = null;
      resumeEngine();
      return;
    }
    if (_devTicker != null) return;
    pauseEngine();
    final since = Stopwatch()..start();
    _devTicker = async.Timer.periodic(
      Duration(microseconds: 1000000 ~/ devFrameRate),
      (_) {
        final dt = since.elapsedMicroseconds / 1e6;
        since.reset();
        // Timers stop while the app is in the background: no catching up.
        stepEngine(stepTime: math.min(dt, 0.25));
      },
    );
  }

  @override
  void onRemove() {
    _devTicker?.cancel();
    _devTicker = null;
    super.onRemove();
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
    relight(dt);
  }

  /// Lights what changed, once everything has moved: the art (with the
  /// critters' shadows), then each kind of sprite.
  void relight(double dt) {
    if (!isLoaded) return;
    litArt.relight(this, dt, casts: critterShadows, occluders: occluderSprites);
    for (final batch in batches.values) {
      batch.relight(this);
    }
  }
}
