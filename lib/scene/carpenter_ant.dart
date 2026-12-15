import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import '../world/build_visit.dart';
import '../world/plants.dart';
import '../world/things.dart';
import 'depth.dart';
import 'ground_mark.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';

/// A carpenter ant come to build [thing] (two come, `TerrariumGame.builderIds`) ([BuildVisit]): lit in its own
/// [SpriteBatch] like a critter, drawn at its feet to the nearest physical
/// pixel so it glides, sorted and hazed by the row it stands on (on the
/// ladder, just in front of it: `BuildVisit.sortY`). Its [shadow] goes on
/// the ground under it (none on the ladder). Gone once its visit is done.
class CarpenterAnt extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  CarpenterAnt({
    required this.kind,
    required this.visit,
    required this.thing,
    required this.slot,
  }) {
    size = Vector2(kind.size.width, kind.size.height);
    _place();
  }

  final VisitorKind kind;
  final BuildVisit visit;

  /// What it's building.
  final Thing thing;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// Its shadow on the ground.
  late final shadow = VisitorShadow(this);

  /// Its feet, to the nearest physical pixel.
  ui.Offset get physicalAt {
    final scale = game.isMounted ? (game.fit?.scale ?? 1) : 1;
    final a = visit.at;
    return ui.Offset(
      (a.dx * scale).roundToDouble() / scale,
      ((a.dy - visit.lift) * scale).roundToDouble() / scale,
    );
  }

  void _place() {
    final p = isMounted ? physicalAt : visit.at;
    final topLeft = p - kind.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    slot
      ..cell = kind.cellOf(visit.frame, left: visit.left)
      ..offset = topLeft
      ..depth = SceneLight.depthOfRow(visit.at.dy);
    updateDepth();
  }

  @override
  double get footY => visit.sortY;

  @override
  void onMount() {
    super.onMount();
    parent?.add(shadow);
  }

  @override
  void update(double dt) {
    visit.update(dt);
    if (visit.done) {
      removeFromParent();
      return;
    }
    _place();
  }

  @override
  void render(ui.Canvas canvas) {
    final o = visit.opacity;
    if (o <= 0) return;
    if (o >= 1) return slot.render(canvas);
    canvas.saveLayer(
      null,
      ui.Paint()..color = ui.Color.fromARGB((o * 255).round(), 0, 0, 0),
    );
    slot.render(canvas);
    canvas.restore();
  }

  @override
  void onRemove() {
    shadow.removeFromParent();
    slot.remove();
    super.onRemove();
  }
}

/// A carpenter ant's shadow: an oval on the ground under it, like a
/// critter's (`CritterShadow`), drawn into the art's contact shadows, on
/// the coarse grid, fading with it.
class VisitorShadow extends PositionComponent
    with DepthSorted
    implements GroundMark {
  VisitorShadow(this.ant);

  final CarpenterAnt ant;

  FootShadow get _shadow {
    final s = ant.kind.shadow;
    return FootShadow(
      halfWidth: s.halfWidth,
      halfHeight: s.halfHeight,
      offset: ui.Offset(
        ant.visit.left ? -s.offset.dx : s.offset.dx,
        s.offset.dy,
      ),
      steps: s.steps * _fade,
    );
  }

  /// How much of it shows: none while it's on the ladder, off the ground.
  double get _fade => ant.visit.climbing ? 0 : ant.visit.opacity;

  ui.Offset get feet => ui.Offset(
    TerrariumArt.snapCoarse(ant.visit.at.dx),
    TerrariumArt.snapCoarse(ant.visit.at.dy),
  );

  @override
  double get footY => ant.visit.at.dy - 1 / 16;

  @override
  Object get look => (feet, _fade, ant.visit.left, priority);

  @override
  ui.Rect get area {
    final b = _shadow.boundsAt(feet);
    return ui.Rect.fromLTRB(
      b.left.floorToDouble(),
      b.top.floorToDouble(),
      b.right.ceilToDouble(),
      b.bottom.ceilToDouble(),
    );
  }

  @override
  void paint(ui.Canvas canvas) {
    final shadow = _shadow;
    if (shadow.steps <= 0) return;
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
}
