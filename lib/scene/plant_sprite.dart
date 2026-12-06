import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flame/components.dart';

import '../world/plants.dart';
import '../world/soil_drape.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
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
/// When it grows while the jar is open ([growTo]), its slot shows the new
/// stage's cell and it pops: a few frames of squash and stretch about its
/// foot ([pop]), to whole physical pixels, still crisp. With Reduce Motion
/// it just changes.
///
/// Grown, it shows the bites out of it ([bitten]): its kind's bitten look
/// ([PlantType.lookOf]). Bitten ([eat]) or growing one back ([showBites]),
/// it pops too.
class PlantSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  PlantSprite({
    required Plant plant,
    required this.type,
    required TerrariumMap map,
    required Offset foot,
    required this.slot,
    Bitten bitten = Bitten.none,
  }) : hill = switch (map.bed.plot(plant.plot).hill) {
         final id? => map.occluder(id),
         null => null,
       },
       _onHillRow = switch (map.bed.plot(plant.plot).hill) {
         final id? => map.standingRow(
           map.occluder(id),
           foot.dy,
           TerrariumMap.plantSteps,
         ),
         null => null,
       },
       _plant = plant,
       // ignore: prefer_initializing_formals
       _bitten = bitten,
       // ignore: prefer_initializing_formals
       _foot = foot {
    size = Vector2(type.size.width, type.size.height);
    _show();
    _place();
  }

  /// The bites out of it it shows (`Plant.bittenAt` as the jar last
  /// checked).
  Bitten get bitten => _bitten;
  Bitten _bitten;

  void _show() => slot.cell = type.cellOf(stage, color, _bitten);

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

  /// The row it sorts by on its hill's top ([TerrariumMap.standingRow]),
  /// or null on the open floor.
  final double? _onHillRow;

  /// The hill whose top its plot is on, or null on the open floor.
  final Occluder? hill;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// The row of ground it stands on: the `baseY` of its [hill], or its
  /// foot's own row on the open floor.
  double get groundRow => hill?.baseY ?? foot.dy;

  /// Whether it's on a hill's top.
  bool get onHill => hill != null;

  /// One step of [Depth.of].
  static const step = 1 / 16;

  /// On the open floor, its foot's row; on a hill's top, just in front of
  /// that hill (whose front would otherwise cover it), then by its foot's
  /// row among what stands there, as critters on the hilltop do
  /// ([TerrariumMap.standingRow]): a plant in front and its soil draw over
  /// one behind, and a critter beside it eating draws over it.
  @override
  double get footY => _onHillRow ?? groundRow;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// ground it stands on, so it hazes like the hill under it. Its depth map
  /// is its haze map times this.
  double get hazeDepth => SceneLight.depthOfRow(groundRow);

  /// The pop when it grows: each frame's width and height as shares of its
  /// canvas, about its foot (wide and low, then tall and thin, settling),
  /// each held [popFrame] seconds.
  static const pop = [(1.2, 0.8), (0.86, 1.16), (1.06, 0.95), (0.98, 1.02)];
  static const popFrame = 0.07;

  double? _popTime;

  /// Whether it's popping from growing.
  bool get popping => _popTime != null;

  /// The pop's frame now ([pop]), or null when it's not popping.
  (double, double)? get popFrameNow {
    final t = _popTime;
    if (t == null) return null;
    return pop[(t / popFrame).floor().clamp(0, pop.length - 1)];
  }

  /// Pops into the jar, just planted, if [animate] (not with Reduce
  /// Motion).
  void popIn({bool animate = true}) {
    if (animate) _popTime = 0;
  }

  /// Waters it: it shows [watered], the same plant watered just now
  /// (`Plant.watered`), at the stage it's at.
  void water(Plant watered) {
    assert(watered.plot == _plant.plot && watered.type == _plant.type);
    _plant = watered.copyWith(stage: math.max(watered.stage, stage));
  }

  /// Grows to [next] (a later stage; an earlier one is ignored: it only
  /// ever grows): its slot shows that stage, popping if [animate].
  /// Returns whether it grew.
  bool growTo(int next, {bool animate = true}) {
    if (next <= stage) return false;
    _plant = _plant.copyWith(stage: next);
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

  @override
  void update(double dt) {
    final t = _popTime;
    if (t == null) return;
    final next = t + dt;
    _popTime = next >= pop.length * popFrame || game.reduceMotion ? null : next;
  }

  @override
  void render(ui.Canvas canvas) {
    final k = popFrameNow;
    if (k == null) return slot.render(canvas);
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

  /// How it lies on the ground under it ([SoilDrape]): set by the scene
  /// each time it moves; null draws it as painted.
  SoilDrape? drape;

  /// The seed for its [drape]'s pattern: its planting's plot.
  int get drapeSeed => SoilDrape.seedOf(plant.plant.plot);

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

  @override
  void render(ui.Canvas canvas) {
    final d = drape;
    if (d == null) return slot.render(canvas);
    // Its pieces are in its sprite's pixels, [SoilPatch.density] to an art
    // pixel.
    final k = 1 / plant.type.patch.density;
    for (final (from, to) in d.pieces) {
      final dst = ui.Rect.fromLTRB(
        to.left * k,
        to.top * k,
        to.right * k,
        to.bottom * k,
      );
      slot.batch.renderPart(canvas, slot, from, dst);
    }
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
