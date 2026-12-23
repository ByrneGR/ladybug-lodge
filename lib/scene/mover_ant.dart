import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/move_in.dart';
import '../world/things.dart';
import 'carpenter_ant.dart';
import 'depth.dart';
import 'headlamp_light.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';

/// A carpenter ant moving a light thing in (`ThingKind.delivered`): where
/// its [move] has it ([MoveIn.pose], ant [index]: 0 Randy, 1 Chip), lit
/// in its kind's batch like a builder, drawn at its feet to the nearest
/// physical pixel, sorted and hazed by its row, its [shadow] on the ground
/// under it (fainter as it hops). The game runs the move
/// (`TerrariumGame.update`, before anything is placed by it); it goes once
/// the move's over.
class MoverAnt extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame>
    implements ShadowedVisitor, HeadlampWearer {
  MoverAnt({
    required this.kind,
    required this.move,
    required this.index,
    required this.slot,
    this.headlamp = false,
  }) {
    size = Vector2(kind.size.width, kind.size.height);
    _place();
  }

  @override
  final VisitorKind kind;
  final MoveIn move;
  final int index;

  @override
  final bool headlamp;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  late final shadow = VisitorShadow(this);

  /// Its headlamp's light, if it has one on.
  late final light = headlamp ? HeadlampLight(this) : null;

  MoverPose get _pose => move.pose(index);

  @override
  ui.Offset get at => _pose.at;

  @override
  bool get left => _pose.left;

  @override
  String get frame => _pose.frame;

  @override
  double get shown => 1;

  /// How far up it's drawn over its feet, art pixels.
  double get lift => _pose.lift;

  @override
  double get shadowShare => (1 - lift / MoveIn.hopHeight).clamp(0.0, 1.0);

  @override
  ui.Offset get physicalAt {
    final scale = game.isMounted ? (game.fit?.scale ?? 1) : 1;
    final p = _pose;
    return ui.Offset(
      (p.at.dx * scale).roundToDouble() / scale,
      ((p.at.dy - p.lift) * scale).roundToDouble() / scale,
    );
  }

  void _place() {
    final p = _pose;
    final topLeft = (isMounted ? physicalAt : p.at) - kind.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    slot
      ..cell = kind.cellOf(p.frame, left: p.left, headlamp: headlamp)
      ..offset = topLeft
      ..depth = SceneLight.depthOfRow(p.at.dy);
    updateDepth();
  }

  @override
  double get footY => _pose.sortY;

  @override
  void onMount() {
    super.onMount();
    parent?.add(shadow);
    if (light case final light?) parent?.add(light);
  }

  @override
  void update(double dt) {
    if (move.gone) {
      removeFromParent();
      return;
    }
    _place();
  }

  @override
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    shadow.removeFromParent();
    light?.removeFromParent();
    slot.remove();
    super.onRemove();
  }
}
