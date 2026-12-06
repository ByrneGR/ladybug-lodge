import 'dart:async' as async;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../content/content.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/critters.dart';
import '../world/garden.dart';
import '../world/moss_bed.dart';
import '../world/nursery.dart';
import '../world/plants.dart';
import '../world/soil_drape.dart';
import '../world/terrarium_map.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'hunger_bubble.dart';
import 'nectar_treat.dart';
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
import 'planting_guide.dart';
import 'pixel_fit.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'watering.dart';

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
    List<Plant>? plants,
    List<Critter> critters = startingCritters,
    Nursery? nursery,
    this.random,
    ContentRegistry? content,
    this.now = DateTime.now,
    this.onGardenChanged,
    this.onNurseryChanged,
    this.lookAs = const {},
  }) : _givenPlants = plants,
       _givenCritters = critters,
       _givenNursery = nursery,
       _givenContent = content,
       clock = LightingClock(time);

  final ContentRegistry? _givenContent;

  /// Debug: critter kinds drawn as other kinds, by id (the first ladybug
  /// as the fresh one, `ladybug_fresh`, to compare them in the jar). Each
  /// is shown as the other kind's grown stage, with its poses; it's raised
  /// as its own kind, so the nursery is fed and saved as before, but it
  /// doesn't change shape when it grows.
  final Map<String, String> lookAs;

  /// The fresh ladybug, drawn in place of the first one by the debug
  /// compare button ([lookAs]).
  static const freshLadybug = {'ladybug': 'ladybug_fresh'};

  /// Every kind of plant and critter (`assets/content/`): the one given,
  /// or read from the app's assets at load.
  late final ContentRegistry content;

  final TerrariumMap map;

  /// The plants the jar was given (the saved garden), or null for a first
  /// jar ([Garden.starting]).
  final List<Plant>? _givenPlants;

  /// The plants in the jar now, each on its plot of the moss bed
  /// ([TerrariumMap.bed]) at the stage it's grown to: the garden it was
  /// given, settled onto the bed at load ([Garden.settled]; a first jar, or
  /// a garden none of whose plants fit, is [Garden.starting]). Empty
  /// before load.
  List<Plant> get plants => [for (final s in plantSprites) s.plant];

  /// The wall clock, for the plants' growth (tests move it on).
  final DateTime Function() now;

  /// Called with the garden whenever it changes: once it's settled at load
  /// (so a first jar's planting time is kept), and when a plant grows.
  final void Function(Garden garden)? onGardenChanged;

  /// Debug: how far the jar's clock has been moved ahead ([skipAhead]).
  Duration get skipped => _skipped;
  Duration _skipped = Duration.zero;

  /// The time the plants grow by: [now], plus any time [skipped].
  DateTime get gardenTime => now().add(_skipped);

  /// Debug: moves the jar's clock on by [by] (an hour a tap of the clock
  /// button), and grows the plants to it.
  Future<void> skipAhead(Duration by) {
    _skipped += by;
    return grow();
  }

  /// How often the open jar checks whether its plants have grown.
  static const growCheckEvery = 5.0;
  double _sinceGrowCheck = 0;

  /// The open jar's last check on its plants ([grow]): done once any
  /// growth's shadows are redrawn.
  Future<void> growing = Future.value();

  /// Where each of [plants] stands, in order: its plot's foot. Set at load,
  /// and anew when something's planted.
  List<ui.Offset> plantFeet = const [];

  /// The critters in the jar, each standing on a path node: the nursery's
  /// (the first on [startingCritters]' node, any more on the map's other
  /// nodes in turn) if the jar was given one,
  /// else the ones it was given. Set at load.
  List<Critter> get critters => _critters ?? _givenCritters;
  List<Critter>? _critters;
  final List<Critter> _givenCritters;

  /// The critters being raised (the saved nursery), or null for a jar with
  /// no raising (the stress test's, most tests'): its critters are then
  /// the ones given, with no belly.
  final Nursery? _givenNursery;

  /// Each of [critterSprites]' nursling (its belly and growth), in order;
  /// null for a critter that isn't being raised.
  List<Nursling?> get nurslings => List.unmodifiable(_nurslings);
  final _nurslings = <Nursling?>[];

  /// Called with the nursery whenever it changes: once at load, when a
  /// critter is fed, and when one grows.
  final void Function(Nursery nursery)? onNurseryChanged;

  /// The nursery now, or null if the jar has none.
  Nursery? get nursery =>
      _givenNursery == null ? null : Nursery([for (final n in _nurslings) ?n]);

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
  final hungerBubbles = <HungerBubble>[];

  static final crisp = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  ui.Color backgroundColor() => Palette.wood0;

  @override
  Future<void> onLoad() async {
    content = _givenContent ?? await ContentRegistry.load(rootBundle);
    final opened = gardenTime;
    final garden = _settle(opened);
    final plants = [
      for (final p in garden.plants)
        p.copyWith(stage: p.stageAt(content.plant(p.type), opened)),
    ];
    plantFeet = [for (final p in plants) map.bed.footOf(p.plot)];
    final art = await images.load(TerrariumArt.artFile);
    final density = artDensity = TerrariumArt.densityOf(art.width);
    final normal = await images.load(TerrariumArt.normalFile);
    _normalWidth = normal.width;
    _normal = await rgbaOf(normal);
    final ramps = await images.load(TerrariumArt.rampsFile);
    // The plants' shadows on the ground are drawn into the art's own
    // contact shadows, so the moss under them steps darker on its ramps.
    final ground = await images.load(TerrariumArt.occlusionFile);
    _groundWidth = ground.width;
    _ground = await rgbaOf(ground);
    final occlusion = await footShadowsOver(_ground, _groundWidth, [
      for (var i = 0; i < plants.length; i++)
        (content.plant(plants[i].type).shadowAt(plants[i].stage), plantFeet[i]),
    ], density: density);
    final depth = await images.load(TerrariumArt.depthFile);
    for (final map in [normal, ground, depth]) {
      if (map.width != art.width || map.height != art.height) {
        throw StateError('the art\'s maps must be its own size');
      }
    }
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
        density: density,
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
        density: density,
      );
      final sprite = OccluderSprite(
        o,
        await cut.toImage(),
        position: Vector2(cut.left.toDouble(), cut.top.toDouble()),
        source: () => litArt.image,
        density: density,
      );
      occluderSprites.add(sprite);
    }
    world.addAll(occluderSprites);

    _spriteRamps = await images.load(LightPass.spriteRampsFile);
    // Back to front by foot, so where neighbors on one hill tie in depth,
    // the one in front draws over the other.
    for (var i = 0; i < plants.length; i++) {
      final plant = plants[i];
      final type = content.plant(plant.type);
      final sprite = PlantSprite(
        plant: plant,
        type: type,
        map: map,
        foot: plantFeet[i],
        slot: (await _plantBatch(type)).add(),
        bitten: plant.bittenAt(type, opened),
      );
      plantSprites.add(sprite);
      final patch = SoilPatchSprite(
        plant: sprite,
        slot: (await _patchBatch(type)).add(),
      );
      soilPatches.add(patch);
      await _drape(patch);
    }
    final order = [for (var i = 0; i < plants.length; i++) i]
      ..sort((a, b) => plantFeet[a].dy.compareTo(plantFeet[b].dy));
    world.addAll([for (final i in order) soilPatches[i]]);
    world.addAll([for (final i in order) plantSprites[i]]);
    dampen(opened);
    onGardenChanged?.call(Garden(this.plants));

    if (_givenNursery case final given?) {
      final settled = given.settled(
        (id) => content.critters.where((c) => c.id == id).firstOrNull,
      );
      // The first on the starting node, any more on the map's other nodes.
      final first = startingCritters.map((c) => c.node).toList();
      final nodes = [
        ...first,
        for (final n in map.restNodes)
          if (!first.contains(n.id)) n.id,
      ];
      final raised = [
        for (final n in settled.critters)
          n.checked(opened).grownIn(content.critter(n.kind)),
      ];
      _critters = [
        for (final (i, n) in raised.indexed)
          Critter(
            n.kind,
            node: nodes[i % nodes.length],
            stage: content.critter(n.kind).stages[n.stage].name,
          ),
      ];
      _nurslings.addAll(raised);
    } else {
      _nurslings.addAll([for (final _ in critters) null]);
    }
    for (final raised in critters) {
      final shown = lookAs[raised.type];
      final critter = shown == null
          ? raised
          : Critter(shown, node: raised.node);
      final type = content.critter(critter.type);
      critterSprites.add(
        CritterSprite(
          critter: critter,
          type: type,
          map: map,
          slot: (await _critterBatch(critter.stageOf(type))).add(),
          plants: plantFeet,
          random: random,
        ),
      );
    }
    // They know each other, to keep their distance and glance at each
    // other.
    final wanders = [for (final c in critterSprites) c.wander];
    for (final w in wanders) {
      w.others = wanders;
    }
    world.addAll(critterSprites);
    // Critters' shadows move with them: they're added to the art's contact
    // shadows as they go ([LitArt.relight]).
    critterShadows.addAll([
      for (final sprite in critterSprites) CritterShadow(critter: sprite),
    ]);
    world.addAll(critterShadows);
    hungerBubbles.addAll([
      for (final (i, sprite) in critterSprites.indexed)
        if (_nurslings[i] != null) HungerBubble(critter: sprite),
    ]);
    world.addAll(hungerBubbles);
    world.addAll([
      for (final (i, sprite) in critterSprites.indexed)
        if (_nurslings[i] != null) NectarTreat(critter: sprite),
    ]);
    if (nursery case final n?) onNurseryChanged?.call(n);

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

  /// A plant kind's looks (its stages, then grown and bitten:
  /// [PlantType.looks]), side by side, a row for each color it comes in
  /// ([PlantType.cellOf]): each row past the first is the painted row
  /// with that color's tones swapped in ([recolored]). The maps are the
  /// same for every color.
  Future<SpriteBatch> _plantBatch(PlantType type) =>
      _batch('plant:${type.id}', () async {
        final stages = type.looks;
        final rows = type.colors.length;
        Future<ui.Image> row(String Function(PlantStage) file) async =>
            _sideBySide([for (final s in stages) await images.load(file(s))]);
        Future<ui.Image> each(String Function(PlantStage) file) async {
          final one = await row(file);
          return _rows(List.filled(rows, one));
        }

        final painted = await row((s) => s.sprite);
        final rgba = await _rgba(painted);
        // In art pixels: the sheet is [PlantType.density] to one.
        final d = type.density.toDouble();
        ui.Rect art(ui.Rect r) =>
            ui.Rect.fromLTRB(r.left / d, r.top / d, r.right / d, r.bottom / d);
        _stageBounds[type.id] = [
          for (var i = 0; i < stages.length; i++)
            art(
              _opaqueBounds(
                rgba,
                painted.width,
                ui.Offset(i * type.cell.width, 0) & type.cell,
              ),
            ),
        ];
        final colors = _rows([
          painted,
          for (final c in type.colors.skip(1))
            await PaletteIndex.fromPixels(
              recolored(rgba, c.swaps),
              painted.width,
              painted.height,
            ),
        ]);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await each((s) => s.normal),
          occlusion: await each((s) => s.occlusion),
          haze: await each((s) => s.haze),
          cell: type.cell,
          density: type.density,
          columns: stages.length,
        );
      });

  /// Where each stage of a kind of plant has painted pixels on its canvas,
  /// by kind ([PlantSprite.hitBox]).
  final _stageBounds = <String, List<ui.Rect>>{};

  /// [rgba] with each color in [swaps] (0xRRGGBB to 0xRRGGBB) swapped for
  /// its own; clear pixels and other colors as they are.
  static Uint8List recolored(Uint8List rgba, Map<int, int> swaps) {
    final out = Uint8List.fromList(rgba);
    for (var i = 0; i < out.length; i += 4) {
      if (out[i + 3] == 0) continue;
      final to = swaps[(out[i] << 16) | (out[i + 1] << 8) | out[i + 2]];
      if (to == null) continue;
      out[i] = (to >> 16) & 0xFF;
      out[i + 1] = (to >> 8) & 0xFF;
      out[i + 2] = to & 0xFF;
    }
    return out;
  }

  static Future<Uint8List> _rgba(ui.Image image) async =>
      (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
          .asUint8List();

  /// The smallest rect inside [area] holding every opaque pixel of [rgba]
  /// ([width] wide), relative to [area]'s top-left; empty if none.
  static ui.Rect _opaqueBounds(Uint8List rgba, int width, ui.Rect area) {
    var l = 1 << 30, t = 1 << 30, r = -1, b = -1;
    for (var y = area.top.toInt(); y < area.bottom; y++) {
      for (var x = area.left.toInt(); x < area.right; x++) {
        if (rgba[(y * width + x) * 4 + 3] == 0) continue;
        l = math.min(l, x);
        t = math.min(t, y);
        r = math.max(r, x + 1);
        b = math.max(b, y + 1);
      }
    }
    if (r < 0) return ui.Rect.zero;
    return ui.Rect.fromLTRB(
      l - area.left,
      t - area.top,
      r - area.left,
      b - area.top,
    );
  }

  /// A plant kind's soil patch, a cell per stage of the plant, side by
  /// side, each with the plant's shadow at that stage drawn in; then a row
  /// of the same wet ([SoilPatch.wet] drawn in too).
  Future<SpriteBatch> _patchBatch(PlantType type) =>
      _batch('patch:${type.patch.id}:${type.id}', () async {
        final patch = type.patch;
        final stages = type.stages.length;
        Future<ui.Image> row(String file) async {
          final image = await images.load(file);
          final one = _sideBySide([for (var i = 0; i < stages; i++) image]);
          return _rows([one, one]);
        }

        final colors = await row(patch.maps.sprite);
        final occlusion = await images.load(patch.maps.occlusion);
        // Its maps are [SoilPatch.density] pixels to an art pixel, and so
        // are the shadows drawn into them.
        final d = patch.density.toDouble();
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await row(patch.maps.normal),
          // The plant's shadow falls on its own soil too, and wet soil is
          // darker.
          occlusion: _rows([
            for (final wet in [false, true])
              _sideBySide([
                for (var i = 0; i < stages; i++)
                  await withFootShadows(occlusion, [
                    (type.shadowAt(i).scaled(d), patch.foot * d),
                    if (wet) (SoilPatch.wet.scaled(d), patch.foot * d),
                  ]),
              ]),
          ]),
          haze: await row(patch.maps.haze),
          cell: patch.cell,
          density: patch.density,
          columns: stages,
        );
      });

  /// The garden as given (or a first jar's), settled onto the bed: a
  /// garden none of whose plants fit starts over as a first jar's.
  Garden _settle(DateTime opened) {
    PlantType? kindOf(String id) =>
        content.plants.where((p) => p.id == id).firstOrNull;
    final given = _givenPlants;
    if (given != null) {
      final settled = Garden(given).settled(map.bed, kindOf);
      if (settled.plants.isNotEmpty || given.isEmpty) return settled;
    }
    return Garden.starting(opened).settled(map.bed, kindOf);
  }

  /// How many of the art's own pixels make an art pixel each way
  /// ([TerrariumArt.densityOf]): its maps are the same size as it.
  late final int artDensity;

  /// The art's normal map (raw RGBA, [_normalWidth] wide), for how the
  /// ground under each soil patch slopes.
  late final Uint8List _normal;
  late final int _normalWidth;

  /// Each soil patch kind's opaque pixels, by id.
  final _patchShapes = <String, List<bool>>{};

  /// How much the ground at art pixel ([x], [y]) faces the viewer (-1
  /// facing up to 1 facing out), from the normal map, averaged over a few
  /// pixels around it so the moss's painted texture doesn't count.
  double groundFacing(int x, int y) {
    final height = _normal.length ~/ (4 * _normalWidth);
    final d = artDensity;
    var sum = 0.0, n = 0;
    // Five art pixels across and three down, in the map's own pixels.
    for (var dy = -d; dy < 2 * d; dy++) {
      for (var dx = -2 * d; dx < 3 * d; dx++) {
        final px = (x * d + dx).clamp(0, _normalWidth - 1);
        final py = (y * d + dy).clamp(0, height - 1);
        sum += (_normal[(py * _normalWidth + px) * 4 + 1] - 128) / 127;
        n++;
      }
    }
    return sum / n;
  }

  /// Lays a soil patch on the ground where it is now ([SoilDrape]): on a
  /// hill, ragged and following its slope; on the open floor, as painted.
  Future<void> _drape(SoilPatchSprite patch) async {
    if (!patch.plant.onHill) {
      patch.drape = null;
      return;
    }
    final soil = patch.plant.type.patch;
    final shape = _patchShapes[soil.id] ??= await () async {
      final px = await rgbaOf(await images.load(soil.maps.sprite));
      return [for (var i = 3; i < px.length; i += 4) px[i] > 0];
    }();
    final left = patch.x.round(), top = patch.y.round();
    final d = soil.density;
    patch.drape = SoilDrape.of(
      width: soil.cell.width.toInt(),
      height: soil.cell.height.toInt(),
      opaque: shape,
      footRow: (soil.foot.dy * d).floor(),
      facing: (x, y) => groundFacing(left + x ~/ d, top + y ~/ d),
      seed: patch.drapeSeed,
      step: d,
    );
  }

  /// The art's occlusion map as painted (raw RGBA, [_groundWidth] wide):
  /// the plants' shadows are drawn over a copy of it.
  late final Uint8List _ground;
  late final int _groundWidth;

  /// Bumped each time the ground's shadows are redrawn, so an older redraw
  /// that finishes late is dropped.
  int _groundDraws = 0;

  /// Redraws the plants' shadows on the ground (at their stages now) into
  /// the art's contact shadows. Only when a plant grows, never per frame.
  Future<void> _redrawGround() async {
    final draw = ++_groundDraws;
    final image = await footShadowsOver(_ground, _groundWidth, [
      for (var i = 0; i < plantSprites.length; i++)
        (plantSprites[i].type.shadowAt(plantSprites[i].stage), plantFeet[i]),
    ], density: artDensity);
    if (draw != _groundDraws || !litArt.isMounted) {
      image.dispose();
      return;
    }
    final old = litArt.occlusion;
    litArt.occlusion = image;
    old.dispose();
  }

  /// Grows each plant to its stage at [gardenTime] (never back: a plant
  /// only ever grows). One that grows shows its new stage and pops (not
  /// with Reduce Motion), critters near it turn to look
  /// (`Wander.notice`), its shadow on the ground and its soil patch
  /// follow, and the garden is saved ([onGardenChanged]). One whose wet
  /// soil has grown a bite back shows it, with a pop (`Plant.bittenAt`).
  /// Done when the shadows are redrawn.
  Future<void> grow() async {
    if (!isLoaded) return;
    final at = gardenTime;
    dampen(at);
    var grew = false;
    for (var i = 0; i < plantSprites.length; i++) {
      final sprite = plantSprites[i];
      final next = sprite.plant.stageAt(sprite.type, at);
      if (sprite.growTo(next, animate: !reduceMotion)) {
        soilPatches[i].follow();
        grew = true;
        // Critters close by turn to look.
        for (final c in critterSprites) {
          c.wander.notice(plantFeet[i]);
        }
      }
      sprite.showBites(
        sprite.plant.bittenAt(sprite.type, at),
        animate: !reduceMotion,
      );
    }
    if (grew) onGardenChanged?.call(Garden(plants));
    // After the plants, which grow on this frame.
    await _growCritters(at);
    if (grew) await _redrawGround();
  }

  /// Brings each nursling up to [at] ([Nursling.checked]); one fed long
  /// enough grows into its next stage ([CritterSprite.growTo]) once it's
  /// on the ground and not busy ([CritterSprite.canGrow]), and critters
  /// near it turn to look. Saves the nursery if anything grew.
  Future<void> _growCritters(DateTime at) async {
    var grew = false;
    for (var i = 0; i < _nurslings.length; i++) {
      final n = _nurslings[i];
      if (n == null) continue;
      final sprite = critterSprites[i];
      final checked = n.checked(at);
      final stage = checked.stageIn(sprite.type);
      _nurslings[i] = checked;
      if (stage <= n.stage || !sprite.canGrow) continue;
      final next = sprite.type.stages[stage];
      final slot = (await _critterBatch(next)).add();
      sprite.growTo(next, slot, animate: !reduceMotion);
      _nurslings[i] = checked.grownIn(sprite.type);
      grew = true;
      for (final c in critterSprites) {
        if (!identical(c, sprite)) c.wander.notice(sprite.at);
      }
    }
    if (grew) onNurseryChanged?.call(nursery!);
  }

  /// Whether [critter] can eat now: it's being raised, its belly isn't
  /// full ([Nursling.full]), and it's on the ground.
  bool canEat(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    final n = _nurslings[i];
    if (n == null || n.full(gardenTime)) return false;
    return !critter.wander.flying && critter.wander.fluttering == null;
  }

  /// Whether [critter] is being raised and its belly is empty.
  bool isHungry(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    return _nurslings[i]?.hungry(gardenTime) ?? false;
  }

  /// Whether [critter] is being raised and too full for more.
  bool isFull(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    return _nurslings[i]?.full(gardenTime) ?? false;
  }

  /// Whether anyone being raised has room for nectar ([Nursling.full]),
  /// in the air or not.
  bool get anyoneHasRoom {
    final t = gardenTime;
    return _nurslings.any((n) => n != null && !n.full(t));
  }

  /// Feeds [critter] nectar, if it [canEat]: its belly fills, it sips and
  /// beams ([Wander.eat]), and the nursery is saved. Returns whether it
  /// ate.
  bool feed(CritterSprite critter) {
    if (!canEat(critter)) return false;
    final i = critterSprites.indexOf(critter);
    _nurslings[i] = _nurslings[i]!.fed(gardenTime);
    critter.wander
      ..hold = false
      ..eat();
    onNurseryChanged?.call(nursery!);
    return true;
  }

  /// Whether the jar is feeding ([startFeeding]): every critter that
  /// [canEat] glows ([CritterSprite.glowing]) and holds still, hoping, until fed.
  bool get feeding => _feeding;
  bool _feeding = false;

  /// Starts feeding, if anyone has room for nectar. Returns whether it
  /// started.
  bool startFeeding() {
    if (!isLoaded || !anyoneHasRoom) return false;
    _feeding = true;
    _updateFeeding();
    return true;
  }

  /// Stops feeding: the glows go, and everyone carries on.
  void stopFeeding() {
    _feeding = false;
    _updateFeeding();
  }

  /// Keeps the glows and holds in step with who [canEat] (one that lands
  /// mid-feeding starts glowing then); feeding stops by itself once
  /// nobody has room left.
  void _updateFeeding() {
    if (_feeding && !anyoneHasRoom) _feeding = false;
    for (final c in critterSprites) {
      final want = _feeding && canEat(c);
      c.wander.hold = want;
      c.glowing = want;
    }
  }

  /// A tap at [screenPoint] while feeding ([feedTapAt]).
  FeedTap feedTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !feeding) return FeedTap.missed;
    return feedTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while feeding: a critter there that
  /// [canEat] is fed; one that's full says so. Feeding stops once nobody
  /// has room left.
  FeedTap feedTapAt(ui.Offset at) {
    final c = critterAt(at);
    if (c == null) return FeedTap.missed;
    if (isFull(c)) return FeedTap.full;
    if (!feed(c)) return FeedTap.busy;
    _updateFeeding();
    return feeding ? FeedTap.fed : FeedTap.allFed;
  }

  /// The plots the jar's plants take.
  Set<String> get takenPlots => {for (final s in plantSprites) s.plant.plot};

  /// The kind of plant being planted ([startPlanting]), or null.
  PlantType? get planting => _guide?.type;
  PlantingGuide? _guide;

  /// Starts planting a [kind] of plant: the jar shows where it could go
  /// ([PlantingGuide]) until it's planted ([plantAt]) or [stopPlanting].
  void startPlanting(String kind) {
    if (!isLoaded) return;
    final type = content.plant(kind);
    if (_guide?.type == type) return;
    _guide?.removeFromParent();
    world.add(_guide = PlantingGuide(type));
  }

  /// Stops planting, planted or not.
  void stopPlanting() {
    _guide?.removeFromParent();
    _guide = null;
  }

  /// The plots a [type] of plant could go on now.
  List<String> openSpotsFor(PlantType type) =>
      map.bed.openSpots(type, takenPlots);

  /// How near a plot's soil patch a finger has to land to pick it, in art
  /// pixels.
  static const plantReach = 6.0;

  /// The plot picked to plant on ([plantingTapAt]), or null.
  String? get plantingPick => _guide?.picked;

  /// A tap at [screenPoint] while planting ([plantingTapAt]).
  Future<PlantingTap> plantTap(ui.Offset screenPoint) async {
    final f = fit;
    if (f == null || planting == null) return const PlantingTap.missed();
    return plantingTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while planting, in two steps so it's plain
  /// what will grow where before it does: a tap on an open plot picks it
  /// (the guide shows the plant grown there, [PlantingGuide.picked]); a tap
  /// on the picked plot, or anywhere on the plant shown on it (even over
  /// another plot), plants there ([plantOn]). A tap on a plot it can't go on says why
  /// ([MossBed.whyNot]); one away from every plot keeps the pick.
  Future<PlantingTap> plantingTapAt(ui.Offset at) async {
    final guide = _guide;
    if (!isLoaded || guide == null) return const PlantingTap.missed();
    final type = guide.type;
    final picked = guide.picked;
    // On the plant shown on the picked plot (even where it stands over
    // another plot), that one; otherwise the nearest patch within reach.
    final plot = picked != null && guide.ghostRect(picked).contains(at)
        ? picked
        : map.bed.plotNear(at, reach: plantReach);
    if (plot == null) return const PlantingTap.missed();
    if (plot == picked) {
      final why = await plantOn(type, plot);
      return why == null ? const PlantingTap.planted() : PlantingTap.no(why);
    }
    final why = map.bed.whyNot(type, plot, takenPlots);
    if (why != null) return PlantingTap.no(why);
    guide.picked = plot;
    return const PlantingTap.picked();
  }

  /// Plants a [type] on the plot called [plot], just now, at its first
  /// stage, and stops planting. It pops in (not with Reduce Motion),
  /// critters near it turn to look (`Wander.notice`), its shadow goes on
  /// the ground and the garden is saved. Null when it's planted; otherwise
  /// a few words for the player on why not ([MossBed.whyNot]).
  Future<String?> plantOn(PlantType type, String plot) async {
    if (!isLoaded) return null;
    final why = map.bed.whyNot(type, plot, takenPlots);
    if (why != null) return why;
    stopPlanting();
    await _addPlant(Plant(type.id, plot: plot, plantedAt: gardenTime));
    return null;
  }

  Future<void> _addPlant(Plant plant) async {
    final type = content.plant(plant.type);
    final foot = map.bed.footOf(plant.plot);
    final sprite = PlantSprite(
      plant: plant,
      type: type,
      map: map,
      foot: foot,
      slot: (await _plantBatch(type)).add(),
    )..popIn(animate: !reduceMotion);
    final patch = SoilPatchSprite(
      plant: sprite,
      slot: (await _patchBatch(type)).add(),
    );
    plantSprites.add(sprite);
    soilPatches.add(patch);
    await _drape(patch);
    plantFeet = [...plantFeet, foot];
    world.addAll([patch, sprite]);
    for (final c in critterSprites) {
      c.wander
        ..plants = plantFeet
        ..notice(foot);
    }
    onGardenChanged?.call(Garden(plants));
    await _redrawGround();
  }

  /// Where a plant's top is in the jar, in art pixels: over its foot, at
  /// the top of its stage's painted pixels.
  ui.Offset topOf(PlantSprite plant) {
    final top = _stageBounds[plant.type.id]?[plant.stage].top ?? 0;
    return ui.Offset(plant.foot.dx, plant.foot.dy - plant.type.foot.dy + top);
  }

  /// The soil patch [plant] stands in.
  SoilPatchSprite? _soilOf(PlantSprite plant) {
    final i = plantSprites.indexOf(plant);
    return i < 0 || i >= soilPatches.length ? null : soilPatches[i];
  }

  /// Shows each plant's soil wet while it is at [at] ([SoilPatch.wet]),
  /// dry once it's dried. At load, after a watering and at each [grow]
  /// check.
  void dampen(DateTime at) {
    for (var i = 0; i < plantSprites.length && i < soilPatches.length; i++) {
      final s = plantSprites[i];
      soilPatches[i].wet = s.plant.dryIn(s.type, at) != null;
    }
  }

  /// Whether any plant in the jar can be watered now.
  bool get anyToWater =>
      plantSprites.any((s) => s.plant.canWater(s.type, gardenTime));

  /// The tops of the plants that can be watered now ([topOf]).
  List<ui.Offset> thirstyTops() {
    final at = gardenTime;
    return [
      for (final s in plantSprites)
        if (s.plant.canWater(s.type, at)) topOf(s),
    ];
  }

  /// Whether watering is on ([startWatering]).
  bool get watering => _wateringGuide != null;
  WateringGuide? _wateringGuide;

  /// Starts watering: a drop shows over each plant that wants water, until
  /// [stopWatering].
  void startWatering() {
    if (!isLoaded || watering) return;
    world.add(_wateringGuide = WateringGuide());
  }

  void stopWatering() {
    _wateringGuide?.removeFromParent();
    _wateringGuide = null;
  }

  /// Seconds the jar has been running, for [WateringRun]'s gap.
  double _clockSeconds = 0;

  /// The current run of waterings: how many so far, and when the last was.
  int _runWaterings = 0;
  double _lastWatering = double.negativeInfinity;

  /// A tap at [screenPoint] while watering ([wateringTapAt]).
  WateringTap waterTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !watering) return const WateringTap.missed();
    return wateringTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while watering: a plant there ([plantAt])
  /// with dry soil is watered ([water]); one still wet, or grown and whole,
  /// says so. A grown one with bites out of it is watered so they grow
  /// back.
  WateringTap wateringTapAt(ui.Offset at) {
    if (!isLoaded) return const WateringTap.missed();
    final sprite = plantAt(at);
    if (sprite == null) return const WateringTap.missed();
    final now = gardenTime;
    final plant = sprite.plant;
    final type = sprite.type;
    if (plant.stageAt(type, now) >= type.stages.length - 1 &&
        !plant.needsRegrowing(type, now)) {
      return WateringTap.grown(type.name);
    }
    if (plant.dryIn(type, now) case final wait?) {
      return WateringTap.stillWet(type.name, wait);
    }
    return water(sprite);
  }

  /// Takes a bite out of [sprite]'s plant on [side] just now (it must
  /// have one left there: `Plant.bitesLeft`): it shows the bite and pops
  /// (not with Reduce Motion), and the garden is saved.
  void bite(PlantSprite sprite, PlantSide side) {
    final now = gardenTime;
    sprite.eat(
      sprite.plant.eaten(sprite.type, now, side),
      now,
      animate: !reduceMotion,
    );
    onGardenChanged?.call(Garden(plants));
  }

  /// Debug: a bite out of the first grown plant with one left, from its
  /// left side if it can, else its right. Returns whether it bit one.
  bool biteAny() {
    if (!isLoaded) return false;
    final now = gardenTime;
    for (final s in plantSprites) {
      for (final side in PlantSide.values) {
        if (s.plant.bitesLeft(s.type, now, side) > 0) {
          bite(s, side);
          return true;
        }
      }
    }
    return false;
  }

  /// Waters [sprite]'s plant just now (it must be dry): its soil is wet
  /// and it grows a step over the next while. Water splashes on its soil
  /// (bigger each watering of a run), critters near it turn to look, a run
  /// [WateringRun.cheerAt] long has the nearest cheer, and the garden is
  /// saved.
  WateringTap water(PlantSprite sprite) {
    final now = gardenTime;
    final type = sprite.type;
    final number = sprite.plant.wateringNumber(type, now);
    final of = type.wateringsAt(sprite.plant.stageAt(type, now));
    sprite.water(sprite.plant.watered(type, now));
    _soilOf(sprite)?.wet = true;
    if (_clockSeconds - _lastWatering > WateringRun.gap.inMicroseconds / 1e6) {
      _runWaterings = 0;
    }
    final step = _runWaterings++;
    _lastWatering = _clockSeconds;
    if (!reduceMotion) {
      world.add(
        WaterSplash(
          sprite.foot,
          top: topOf(sprite),
          step: step,
          width: type.patch.size.width,
        ),
      );
    }
    for (final c in critterSprites) {
      c.wander.notice(sprite.foot);
    }
    if (_runWaterings == WateringRun.cheerAt) {
      final near = [...critterSprites]
        ..sort(
          (a, b) => (a.at - sprite.foot).distance.compareTo(
            (b.at - sprite.foot).distance,
          ),
        );
      for (final c in near.take(WateringRun.cheerers)) {
        c.tap(sprite.foot);
      }
    }
    onGardenChanged?.call(Garden(plants));
    return WateringTap.watered(type.name, number: number, of: of, step: step);
  }

  /// A critter stage's sheets: every pose facing right, then (a row down)
  /// every pose facing left.
  Future<SpriteBatch> _critterBatch(CritterStage stage) =>
      _batch('critter:${stage.look.name}', () async {
        final right = stage.look, left = stage.look.facing(Facing.left);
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
          cell: stage.cell,
          columns: stage.poses.length,
          density: stage.density,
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

  /// [rows] one under another, in one image (all as wide).
  static ui.Image _rows(List<ui.Image> rows) {
    if (rows.length == 1) return rows.single;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    var y = 0;
    for (final r in rows) {
      canvas.drawImage(r, ui.Offset(0, y.toDouble()), crisp);
      y += r.height;
    }
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, rows.first.width, y);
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

  /// The plant a tap at [point] (art pixels) lands on: the front-most
  /// whose painted pixels' bounds hold it; failing that, the one whose
  /// foot is nearest among those whose [PlantSprite.hitBox] (finger-sized,
  /// with its soil patch) holds it; or null. So a tap on a plant picks it
  /// even where a neighbor's finger-sized box reaches over it.
  PlantSprite? plantAt(ui.Offset point) {
    final zoom = fit?.zoom ?? 1;
    ui.Rect drawnOf(PlantSprite p) =>
        _stageBounds[p.type.id]?[p.stage] ?? ui.Offset.zero & p.type.size;
    PlantSprite? on;
    PlantSprite? near;
    var nearest = double.infinity;
    for (final p in plantSprites) {
      final drawn = drawnOf(p);
      if (drawn.shift(p.foot - p.type.foot).contains(point)) {
        if (on == null || p.footY > on.footY) on = p;
      } else if (p.hitBox(drawn, zoom: zoom).contains(point)) {
        final d = (p.foot - point).distanceSquared;
        if (d < nearest) {
          nearest = d;
          near = p;
        }
      }
    }
    return on ?? near;
  }

  /// A tap at [screenPoint] while painting: the plant there takes its
  /// next color ([PlantSprite.paintNext], popping, not with Reduce
  /// Motion) and the garden is saved ([onGardenChanged]). Returns the
  /// plant, or null if the tap missed every plant.
  PlantSprite? paintTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    final plant = plantAt(f.toArt(screenPoint));
    if (plant == null) return null;
    plant.paintNext(animate: !reduceMotion);
    onGardenChanged?.call(Garden(plants));
    return plant;
  }

  /// A tap at [screenPoint] (logical pixels on the game's widget): a
  /// critter there turns to it, hops and beams. Returns whether one did.
  bool tapAt(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return false;
    return critterAt(f.toArt(screenPoint))?.tap(f.toArt(screenPoint)) ?? false;
  }

  /// The plant a tap at [screenPoint] (logical pixels on the game's
  /// widget) lands on ([plantAt]), or null.
  PlantSprite? plantAtScreen(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    return plantAt(f.toArt(screenPoint));
  }

  /// The plant on [plot] now, or null.
  PlantSprite? plantOnPlot(String plot) {
    for (final s in plantSprites) {
      if (s.plant.plot == plot) return s;
    }
    return null;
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

  void _applyFit() {
    if (!hasLayout) return;
    final f = fit = PixelFit.of(ui.Size(size.x, size.y), devicePixelRatio);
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
    _clockSeconds += dt;
    super.update(dt);
    if (_feeding) _updateFeeding();
    // After the plants' own update, so a pop starts on this frame.
    _sinceGrowCheck += dt;
    if (_sinceGrowCheck >= growCheckEvery) {
      _sinceGrowCheck = 0;
      growing = grow();
    }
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

/// What a tap did while feeding ([TerrariumGame.feedTapAt]).
enum FeedTap {
  /// It landed on no critter.
  missed,

  /// It fed one, and someone else still has room.
  fed,

  /// It fed one, and now everyone's full (feeding has stopped).
  allFed,

  /// The critter it landed on is too full for more.
  full,

  /// The critter it landed on can't eat just now (in the air).
  busy,
}
