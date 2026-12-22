import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/ball_moves.dart';
import '../world/critters.dart';
import '../world/egg_rock.dart';
import '../world/egg_warmth.dart';
import '../world/plants.dart';
import '../world/terrarium_map.dart';
import '../world/wander.dart';
import 'bed_pulse.dart';
import 'depth.dart';
import 'ground_mark.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';
import 'warm_tones.dart';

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

  /// How high it is off the ground, in art pixels: 0 unless it's flying,
  /// hopping, or an egg hopping about ([EggRock.lift]).
  double get lift => egg?.lift ?? wander.lift;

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
  /// touch on its planted ones, each times [bounce] (this step's,
  /// [Wander.stepBounce]), heaving
  /// with its wings in the air ([wingLift], [wingDip]), 0 on any other. It
  /// still sorts by its feet.
  static double riseOf(
    CritterPose pose,
    int scale, {
    bool reduceMotion = false,
    double bounce = 1,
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
    final step = stepRise * bounce, drop = plantDrop * bounce;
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
  double get rise => riseOf(
    pose,
    _scale,
    reduceMotion: reduceMotion,
    bounce: wander.stepBounce,
  );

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

  /// Its head, on its canvas facing right: what shows of it lying in bed
  /// ([TuckIn.lyingDown]), down to its chin ([CritterStage.chinRow]).
  ui.Rect get headPart {
    final m = stage.mouthFacing(Facing.right);
    return ui.Rect.fromLTRB(
      (m.dx - headReach).clamp(0, stage.size.width),
      0,
      (m.dx + headReach).clamp(0, stage.size.width),
      _chin,
    );
  }

  /// How far either side of its mouth its head reaches, in art pixels.
  static const headReach = 20.0;

  double get _chin => stage.chinRow.clamp(0, stage.size.height).toDouble();

  /// Whether its sheet has a frame of it lying in bed ([CritterPose.lying]).
  bool get _hasLying => stage.has(CritterPose.lying);

  /// How many rows its [CritterPose.lying] frame's body runs down from its
  /// chin (the draw scripts' `LYING_ROWS`).
  static const lyingRows = 12.0;

  /// Its body lying in bed, on its canvas facing right, [bodyReach] either
  /// side of its mouth: its [CritterPose.lying] frame's [lyingRows] under
  /// its chin; a sheet without one, its standing body from its chin down
  /// to its feet ([feetPart]), squashed.
  ui.Rect get bodyPart {
    final m = stage.mouthFacing(Facing.right);
    final f = stage.footFacing(Facing.right);
    return ui.Rect.fromLTRB(
      (m.dx - bodyReach).clamp(0, stage.size.width),
      _chin,
      (m.dx + bodyReach).clamp(0, stage.size.width),
      _hasLying
          ? (_chin + lyingRows).clamp(_chin, stage.size.height)
          : (f.dy - feetRows).clamp(_chin, stage.size.height),
    );
  }

  /// Its feet, on its canvas facing right: its bottom [feetRows] rows,
  /// [feetReach] either side of its foot.
  ui.Rect get feetPart {
    final f = stage.footFacing(Facing.right);
    return ui.Rect.fromLTRB(
      (f.dx - feetReach).clamp(0, stage.size.width),
      (f.dy - feetRows).clamp(0, stage.size.height),
      (f.dx + feetReach).clamp(0, stage.size.width),
      f.dy.clamp(0, stage.size.height),
    );
  }

  /// How far either side of its mouth its body is drawn lying in bed, how
  /// many rows its feet are and how far either side of its foot they
  /// reach, and how far past the mattress's front they poke out, in art
  /// pixels.
  static const bodyReach = 18.0,
      feetRows = 5.0,
      feetReach = 12.0,
      feetPast = 2.0;

  /// Lying in bed, where on its own canvas the mattress's front is.
  double get _mattressFront => (wander.tuck?.climbOn.dy ?? y) - y;

  /// Lying in bed, its feet poking out at the foot of the bed, over the
  /// covers ([BedCovers] draws them, on its own canvas, after the quilt),
  /// under its middle as its head is.
  void renderLyingFeet(ui.Canvas canvas) =>
      slot.batch.renderPart(canvas, slot, feetPart, lyingFeet);

  /// Lying in bed, where its body is drawn on its own canvas: its lying
  /// frame as it is ([bodyPart]); without one, from its chin to the
  /// mattress's front, foreshortened.
  ui.Rect get lyingBody {
    final b = bodyPart;
    if (_hasLying) return b;
    return ui.Rect.fromLTRB(
      b.left,
      b.top,
      b.right,
      math.max(_mattressFront, b.top + 1),
    );
  }

  /// Lying in bed, where its feet are drawn on its own canvas: [feetPast]
  /// past the mattress's front, under its mouth.
  ui.Rect get lyingFeet {
    final part = feetPart;
    final m = stage.mouthFacing(Facing.right);
    final f = stage.footFacing(Facing.right);
    return part.shift(
      ui.Offset(m.dx - f.dx, _mattressFront + feetPast - part.top),
    );
  }

  /// Whether it can grow into its next stage now: on the ground, not
  /// beaming or trying its wings (it'd change shape mid-move).
  bool get canGrow =>
      egg == null &&
      !wander.flying &&
      wander.fluttering == null &&
      wander.cheering == null &&
      !wander.jumping &&
      !wander.tucking;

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
    _dropLyingSlot();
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

  /// Plays the ball back with [move] ([Wander.strike]), facing [facing].
  bool strike(Facing facing, BallMove move) =>
      egg == null && wander.strike(facing, move);

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// row it stands on, or flies over (whole rows, so it's relit once a
  /// row).
  double get hazeDepth => SceneLight.depthOfRow(at.dy.roundToDouble());

  void _place() {
    final tl = topLeft;
    position = Vector2(tl.dx, tl.dy);
    updateDepth();
  }

  /// Tells its slot what it's showing, where, and how far back; lying in
  /// bed, its second slot ([_lyingSlot]) shows its body lying there.
  void _light() {
    slot
      ..cell = cell
      ..offset = topLeft
      ..depth = hazeDepth;
    if ((wander.tuck?.lyingDown ?? false) && _hasLying) {
      (_lyingSlot ??= slot.batch.add())
        ..cell = stage.cellOf(Facing.right, CritterPose.lying)
        ..offset = topLeft
        ..depth = hazeDepth;
    } else {
      _dropLyingSlot();
    }
  }

  /// How the bed it's lying in pulses now, just tucked in ([BedPulse]),
  /// so it pulses with it; null when still. Set each frame by the game.
  BedShake? bedShake;

  /// Lying in bed, its body's frame ([CritterPose.lying]), lit in its
  /// stage's batch beside [slot], which shows its head's face.
  SpriteSlot? _lyingSlot;

  /// Its lying slot, if it has one now (tests).
  SpriteSlot? get lyingSlot => _lyingSlot;

  void _dropLyingSlot() {
    _lyingSlot?.remove();
    _lyingSlot = null;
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

  /// Whether it glows now: picked out to feed, an egg ready to hatch,
  /// wanting warming ([wantsWarmth]) or being warmed, or a bug ready to
  /// grow up (so it's plain it wants a tap).
  bool get shining =>
      glowing || ready || (egg?.ready ?? false) || _warmGlow > 0 || wantsWarmth;

  /// Whether it's an egg that wants warming now
  /// ([EggWarmth.wantsWarming]): it glows in and out in
  /// [WarmTones.beckon], so it's plain it wants a finger on it.
  bool get wantsWarmth {
    final e = egg;
    return e != null && !e.hatching && e.warmth.wantsWarming;
  }

  /// How warm an egg being warmed looks, 0 to 1 ([EggWarmth.glow]); 0 for
  /// a bug or a hatching egg.
  double get _warmGlow {
    final e = egg;
    if (e == null || e.hatching) return 0;
    return e.warmth.glow;
  }

  static const glowColor = Palette.cream3;

  /// An egg's glow while it's warmed isn't the cream: it's the ring's own
  /// color ([WarmTones.of]), deepening as it fills and settling to gold.
  static const glowPulse = 1.6;
  static const glowFaint = 0.45, glowBright = 0.9;

  /// How opaque a warmed egg's glow is at an empty ring and a full one.
  static const warmFaint = 0.2, warmBright = 0.92;

  /// How much brighter its glow flares on a heartbeat.
  static const warmBeat = 0.3;
  double _glowTime = 0;

  /// How opaque its glow is now (0 when it isn't [shining]).
  double get glow {
    if (!shining) return 0;
    // Warmed, it glows as warm as its ring is full, brightening on each
    // heartbeat (more as it nears full), then its golden afterglow fades.
    final warm = _warmGlow;
    if (warm > 0 && !glowing && !ready && !(egg?.ready ?? false)) {
      final w = egg!.warmth;
      if (w.cooled >= 1) return warmBright * warm;
      final beat = reduceMotion ? 0.0 : w.pulse * (0.5 + 0.5 * w.beatStrength);
      return math.min(
        1.0,
        warmFaint + (warmBright - warmFaint) * warm + warmBeat * beat,
      );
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

  /// A bug [ready] to grow up glows gold, after v1's evolve glow, so it's
  /// plain it wants a tap: its outline in [readyColor], a soft golden halo
  /// behind it pulsing with the outline ([haloOf]) and gold stars
  /// twinkling round it ([sparkles], [sparkleAt]).
  static const readyColor = Palette.glow3;

  /// The halo's colors, middle to rim (soft light, so smooth).
  static const haloColors = [Palette.cream3, Palette.glow3, Palette.glow2];

  /// How big the halo is, as a share of its frame's longer side (its
  /// radius), and how much it swells with each pulse.
  static const haloSize = 0.58, haloSwell = 0.06;

  /// Where its halo centers (its frame's middle across, so a long baby's
  /// whole body is in it; [haloRise] of its height above its feet) and its
  /// radius: [haloSize] of its longer side, swelling with [glow].
  static ({ui.Offset middle, double radius}) haloOf({
    required ui.Size size,
    required ui.Offset foot,
    required double glow,
  }) {
    final k = ((glow - glowFaint) / (glowBright - glowFaint)).clamp(0.0, 1.0);
    final side = math.max(size.width, size.height);
    return (
      middle: ui.Offset(size.width / 2, foot.dy - size.height * haloRise),
      radius: side * (haloSize + haloSwell * k),
    );
  }

  static const haloRise = 0.42;

  void _renderReadyHalo(ui.Canvas canvas) {
    if (!ready || glowing || egg != null) return;
    final a = glow;
    if (a <= 0) return;
    final h = haloOf(size: stage.size, foot: stage.footFacing(facing), glow: a);
    canvas.drawCircle(
      h.middle,
      h.radius,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..shader = ui.Gradient.radial(
          h.middle,
          h.radius,
          [
            haloColors[0].withValues(alpha: 0.8 * a),
            haloColors[1].withValues(alpha: 0.5 * a),
            haloColors[2].withValues(alpha: 0),
          ],
          const [0, 0.45, 1],
        ),
    );
  }

  /// Where its stars twinkle, as shares of its halo's radius from its
  /// middle (right of it is facing's way), each on its own beat.
  static const sparkles = [
    ui.Offset(0.55, -0.6),
    ui.Offset(-0.7, -0.3),
    ui.Offset(0.7, 0.25),
    ui.Offset(-0.35, 0.45),
  ];

  /// How long one star's twinkle takes.
  static const sparkleCycle = 1.4;

  /// A star's arms at [time] seconds of glowing, for star [i]: 0 (gone)
  /// to 2 coarse pixels, then back; 1 always with Reduce Motion.
  static int sparkleAt(int i, double time, {bool reduceMotion = false}) {
    if (reduceMotion) return 1;
    final k = (time / sparkleCycle + i / sparkles.length) % 1;
    if (k < 0.15 || k >= 0.75) return 0;
    if (k < 0.3 || k >= 0.6) return 1;
    return 2;
  }

  void _renderReadySparkles(ui.Canvas canvas) {
    if (!ready || glowing || egg != null) return;
    const c = TerrariumArt.coarse * 1.0;
    final h = haloOf(
      size: stage.size,
      foot: stage.footFacing(facing),
      glow: glow,
    );
    final arm = ui.Paint()..color = readyColor;
    final heart = ui.Paint()..color = Palette.cream3;
    final side = facing == Facing.left ? -1.0 : 1.0;
    for (var i = 0; i < sparkles.length; i++) {
      final r = sparkleAt(i, _glowTime, reduceMotion: reduceMotion);
      if (r == 0) continue;
      final s = sparkles[i];
      final at = h.middle + ui.Offset(s.dx * side, s.dy) * stage.size.height;
      final x = (at.dx / c).roundToDouble() * c;
      final y = (at.dy / c).roundToDouble() * c;
      for (var k = 1; k <= r; k++) {
        for (final d in const [
          ui.Offset(1, 0),
          ui.Offset(-1, 0),
          ui.Offset(0, 1),
          ui.Offset(0, -1),
        ]) {
          canvas.drawRect(
            ui.Rect.fromLTWH(x + d.dx * k * c, y + d.dy * k * c, c, c),
            arm,
          );
        }
      }
      canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), heart);
    }
  }

  /// Its silhouette moved a coarse pixel each way (as its sheet is drawn),
  /// filled with [glowColor] at [glow]: its outline, once it's drawn over.
  void _renderGlow(ui.Canvas canvas) {
    final a = glow;
    if (a <= 0) return;
    canvas.saveLayer(
      (ui.Offset.zero & stage.size).inflate(TerrariumArt.coarse * 1.0),
      ui.Paint()
        ..colorFilter = ui.ColorFilter.mode(
          (_warmGlow > 0
                  ? WarmTones.of(egg!.warmth)
                  : wantsWarmth
                  ? WarmTones.beckon
                  : ready && !glowing
                  ? readyColor
                  : glowColor)
              .withValues(alpha: a),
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

  @override
  void render(ui.Canvas canvas) {
    final t = _popTime;
    final throb = reduceMotion ? 0.0 : (egg?.warmth.throb ?? 0);
    if (wander.tuck?.lyingDown ?? false) {
      // Lying in bed: its head on the pillow, its body foreshortened down
      // the mattress under where the covers go (`BedCovers`), which draws
      // its feet poking out at the foot.
      final s = bedShake;
      if (s != null) {
        canvas.save();
        BedPulse.apply(canvas, s, ui.Offset(x, y));
      }
      final body = _lyingSlot ?? slot;
      body.batch.renderPart(canvas, body, bodyPart, lyingBody);
      final part = headPart;
      slot.batch.renderPart(canvas, slot, part, part);
      if (s != null) canvas.restore();
      return;
    }
    if (t == null && throb <= 0) {
      _renderReadyHalo(canvas);
      _renderGlow(canvas);
      slot.render(canvas);
      _renderReadySparkles(canvas);
      return;
    }
    // Popping as it grows, or a held egg swelling on each heartbeat
    // ([EggWarmth.throb]), about its foot, its glow swelling with it.
    final k = t != null
        ? PlantSprite.squashAt(pop, t, popFrame)
        : (1 + EggWarmth.throbWide * throb, 1 + EggWarmth.throbTall * throb);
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
    if (t == null) _renderGlow(canvas);
    slot.render(canvas);
    canvas.restore();
  }

  @override
  void onRemove() {
    _dropLyingSlot();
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
  FootShadow get shadow {
    final s = high(critter.stage.shadow, lift + (stepping ? stepLift : 0));
    // On a bed, the bed's own shadow is under it.
    if (critter.wander.tuck?.onBed ?? false) {
      return FootShadow(
        halfWidth: s.halfWidth,
        halfHeight: s.halfHeight,
        offset: s.offset,
        steps: 0,
      );
    }
    return s;
  }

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
