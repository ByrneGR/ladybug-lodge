import 'dart:async' as async;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/critters.dart';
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
import 'pixel_fit.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';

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
  }) : clock = LightingClock(time);

  final TerrariumMap map;

  /// The plants in the jar, each on its planting spot.
  final List<Plant> plants;

  /// What grows in the jar before there are rules for planting: the
  /// mushroom cluster in the middle.
  static const startingPlants = [
    Plant(PlantType.mushroomCluster, spot: 'center'),
  ];

  /// The critters in the jar, each standing on a path node.
  final List<Critter> critters;

  /// Where critters' choices come from (seeded in tests).
  final math.Random? random;

  /// Who lives in the jar before there are rules for raising critters: a
  /// ladybug on the path by the mushroom.
  static const startingCritters = [
    Critter(CritterType.ladybug, node: 'middleWest'),
  ];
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
    final art = await images.load(TerrariumArt.artFile);
    final normal = await images.load(TerrariumArt.normalFile);
    final ramps = await images.load(TerrariumArt.rampsFile);
    // The plants' shadows on the ground are drawn into the art's own
    // contact shadows, so the moss under them steps darker on its ramps.
    final occlusion = await withFootShadows(
      await images.load(TerrariumArt.occlusionFile),
      [
        for (final plant in plants)
          (plant.type.shadow, map.spot(plant.spot).at),
      ],
    );
    final depth = await images.load(TerrariumArt.depthFile);
    final room = await images.load(TerrariumArt.roomFile);
    final program = await _program();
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

    final spriteRamps = await images.load(LightPass.spriteRampsFile);
    for (final plant in plants) {
      final sprite = PlantSprite(
        plant: plant,
        map: map,
        albedo: await images.load(plant.current.sprite),
        normal: await images.load(plant.current.normal),
        occlusion: await images.load(plant.current.occlusion),
        haze: await images.load(plant.current.haze),
        ramps: spriteRamps,
        program: program,
      );
      plantSprites.add(sprite);
      final patch = plant.type.patch;
      soilPatches.add(
        SoilPatchSprite(
          plant: sprite,
          albedo: await images.load(patch.maps.sprite),
          normal: await images.load(patch.maps.normal),
          // The plant's shadow falls on its own soil too.
          occlusion: await withFootShadows(
            await images.load(patch.maps.occlusion),
            [(plant.type.shadow, patch.foot)],
          ),
          haze: await images.load(patch.maps.haze),
          ramps: spriteRamps,
          program: program,
        ),
      );
    }
    world.addAll(soilPatches);
    world.addAll(plantSprites);

    for (final critter in critters) {
      critterSprites.add(
        CritterSprite(
          critter: critter,
          map: map,
          sheets: {
            for (final facing in Facing.values)
              facing: await _sheets(critter.type.look.facing(facing)),
          },
          ramps: spriteRamps,
          program: program,
          random: random,
        ),
      );
    }
    world.addAll(critterSprites);
    // Critters' shadows move with them, so they're lit patches of the art
    // of their own rather than drawn into its contact shadows.
    critterShadows.addAll([
      for (final sprite in critterSprites)
        CritterShadow(critter: sprite, art: litArt, program: program),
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

  /// The light shader, or null if it can't load (the art is drawn unlit).
  Future<CritterSheets> _sheets(CritterLook look) async => (
    albedo: await images.load(look.sprite),
    normal: await images.load(look.normal),
    occlusion: await images.load(look.occlusion),
    haze: await images.load(look.haze),
  );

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
  }
}
