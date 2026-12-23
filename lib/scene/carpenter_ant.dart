import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import '../world/build_visit.dart';
import '../world/ladder_trip.dart';
import '../world/plants.dart';
import '../world/things.dart';
import 'depth.dart';
import 'ground_mark.dart';
import 'headlamp_light.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';

/// A carpenter ant come to build [thing] (two come, `TerrariumGame.builderIds`):
/// carrying the ladder in and out on its [trip] ([LadderTrip], which has it
/// while it [holds] it) and in between on its [visit] ([BuildVisit]): lit
/// in its own [SpriteBatch] like a critter, drawn at its feet to the
/// nearest physical pixel so it glides, sorted and hazed by the row it
/// stands on (on the ladder, just in front of it: `BuildVisit.sortY`). Its
/// [shadow] goes on the ground under it (none on the ladder). Gone once
/// its visit is done and its trip's over.
class CarpenterAnt extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame>
    implements ShadowedVisitor, HeadlampWearer {
  CarpenterAnt({
    required this.kind,
    required this.visit,
    required this.thing,
    required this.slot,
    this.trip,
    this.index = 0,
    this.headlamp = false,
  }) {
    size = Vector2(kind.size.width, kind.size.height);
    _place();
  }

  @override
  final VisitorKind kind;
  final BuildVisit visit;

  /// The ladder's trip in and out (none: it comes and goes by its visit
  /// alone), and which of the pair it is on it (0, Randy, at its foot).
  final LadderTrip? trip;
  final int index;

  @override
  final bool headlamp;

  /// Where the trip has it, if it has it now.
  AntPose? get held =>
      trip?.hold(index, waiting: visit.waiting, done: visit.done);

  /// Its feet now.
  @override
  ui.Offset get at => held?.at ?? visit.at;

  /// Whether it faces left.
  @override
  bool get left => held?.left ?? visit.left;

  @override
  String get frame => held?.frame ?? visit.frame;

  @override
  double get shown => held != null ? 1 : visit.opacity;

  /// How much its shadow shows: none while it's on the ladder, off the
  /// ground.
  @override
  double get shadowShare => climbing || (held == null && visit.overRim)
      ? 0
      : held != null
      ? 1
      : visit.opacity;

  /// Whether it's on the ladder, climbing.
  bool get climbing => held == null && visit.climbing;

  /// Whether it's gone: its visit done and its trip over.
  bool get gone => visit.done && (trip?.gone ?? true);

  /// What it's building.
  final Thing thing;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// Its shadow on the ground.
  late final shadow = VisitorShadow(this);

  /// Its headlamp's light, if it has one on.
  late final light = headlamp ? HeadlampLight(this) : null;

  /// Its feet, to the nearest physical pixel.
  @override
  ui.Offset get physicalAt {
    final scale = game.isMounted ? (game.fit?.scale ?? 1) : 1;
    final a = at;
    final lift = held == null ? visit.lift : 0.0;
    return ui.Offset(
      (a.dx * scale).roundToDouble() / scale,
      ((a.dy - lift) * scale).roundToDouble() / scale,
    );
  }

  void _place() {
    final p = isMounted ? physicalAt : at;
    final topLeft = p - kind.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    slot
      ..cell = kind.cellOf(frame, left: left, headlamp: headlamp)
      ..offset = topLeft
      ..depth = SceneLight.depthOfRow(at.dy);
    updateDepth();
  }

  @override
  double get footY => held?.sortY ?? visit.sortY;

  @override
  void onMount() {
    super.onMount();
    parent?.add(shadow);
    if (light case final light?) parent?.add(light);
  }

  @override
  void update(double dt) {
    visit.update(dt);
    if (gone) {
      removeFromParent();
      return;
    }
    _place();
  }

  @override
  void render(ui.Canvas canvas) {
    final o = shown;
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
    light?.removeFromParent();
    slot.remove();
    super.onRemove();
  }
}

/// A visitor that casts a [VisitorShadow]: a carpenter ant building or
/// moving a thing in.
abstract interface class ShadowedVisitor {
  VisitorKind get kind;

  /// Its feet on the ground.
  ui.Offset get at;
  bool get left;

  /// How much of its shadow shows, 0 to 1.
  double get shadowShare;
}

/// A carpenter ant's shadow: an oval on the ground under it, like a
/// critter's (`CritterShadow`), drawn into the art's contact shadows, on
/// the coarse grid, fading with it.
class VisitorShadow extends PositionComponent
    with DepthSorted
    implements GroundMark {
  VisitorShadow(this.ant);

  final ShadowedVisitor ant;

  FootShadow get _shadow {
    final s = ant.kind.shadow;
    return FootShadow(
      halfWidth: s.halfWidth,
      halfHeight: s.halfHeight,
      offset: ui.Offset(ant.left ? -s.offset.dx : s.offset.dx, s.offset.dy),
      steps: s.steps * _fade,
    );
  }

  double get _fade => ant.shadowShare;

  ui.Offset get feet => ui.Offset(
    TerrariumArt.snapCoarse(ant.at.dx),
    TerrariumArt.snapCoarse(ant.at.dy),
  );

  @override
  double get footY => ant.at.dy - 1 / 16;

  @override
  Object get look => (feet, _fade, ant.left, priority);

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
