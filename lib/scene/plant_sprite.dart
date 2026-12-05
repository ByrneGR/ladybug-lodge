import 'dart:ui' as ui;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flame/components.dart';

import '../world/plants.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';

/// A plant standing on its squares of the moss bed, its foot on [foot]
/// (`MossBed.footOf`, nudged by `Nestling`), in the depth-sorted band.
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
/// When it grows while the jar is open ([growTo]), its slot shows the new
/// stage's cell and it pops: a few frames of squash and stretch about its
/// foot ([pop]), to whole physical pixels, still crisp. With Reduce Motion
/// it just changes.
class PlantSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  PlantSprite({
    required Plant plant,
    required this.type,
    required TerrariumMap map,
    required this.foot,
    required this.slot,
  }) : hill = switch (map.bed.level(plant.cell.level).hill) {
         final id? => map.occluder(id),
         null => null,
       },
       _plant = plant {
    final topLeft = foot - type.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    size = Vector2(type.size.width, type.size.height);
    slot
      ..cell = plant.stage
      ..offset = topLeft
      ..depth = hazeDepth;
    updateDepth();
  }

  /// The plant it shows, at the stage it's grown to.
  Plant get plant => _plant;
  Plant _plant;

  /// Its stage now (an index into its type's stages).
  int get stage => _plant.stage;

  final PlantType type;

  /// Where its foot stands, in art pixels.
  final Offset foot;

  /// The hill whose top its level is on, or null on the open floor.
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
  /// that hill (whose front would otherwise cover it), behind anything
  /// standing further forward. Two steps, so its soil patch fits between.
  /// Plants on one hill tie: the scene adds them back to front by foot, so
  /// the one in front draws over its neighbor.
  @override
  double get footY => onHill ? groundRow + 2 * step : groundRow;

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

  /// Grows to [next] (a later stage; an earlier one is ignored: it only
  /// ever grows): its slot shows that stage, popping if [animate].
  /// Returns whether it grew.
  bool growTo(int next, {bool animate = true}) {
    if (next <= stage) return false;
    _plant = _plant.copyWith(stage: next);
    slot.cell = next;
    _popTime = animate ? 0 : null;
    return true;
  }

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
    final topLeft = plant.foot - patch.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    size = Vector2(patch.size.width, patch.size.height);
    slot
      ..cell = plant.stage
      ..offset = topLeft
      ..depth = plant.hazeDepth;
    updateDepth();
  }

  final PlantSprite plant;

  /// Where it's lit, in its batch (one per patch and kind of plant, a cell
  /// per stage: the plant's shadow is drawn into each cell's occlusion).
  final SpriteSlot slot;

  /// Shows the plant's shadow at its stage now.
  void follow() => slot.cell = plant.stage;

  @override
  double get footY => plant.footY - PlantSprite.step;

  @override
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
