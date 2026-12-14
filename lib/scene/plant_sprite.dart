import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flame/components.dart';

import '../world/plants.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'sprout_burst.dart';
import 'terrarium_game.dart';

/// A plant standing on its plot of the moss bed, its foot on [foot]
/// (`MossBed.footOf`), in the depth-sorted band.
///
/// It's lit like the jar's art, through its stage's normal and occlusion
/// maps with the sprite light ramps, by its kind's [SpriteBatch] (every
/// plant of a kind and stage is lit in one pass), and drawn crisp from its
/// [slot]. The whole plant is one distance back for the haze ([hazeDepth]);
/// its haze map says how much of it each pixel takes (the outline less),
/// and it takes less of the haze's cool tint ([SceneLight.forSprites]). The
/// shadow it casts on the ground ([FootShadow]) is drawn into the art's
/// occlusion map and its soil patch's ([SoilPatchSprite]) by
/// `withFootShadows`, and redrawn when it grows.
///
/// Its kind's batch has a row of stages per color the kind comes in
/// ([PlantType.cellOf]); painted ([paintNext]), it shows its stage in the
/// next color and pops.
///
/// It's drawn grown to [shown], in stages (`PlantType.positionOf`), which
/// glides up toward how far it has really grown ([growToward]), a frame at
/// a time ([framesPerSecond], or faster to catch up within [glideTime]),
/// so the player sees it grow, after v1's mycena: each stage is drawn in
/// its kind's `growFrames`, from the stage to nearly the next. It starts
/// where the player last saw it (`Plant.seen`), so growth done while the
/// jar was closed plays when it opens, after a beat ([revealDelay]). As it
/// reaches a stage ([growTo]) its slot shows the new stage's cell and it
/// pops: a few frames of squash and stretch about its foot ([pop]), to
/// whole physical pixels, still crisp; the scene follows
/// (`TerrariumGame.plantGrew`). Watered, it's drawn growing at once to
/// where that watering will grow it (`Plant.wateredPosition`), short of the
/// next stage, after [soakDelay] (and after a seed's sprout). With Reduce Motion it's shown as grown at
/// once, without the pop.
///
/// Grown, it shows the bites out of it ([bitten]): its kind's bitten look
/// ([PlantType.lookOf]). Bitten ([eat]) or growing one back ([showBites]),
/// it pops too.
class PlantSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  PlantSprite({
    required Plant plant,
    required this.type,
    required Offset foot,
    required this.slot,
    Bitten bitten = Bitten.none,
  }) : _plant = plant, // ignore: prefer_initializing_formals
       // ignore: prefer_initializing_formals
       _bitten = bitten,
       // ignore: prefer_initializing_formals
       _foot = foot {
    size = Vector2(type.size.width, type.size.height);
    _shown = _goal = plant.seenPosition(type);
    _show();
    _place();
  }

  /// How far grown it's drawn, in stages (`PlantType.positionOf`): from
  /// its [stage] to just short of the next.
  double get shown => _shown;
  late double _shown;

  /// How far grown it really is, which [shown] glides up to.
  double get goal => _goal;
  late double _goal;

  /// How long it waits before it starts to glide ([growToward]'s delay).
  double _wait = 0;

  /// Whether it's still to be drawn grown to its [goal].
  bool get gliding => _shown < _goal;

  /// How many of its frames it grows through a second, at least: with a
  /// kind's 48 frames a stage and one watering a stage, a watering plays
  /// in about five seconds, smooth enough that it's plainly growing.
  static const framesPerSecond = 10.0;

  /// The longest a glide takes: further behind, it grows faster.
  static const glideTime = 7.0;

  /// How long after the jar opens the growth done while it was closed
  /// starts to play, so the player sees it as they left it first.
  static const revealDelay = 1.0;

  /// How much later each plant's starts than the one to its left.
  static const revealStagger = 0.6;

  /// How long after a watering (or a seed's sprouting) it starts to grow
  /// through that watering's frames.
  static const soakDelay = 0.5;

  /// Glides on to [goal] (how far it has really grown, in stages; never
  /// back), starting after [delay] seconds if it isn't gliding yet.
  void growToward(double goal, {double delay = 0}) {
    final last = (type.stages.length - 1).toDouble();
    final to = math.min(goal, last);
    if (to <= _goal) return;
    if (!gliding) _wait = delay;
    _goal = to;
  }

  /// Moves [shown] on by [dt] seconds toward [goal]: at most one stage at
  /// a time, so each one it reaches pops.
  void _glide(double dt) {
    if (_wait > 0) {
      _wait -= dt;
      if (_wait > 0) return;
      // What's left of the frame after the wait.
      dt = -_wait;
      _wait = 0;
    }
    final pace = math.max(
      framesPerSecond / type.growFrames,
      (_goal - _shown) / glideTime,
    );
    final reduce = game.reduceMotion;
    var next = reduce ? _goal : math.min(_goal, _shown + pace * dt);
    if (next >= stage + 1) {
      next = math.min(next, stage + 1.0);
      _shown = next;
      growTo(stage + 1, animate: !reduce);
      game.plantGrew(this);
    } else {
      final before = type.frameAt(_shown);
      _shown = next;
      if (type.frameAt(_shown) != before) _show();
    }
    if (!gliding) {
      _plant = _plant.copyWith(seen: type.growthOf(_shown));
      game.plantShowed(this);
    }
  }

  /// The bites out of it it shows (`Plant.bittenAt` as the jar last
  /// checked).
  Bitten get bitten => _bitten;
  Bitten _bitten;

  void _show() {
    final f = type.frameAt(_shown);
    slot.cell = type.cellOf(
      stage,
      color,
      _bitten,
      f.stage == stage ? f.frame : 0,
    );
  }

  /// Shows [now] (the bites out of it, as `Plant.bittenAt` says), popping
  /// if [animate] and it changed. Returns whether it changed.
  bool showBites(Bitten now, {bool animate = true}) {
    if (now == _bitten) return false;
    _bitten = now;
    _show();
    _popTime = animate ? 0 : null;
    return true;
  }

  /// It's eaten: it shows [eaten] (the same plant with a bite out of it,
  /// `Plant.eaten`) and its bites at [now], popping if [animate].
  void eat(Plant eaten, DateTime now, {bool animate = true}) {
    assert(eaten.plot == _plant.plot && eaten.type == _plant.type);
    _plant = eaten.copyWith(stage: math.max(eaten.stage, stage));
    showBites(_plant.bittenAt(type, now), animate: animate);
  }

  /// The plant it shows, at the stage it's grown to.
  Plant get plant => _plant;
  Plant _plant;

  /// Its stage now (an index into its type's stages).
  int get stage => _plant.stage;

  /// Its color now (an index into its type's colors).
  int get color => type.colorIndex(_plant.color);

  /// The name of its color.
  String get colorName => type.colors[color].name;

  final PlantType type;

  /// Where its foot stands, in art pixels.
  Offset get foot => _foot;
  final Offset _foot;

  void _place() {
    final topLeft = _foot - type.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    slot
      ..offset = topLeft
      ..depth = hazeDepth;
    updateDepth();
  }

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// The row of ground it stands on: its foot's.
  double get groundRow => foot.dy;

  /// One step of [Depth.of].
  static const step = 1 / 16;

  /// Its foot's row: a plant in front and its soil draw over one behind.
  @override
  double get footY => groundRow;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// ground it stands on. Its depth map
  /// is its haze map times this.
  double get hazeDepth => SceneLight.depthOfRow(groundRow);

  /// The pop when it grows: its width and height as shares of its canvas,
  /// about its foot (wide and low, then tall and thin, settling), each
  /// [popFrame] seconds apart; it eases smoothly from one to the next and
  /// back to its own size ([squashAt]).
  static const pop = [(1.2, 0.8), (0.86, 1.16), (1.06, 0.95), (0.98, 1.02)];
  static const popFrame = 0.12;

  double? _popTime;

  /// Whether it's popping from growing.
  bool get popping => _popTime != null;

  /// The pop's frame now ([pop]), or null when it's not popping.
  (double, double)? get popFrameNow {
    final t = _popTime;
    if (t == null) return null;
    return squashAt(pop, t, popFrame);
  }

  /// Where a squash and stretch through [keys] (widths and heights as
  /// shares of the canvas, [step] seconds apart) is [t] seconds in: eased
  /// in and out from each to the next, and from the last back to its own
  /// size (1, 1), so it moves smoothly however long each is held. Drawn to
  /// whole physical pixels ([popRect]), it stays crisp.
  static (double, double) squashAt(
    List<(double, double)> keys,
    double t,
    double step,
  ) {
    final at = (t / step).clamp(0.0, keys.length.toDouble());
    final i = at.floor().clamp(0, keys.length - 1);
    final (ax, ay) = keys[i];
    final (bx, by) = i + 1 < keys.length ? keys[i + 1] : (1.0, 1.0);
    final f = at - i;
    final e = f * f * (3 - 2 * f);
    return (ax + (bx - ax) * e, ay + (by - ay) * e);
  }

  /// Pops into the jar, just planted, if [animate] (not with Reduce
  /// Motion).
  void popIn({bool animate = true}) {
    if (animate) _popTime = 0;
  }

  /// Sprouts from its seed, just watered, if [animate] (not with Reduce
  /// Motion): hidden under the soil while it swells and cracks, then
  /// bursting up, short and squat to tall, and settling ([Sprouting]).
  void sprout({bool animate = true}) {
    _sproutTime = animate ? 0 : null;
  }

  double? _sproutTime;

  /// Whether it's sprouting, from the watering that sprouted it till it
  /// has risen.
  bool get sprouting => _sproutTime != null;

  /// Whether it's still under the soil, sprouting.
  bool get hiddenSprouting {
    final t = _sproutTime;
    return t != null && Sprouting.hiddenAt(t);
  }

  /// A step further along its sowing: it shows [next] (`Plant.sowStep`).
  /// A seed isn't drawn.
  void sow(Plant next) {
    assert(next.plot == _plant.plot && next.type == _plant.type);
    _plant = next;
  }

  /// Waters it: it shows [watered], the same plant watered just now
  /// (`Plant.watered`), at the stage it's at. A seed sprouts.
  void water(Plant watered) {
    assert(watered.plot == _plant.plot && watered.type == _plant.type);
    _plant = watered.copyWith(stage: math.max(watered.stage, stage));
  }

  /// Grows to [next] (a later stage; an earlier one is ignored: it only
  /// ever grows): its slot shows that stage, popping if [animate].
  /// Returns whether it grew.
  bool growTo(int next, {bool animate = true}) {
    if (next <= stage) return false;
    _plant = _plant.copyWith(stage: next, seen: type.growthTo(next));
    _shown = math.max(_shown, next.toDouble());
    _goal = math.max(_goal, _shown);
    _show();
    _popTime = animate ? 0 : null;
    return true;
  }

  /// Puts it in its kind's next color (back to the first after the last),
  /// popping if [animate]. Returns the new color.
  int paintNext({bool animate = true}) {
    final next = (color + 1) % type.colors.length;
    _plant = _plant.copyWith(color: next);
    _show();
    _popTime = animate ? 0 : null;
    return next;
  }

  /// Where a tap counts as on it, in art pixels: [drawn] (where its
  /// stage's painted pixels are on its canvas) and its soil patch, but at
  /// least [minTapSize] logical pixels each way at [zoom] logical pixels
  /// per art pixel, about their middle.
  Rect hitBox(Rect drawn, {double zoom = 1}) {
    final topLeft = _foot - type.foot;
    final patch = type.patch;
    final box = drawn
        .shift(topLeft)
        .expandToInclude((_foot - patch.foot) & patch.size);
    final least = minTapSize / zoom;
    return Rect.fromCenter(
      center: box.center,
      width: box.width < least ? least : box.width,
      height: box.height < least ? least : box.height,
    );
  }

  /// The least a finger needs, each way, in logical pixels (v1's).
  static const minTapSize = 44.0;

  /// Where the canvas is drawn in the jar with the pop frame [k] (its
  /// width and height shares), squashed and stretched about [foot] (the
  /// canvas's foot at [footOnCanvas]), its edges on whole physical pixels
  /// ([scale] to an art pixel), so it stays crisp.
  static Rect popRect({
    required Size size,
    required Offset footOnCanvas,
    required Offset foot,
    required (double, double) k,
    required int scale,
  }) {
    double snap(double v) => (v * scale).roundToDouble() / scale;
    final (sx, sy) = k;
    return Rect.fromLTRB(
      snap(foot.dx - footOnCanvas.dx * sx),
      snap(foot.dy - footOnCanvas.dy * sy),
      snap(foot.dx + (size.width - footOnCanvas.dx) * sx),
      snap(foot.dy + (size.height - footOnCanvas.dy) * sy),
    );
  }

  /// How far its top leans with the breeze now, art pixels (right is
  /// positive): it springs toward [leanMax] times the gust where it stands
  /// (`Breeze.gustAt`) and back, overshooting a little, as a stem would.
  double get lean => _lean;
  double _lean = 0;
  double _leanSpeed = 0;

  /// How far a gust leans a plant's top at its strongest, art pixels.
  static const leanMax = 1.6;

  /// The lean's spring: how stiff, and how damped.
  static const leanStiffness = 26.0;
  static const leanDamping = 4.5;

  void _sway(double dt) {
    if (game.reduceMotion || !game.isLoaded) {
      _lean = _leanSpeed = 0;
      return;
    }
    final target = leanMax * game.breeze.gustAt(_foot);
    // A few small steps, so a long frame doesn't fling it.
    final n = (dt / (1 / 120)).ceil().clamp(1, 8);
    final h = dt / n;
    for (var i = 0; i < n; i++) {
      final accel = leanStiffness * (target - _lean) - leanDamping * _leanSpeed;
      _leanSpeed += accel * h;
      _lean += _leanSpeed * h;
    }
  }

  /// How far the row [row] of its canvas is drawn aside when its top leans
  /// [lean]: nothing at its foot, the most at its top, bending more toward
  /// the top, to whole physical pixels ([scale] to an art pixel).
  static double leanOfRow({
    required double row,
    required double footRow,
    required double lean,
    required int scale,
  }) {
    if (footRow <= 0) return 0;
    final h = ((footRow - row) / footRow).clamp(0.0, 1.0);
    return (lean * math.pow(h, 1.6) * scale).roundToDouble() / scale;
  }

  @override
  void update(double dt) {
    _sway(dt);
    if (gliding && !_plant.isSeed && !sprouting) _glide(dt);
    final s = _sproutTime;
    if (s != null) {
      final next = s + dt;
      _sproutTime = next >= Sprouting.risen || game.reduceMotion ? null : next;
    }
    final t = _popTime;
    if (t == null) return;
    final next = t + dt;
    _popTime = next >= pop.length * popFrame || game.reduceMotion ? null : next;
  }

  @override
  void render(ui.Canvas canvas) {
    if (_plant.isSeed || hiddenSprouting) return;
    final s = _sproutTime;
    final k = (s == null ? null : Sprouting.riseAt(s)) ?? popFrameNow;
    if (k == null) return _renderLeaning(canvas);
    final r = popRect(
      size: type.size,
      footOnCanvas: type.foot,
      foot: foot,
      k: k,
      scale: game.fit?.scale ?? 1,
    );
    canvas
      ..save()
      ..translate(r.left - x, r.top - y)
      ..scale(r.width / width, r.height / height);
    slot.render(canvas);
    canvas.restore();
  }

  /// Draws it leaning with the breeze ([lean]): its rows slid aside in
  /// bands, each by its [leanOfRow], so it bends from its foot.
  void _renderLeaning(ui.Canvas canvas) {
    final scale = game.fit?.scale ?? 1;
    final footRow = type.foot.dy;
    if (leanOfRow(row: 0, footRow: footRow, lean: _lean, scale: scale) == 0) {
      return slot.render(canvas);
    }
    final w = type.size.width, rows = type.size.height.toInt();
    var start = 0;
    var shift = leanOfRow(row: 0, footRow: footRow, lean: _lean, scale: scale);
    for (var r = 1; r <= rows; r++) {
      final next = r == rows
          ? double.nan
          : leanOfRow(
              row: r.toDouble(),
              footRow: footRow,
              lean: _lean,
              scale: scale,
            );
      if (next == shift) continue;
      final part = ui.Rect.fromLTWH(0, start.toDouble(), w, (r - start) * 1.0);
      slot.batch.renderPart(
        canvas,
        slot,
        part,
        part.shift(ui.Offset(shift, 0)),
      );
      start = r;
      shift = next;
    }
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}

