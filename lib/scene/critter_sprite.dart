import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/critters.dart';
import '../world/egg_rock.dart';
import '../world/plants.dart';
import '../world/terrarium_map.dart';
import '../world/wander.dart';
import 'depth.dart';
import 'ground_mark.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';

/// A critter living on the paths ([Wander]): resting on a node with its idle
/// loop, then walking or flying to another, in the depth-sorted band by the
/// row its feet are on (flying, the row of the ground under it: it's drawn
/// [lift] higher, but sorted, hazed and shadowed by that point).
///
/// It's lit like a plant ([LightPass] with the sprite ramps): it has a
/// sheet facing each way ([CritterLook.facing]), one frame per
/// [CritterPose]. Each frame has its own pass; only the one showing is lit,
/// where the critter is, and relit when the light changes, it moves, or it
/// walks forward or back a row into a new haze depth ([hazeDepth]).
///
/// It's drawn where [Wander] has it to the nearest *physical* pixel
/// ([physicalAt]): still crisp, but it
/// glides rather than hopping an art pixel at a time. Its shadow on the
/// ground is a [CritterShadow], which stays on the art's grid.
///
/// It can be tapped ([hitBox], [tap]): it turns to the finger, hops and
/// beams ([Wander.cheer]). It knows where the plants are, to go and see
/// them, and the window, to glance up at.
class CritterSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  CritterSprite({
    required this.critter,
    required this.type,
    required this.map,
    required this.slot,
    List<ui.Offset> plants = const [],
    math.Random? random,
  }) : stage = critter.stageOf(type),
       wander = Wander(
         map: map,
         node: critter.node,
         random: random,
         plants: plants,
         windowX: TerrariumArt.windowMiddleX,
         canFly: critter.stageOf(type).flies,
         canFlutter: critter.stageOf(type).flutters,
       ) {
    if (stage.isEgg) egg = EggRock(random: random);
    size = Vector2(stage.size.width, stage.size.height);
    _place();
  }

  /// While it's an egg ([CritterStage.isEgg]), what it does instead of
  /// wandering: it rests on its node, rocking now and then, until it
  /// hatches ([TerrariumGame.tapEgg]); null once it's hatched.
  EggRock? egg;

  final Critter critter;
  final CritterType type;

  /// Its stage of growing up: its look, size and poses ([growTo]).
  CritterStage stage;

  final TerrariumMap map;

  /// Where it is and what it's doing.
  final Wander wander;

  /// Where it's lit, in its stage's batch: its sheet holds every one of the
  /// stage's poses facing right, then every one facing left.
  SpriteSlot slot;

  /// What it's showing now.
  CritterPose get pose => egg?.pose ?? wander.pose;

  /// The way it faces: an egg always faces as drawn, with its highlight on
  /// the sun's side.
  Facing get facing => egg != null ? Facing.right : wander.facing;

  /// Where its feet are, in art pixels.
  ui.Offset get at => wander.at;

  /// The cell of its sheet it's showing: its pose, facing its way.
  int get cell => stage.cellOf(facing, pose);

  /// Physical pixels per art pixel (`PixelFit.scale`), once it's in the
  /// game.
  int _scale = 1;

  /// How high it is off the ground, in art pixels: 0 unless it's flying.
  double get lift => wander.lift;

  /// How far it's drawn to the side of [at] (its weave in the air).
  double get drift => wander.drift;

  /// Where its feet are drawn: [at], moved aside by its [drift] and raised
  /// by its [lift], to the nearest physical pixel (`PixelFit.scale` of them
  /// per art pixel).
  ui.Offset get physicalAt {
    final scale = _scale;
    return ui.Offset(
      ((at.dx + drift) * scale).roundToDouble() / scale,
      ((at.dy - lift) * scale).roundToDouble() / scale,
    );
  }

  /// The walk's passing frames (a foot swinging past the other, lifted
  /// highest), when it bounces up off its planted foot, [stepRise] art
  /// pixels.
  static const bobPoses = {CritterPose.walk2, CritterPose.walk6};

  /// The frames either side of them, on the way up and back down, when
  /// it's [halfRise] of [stepRise] up.
  static const risingPoses = {
    CritterPose.walk1,
    CritterPose.walk3,
    CritterPose.walk5,
    CritterPose.walk7,
  };
  static const halfRise = 0.5;

  /// The walk's planted frames (a foot just down), when it sinks a little,
  /// [plantDrop] art pixels, as it lands from the bounce.
  static const plantedPoses = {CritterPose.walk0, CritterPose.walk4};

  /// How far its bounce lifts it on [bobPoses] and sinks it on
  /// [plantedPoses], in art pixels (each to whole physical pixels): a coarse
  /// pixel, as its sheet is drawn.
  static const stepRise = 2.0;
  static const plantDrop = 0.5;

  /// With Reduce Motion, a bob of just one physical pixel up, and no sink.
  static const gentleRisePixels = 1;

  /// Flying, its body heaves with its wings: up [wingLift] art pixels on
  /// the downstroke (wings level and down, [CritterPose.downstroke] and its
  /// kick and reach frames) and down [wingDip] with its wings up
  /// ([CritterPose.wingsUp]), in art pixels, each to whole physical pixels
  /// and at least one.
  static const wingLift = 0.5;
  static const wingDip = 0.25;

  /// Whether Reduce Motion is on (from the game).
  bool reduceMotion = false;

  /// How far [pose] is drawn above where its feet are, in art pixels, at
  /// [scale] physical pixels per art pixel (whole physical pixels): up on
  /// the walk's passing frames (half as far either side of them), down a
  /// touch on its planted ones, heaving
  /// with its wings in the air ([wingLift], [wingDip]), 0 on any other. It
  /// still sorts by its feet.
  static double riseOf(
    CritterPose pose,
    int scale, {
    bool reduceMotion = false,
  }) {
    if (reduceMotion) {
      return bobPoses.contains(pose) ? gentleRisePixels / scale : 0;
    }
    if (CritterPose.downstroke.contains(pose.wings)) {
      return math.max(1, (wingLift * scale).round()) / scale;
    }
    if (pose.wings == CritterPose.wingsUp) {
      return -math.max(1, (wingDip * scale).round()) / scale;
    }
    const step = stepRise, drop = plantDrop;
    if (bobPoses.contains(pose)) return (step * scale).round() / scale;
    if (risingPoses.contains(pose)) {
      return (halfRise * step * scale).round() / scale;
    }
    if (plantedPoses.contains(pose)) {
      return -(drop * scale).round() / scale;
    }
    return 0;
  }

  /// How far it's drawn above its feet now ([riseOf] its pose).
  double get rise => riseOf(pose, _scale, reduceMotion: reduceMotion);

  /// Whether it's on a walk frame that bounces up ([bobPoses]), with its
  /// full bounce (not with Reduce Motion): its shadow shrinks a little.
  bool get stepping => !reduceMotion && bobPoses.contains(pose);

  /// Where its frame's top-left is drawn in the jar.
  ui.Offset get topLeft =>
      physicalAt - stage.footFacing(facing) - ui.Offset(0, rise);

  /// Walking, by [TerrariumMap.sortRowAt], so a hill whose foot it stands
  /// below never covers it; flying, by the ground under it (its flight clears
  /// the hills by that).
  @override
  double get footY => wander.flying ? at.dy : map.sortRowAt(at);

  /// The smallest a tap target gets, in logical pixels (v1's), so a
  /// critter stays easy to tap.
  static const minTapSize = 44.0;

  /// The share of its canvas's width that's the critter itself (the rest
  /// is room for its wings): a tap there counts. The ladybug's body is
  /// about 48 of its canvas's 76 columns.
  static const bodyShare = 0.625;

  /// Where a tap counts as on it, in art pixels: its frame where it's drawn
  /// now, narrowed to its body ([bodyShare]), but at least [minTapSize]
  /// logical pixels each way at [zoom] logical pixels per art pixel.
  ui.Rect hitBox({double zoom = 1}) {
    final frame = topLeft & stage.size;
    final least = minTapSize / zoom;
    return ui.Rect.fromCenter(
      center: frame.center,
      width: math.max(frame.width * bodyShare, least),
      height: math.max(frame.height, least),
    );
  }

  /// Whether it can grow into its next stage now: on the ground, not
  /// beaming or trying its wings (it'd change shape mid-move).
  bool get canGrow =>
      egg == null &&
      !wander.flying &&
      wander.fluttering == null &&
      wander.cheering == null &&
      !wander.jumping;

  /// The pop when it grows ([PlantSprite.pop]'s).
  static const pop = PlantSprite.pop;
  static const popFrame = PlantSprite.popFrame;

  double? _popTime;

  /// Whether it's popping from growing.
  bool get popping => _popTime != null;

  /// Grows into [next], lit in [nextSlot] (its stage's batch): its old slot
  /// is given up, it takes the new stage's size, and flies or flutters as
  /// that stage does. It pops if [animate] (not with Reduce Motion).
  void growTo(CritterStage next, SpriteSlot nextSlot, {bool animate = true}) {
    slot.remove();
    slot = nextSlot;
    stage = next;
    size = Vector2(next.size.width, next.size.height);
    egg = next.isEgg ? EggRock() : null;
    wander
      ..canFly = next.flies
      ..canFlutter = next.flutters;
    _popTime = animate ? 0 : null;
    _place();
    _light();
  }

  /// Tapped at [point] (art pixels): it turns toward it, hops and beams.
  /// Returns whether it reacted (not in the air). An egg rocks
  /// ([EggRock.nudge]; hatching is the jar's, [TerrariumGame.tapEgg]).
  bool tap(ui.Offset point) {
    if (egg case final e?) {
      e.nudge();
      return true;
    }
    return wander.cheer(toward: point.dx < at.dx ? Facing.left : Facing.right);
  }

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// row it stands on, or flies over (whole rows, so it's relit once a
  /// row).
  double get hazeDepth => SceneLight.depthOfRow(at.dy.roundToDouble());

  void _place() {
    final tl = topLeft;
    position = Vector2(tl.dx, tl.dy);
    updateDepth();
  }

  /// Tells its slot what it's showing, where, and how far back.
  void _light() {
    slot
      ..cell = cell
      ..offset = topLeft
      ..depth = hazeDepth;
  }

  @override
  void onLoad() {
    _scale = game.fit?.scale ?? 1;
    _place();
    _light();
  }

  @override
  void update(double dt) {
    _scale = game.fit?.scale ?? 1;
    reduceMotion = game.reduceMotion;
    _glowTime = shining ? _glowTime + dt : 0;
    if (_popTime case final t?) {
      final next = t + dt;
      _popTime = next >= pop.length * popFrame || reduceMotion ? null : next;
    }
    if (egg case final e?) {
      // An egg stays put: its wander isn't moved on, so the others still
      // see it resting on its node and walk round it.
      e
        ..reduceMotion = game.reduceMotion
        ..update(dt);
    } else {
      wander
        ..reduceMotion = game.reduceMotion
        ..update(dt);
    }
    _place();
    _light();
  }

  /// Whether it glows, picked out to feed ([TerrariumGame.startFeeding]):
  /// a soft outline round it, one art pixel out, in [glowColor], glowing
  /// in and out over [glowPulse] seconds between [glowFaint] and
  /// [glowBright] (steady at bright with Reduce Motion).
  bool glowing = false;

  /// Whether it's ready to grow into its next stage, waiting for a tap
  /// (`TerrariumGame.growUp`), so it glows.
  bool ready = false;

  /// Whether it glows now: picked out to feed, an egg ready to hatch or
  /// being warmed, or a bug ready to grow up (so it's plain it wants a
  /// tap).
  bool get shining =>
      glowing || ready || (egg?.ready ?? false) || _warmGlow > 0;

  /// How warm an egg being warmed looks, 0 to 1 ([EggWarmth.glow]); 0 for
  /// a bug or a hatching egg.
  double get _warmGlow {
    final e = egg;
    if (e == null || e.hatching) return 0;
    return e.warmth.glow;
  }

  static const glowColor = Palette.cream3;

  /// An egg's glow while it's warmed: a warm gold, not the cream.
  static const warmColor = Palette.glow3;
  static const glowPulse = 1.6;
  static const glowFaint = 0.45, glowBright = 0.9;
  double _glowTime = 0;

  /// How opaque its glow is now (0 when it isn't [shining]).
  double get glow {
    if (!shining) return 0;
    // Warmed, it glows as warm as its ring is full, steady.
    final warm = _warmGlow;
    if (warm > 0 && !glowing && !ready && !(egg?.ready ?? false)) {
      return glowFaint * 0.5 + (glowBright - glowFaint * 0.5) * warm;
    }
    if (reduceMotion) return glowBright;
    final k = (1 - math.cos(2 * math.pi * _glowTime / glowPulse)) / 2;
    return glowFaint + (glowBright - glowFaint) * k;
  }

  static const _around = [
    ui.Offset(-TerrariumArt.coarse * 1.0, 0),
    ui.Offset(TerrariumArt.coarse * 1.0, 0),
    ui.Offset(0, -TerrariumArt.coarse * 1.0),
    ui.Offset(0, TerrariumArt.coarse * 1.0),
  ];

  /// Its silhouette moved a coarse pixel each way (as its sheet is drawn),
  /// filled with [glowColor] at [glow]: its outline, once it's drawn over.
  void _renderGlow(ui.Canvas canvas) {
    final a = glow;
    if (a <= 0) return;
    canvas.saveLayer(
      (ui.Offset.zero & stage.size).inflate(TerrariumArt.coarse * 1.0),
      ui.Paint()
        ..colorFilter = ui.ColorFilter.mode(
          (_warmGlow > 0 ? warmColor : glowColor).withValues(alpha: a),
          ui.BlendMode.srcIn,
        ),
    );
    for (final d in _around) {
      canvas
        ..save()
        ..translate(d.dx, d.dy);
      slot.render(canvas);
      canvas.restore();
    }
    canvas.restore();
  }

  /// The dots in an egg's ring of warmth.
  static const ringDots = 16;

  /// The ring's half width and height round the egg's middle, in art
  /// pixels, and how far up from its foot its middle is.
  static const ringRadius = ui.Offset(15, 17), ringRise = 14.0;

  static const ringLit = Palette.glow3, ringDim = Palette.cream1;

  /// While an egg is held or its ring is still easing back, a ring of
  /// [ringDots] coarse pixels round it, lit clockwise from the top as it
  /// fills ([EggWarmth.glow]), the rest faint.
  void _renderWarmRing(ui.Canvas canvas) {
    final e = egg;
    if (e == null || e.hatching) return;
    final w = e.warmth;
    if (!w.holding && w.glow <= 0) return;
    final lit = (w.glow * ringDots).floor();
    final foot = stage.footFacing(facing);
    final mid = ui.Offset(foot.dx, foot.dy - ringRise);
    const c = TerrariumArt.coarse * 1.0;
    final on = ui.Paint()..color = ringLit;
    final off = ui.Paint()..color = ringDim.withValues(alpha: 0.4);
    for (var i = 0; i < ringDots; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / ringDots;
      final x = TerrariumArt.snapCoarse(mid.dx + ringRadius.dx * math.cos(a));
      final y = TerrariumArt.snapCoarse(mid.dy + ringRadius.dy * math.sin(a));
      canvas.drawRect(
        ui.Rect.fromLTWH(x - c / 2, y - c / 2, c, c),
        i < lit ? on : off,
      );
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final t = _popTime;
    if (t == null) {
      _renderGlow(canvas);
      slot.render(canvas);
      _renderWarmRing(canvas);
      return;
    }
    final k = PlantSprite.squashAt(pop, t, popFrame);
    final foot = stage.footFacing(facing);
    final r = PlantSprite.popRect(
      size: stage.size,
      footOnCanvas: foot,
      foot: topLeft + foot,
      k: k,
      scale: _scale,
    );
    canvas
      ..save()
      ..translate(r.left - x, r.top - y)
      ..scale(r.width / width, r.height / height);
    slot.render(canvas);
    canvas.restore();
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}

/// A critter's shadow on the ground ([CritterStage.shadow]), which moves
/// with it. It isn't drawn itself: [LitArt] adds it to the art's contact
/// shadows each time it moves ([paint]), so the ground under it steps
/// darker along its own ramps, on the palette, in the one pass that lights
/// the art. Hills in front of it (sorted after it in the band) are cut out
/// of it, so a hill in front still covers it. Flying, it stays on the
/// ground under the critter, smaller and a little fainter the higher it is
/// ([high], by whole art pixels of [CritterSprite.lift]), but up at its
/// cruising height toward the window still a dot you can see ([highSize],
/// [highSteps], [minHalfHeight]).
/// Walking, it shrinks a little as the critter bounces up off its feet
/// ([CritterSprite.stepping]), as if raised [stepLift].
class CritterShadow extends PositionComponent
    with DepthSorted
    implements GroundMark {
  CritterShadow({required this.critter});

  final CritterSprite critter;

  /// How high the critter is, to the coarse pixel: the shadow's built for
  /// it.
  double get lift => TerrariumArt.snapCoarse(critter.lift);

  /// How high a walk's bounce raises its shadow ([high]), in
  /// art pixels: more than the bounce itself, so the shadow visibly
  /// shrinks a pixel or so on the up steps.
  static const stepLift = 12.0;

  /// Whether the critter's bouncing up off its feet ([CritterSprite.stepping]).
  bool get stepping => critter.stepping;

  /// How big a flier's shadow is, as a share of its shadow on the ground:
  /// [raisedSize] by [FootShadow.raisedFull] art pixels up, then
  /// [highSize] from [highLift] up (cruising toward the window is about 140
  /// to 240 up). It shrinks less than [FootShadow.raised] (a plant's
  /// rule), so high up it's still a dot you can see on the speckled path.
  static const raisedSize = 0.78;
  static const highLift = 200.0;
  static const highSize = 0.68;

  /// How dark a flier's shadow is from [highLift] up, as a share of its
  /// shadow on the ground: only a little fainter (it fades evenly as it
  /// climbs), so it still reads high up, even under the haze at the back.
  static const highSteps = 0.95;

  /// The least half height of a flier's shadow, in art pixels: flatter, it
  /// would be a one- or two-pixel line on the ground rather than a dot.
  static const minHalfHeight = 4.8;

  /// [shadow], [lift] art pixels up: smaller ([raisedSize], then
  /// [highSize]), never flatter than [minHalfHeight], and only a little
  /// fainter ([highSteps]).
  static FootShadow high(FootShadow shadow, double lift) {
    final low = (lift / FootShadow.raisedFull).clamp(0.0, 1.0);
    final up =
        ((lift - FootShadow.raisedFull) / (highLift - FootShadow.raisedFull))
            .clamp(0.0, 1.0);
    final size = 1 - (1 - raisedSize) * low - (raisedSize - highSize) * up;
    final fade = (lift / highLift).clamp(0.0, 1.0);
    return FootShadow(
      halfWidth: shadow.halfWidth * size,
      halfHeight: math.max(
        math.min(minHalfHeight, shadow.halfHeight),
        shadow.halfHeight * size,
      ),
      offset: shadow.offset,
      steps: shadow.steps * (1 - (1 - highSteps) * fade),
    );
  }

  /// Its shadow now: the critter's, raised by its [lift] ([high]), and by
  /// [stepLift] while it's [stepping].
  FootShadow get shadow =>
      high(critter.stage.shadow, lift + (stepping ? stepLift : 0));

  /// The hill its shadow falls on while the critter flies over it: the
  /// front-most one whose outline holds the ground under the critter
  /// ([TerrariumMap.standingOn]), in front of it, when the critter's drawn
  /// clear above that hill's top. Its shadow then lands on the hill's face
  /// rather than hiding behind it. Null otherwise: walking, or low behind a
  /// hill, the hill covers the shadow along with the critter.
  Occluder? get onHill {
    final lift = critter.lift;
    if (lift <= 0) return null;
    final at = critter.at;
    final hill = critter.map.standingOn(at);
    if (hill == null || hill.baseY <= at.dy) return null;
    final top = hill.topAt(at.dx);
    if (top == null || at.dy - lift > top) return null;
    return hill;
  }

  /// Just behind the critter; on a hill it flies clear over ([onHill]),
  /// just in front of that hill (and behind anything growing on it).
  @override
  double get footY {
    final hill = onHill;
    return hill != null ? hill.baseY + 1 / 16 : critter.footY - 1 / 16;
  }

  /// The art pixels the shadow covers with the critter's feet at [at].
  static ui.Rect areaAt(FootShadow shadow, ui.Offset at) {
    final b = shadow.boundsAt(at);
    return ui.Rect.fromLTRB(
      b.left.floorToDouble(),
      b.top.floorToDouble(),
      b.right.ceilToDouble(),
      b.bottom.ceilToDouble(),
    );
  }

  /// Where the critter's feet are, to the coarse pixel: the shadow stays on
  /// the art's grid, since it's the art's own pixels darkened, and moves by
  /// coarse pixels, as the critter's sheet is drawn.
  ui.Offset get feet => ui.Offset(
    TerrariumArt.snapCoarse(critter.at.dx),
    TerrariumArt.snapCoarse(critter.at.dy),
  );

  /// What it looks like now, to tell when it needs redrawing (the walk's
  /// bounce changes it, through [stepping]).
  @override
  (ui.Offset, double, bool, int) get look => (feet, lift, stepping, priority);

  /// The art pixels it covers now.
  @override
  ui.Rect get area => areaAt(shadow, feet);

  /// Draws it, in jar coordinates, as contact-shadow gray (the steps over
  /// the shader's shade steps), an oval of steps * (1 - r²) sampled at
  /// pixel middles (`FootShadow.stepsAt`), opaque where it reaches.
  @override
  void paint(ui.Canvas canvas) {
    final shadow = this.shadow;
    final s = shadow.steps / SceneLight.day.shadeSteps;
    ui.Color gray(double t) {
      final g = (255 * s * (1 - t * t)).round().clamp(0, 255);
      return ui.Color.fromARGB(255, g, g, g);
    }

    const stops = [0.0, 0.25, 0.5, 0.7, 0.85, 1.0];
    final middle = feet + shadow.offset;
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(1, shadow.halfHeight / shadow.halfWidth)
      ..drawCircle(
        ui.Offset.zero,
        shadow.halfWidth,
        ui.Paint()
          ..isAntiAlias = false
          ..shader = ui.Gradient.radial(ui.Offset.zero, shadow.halfWidth, [
            for (final t in stops) gray(t),
          ], stops),
      )
      ..restore();
  }

  @override
  void onLoad() => update(0);

  @override
  void update(double dt) {
    final a = area;
    position = Vector2(a.left, a.top);
    size = Vector2(a.width, a.height);
    updateDepth();
  }
}