/// The soil patch a plant stands in ([SoilPatch]): lit like the plant
/// (the same haze, the sprite ramps), sorted one step behind it, so the
/// stems stand in it and it still draws over the hill it's dug into. Its
/// batch has a cell per stage of the plant, each with that stage's shadow
/// drawn in: it shows the plant's.
class SoilPatchSprite extends PositionComponent with DepthSorted {
  SoilPatchSprite({required this.plant, required this.slot}) {
    final patch = plant.type.patch;
    size = Vector2(patch.size.width, patch.size.height);
    follow();
  }

  final PlantSprite plant;

  /// Where it's lit, in its batch (one per patch and kind of plant, a cell
  /// per stage: the plant's shadow is drawn into each cell's occlusion;
  /// then a row of them wet).
  final SpriteSlot slot;

  /// Whether its soil is wet (the plant's been watered and it hasn't
  /// dried): it shows its wet cell, darker ([SoilPatch.wet]).
  bool get wet => _wet;
  bool _wet = false;
  set wet(bool value) {
    if (value == _wet) return;
    _wet = value;
    follow();
  }

  /// Stands where the plant stands now, showing its shadow at its stage.
  void follow() {
    final topLeft = plant.foot - plant.type.patch.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    slot
      ..cell = plant.stage + (_wet ? plant.type.stages.length : 0)
      ..offset = topLeft
      ..depth = plant.hazeDepth;
    updateDepth();
  }

  @override
  double get footY => plant.footY - PlantSprite.step;

  /// A seed's soil shows from its first scoop (`Plant.sowing`), its hole
  /// and mound drawn on it (`SowingSprite`).
  @override
  void render(ui.Canvas canvas) {
    if (plant.plant.sowing == 0) return;
    slot.render(canvas);
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
