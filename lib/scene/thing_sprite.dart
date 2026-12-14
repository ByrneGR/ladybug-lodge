import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/things.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';

/// A thing standing on its plot ([Thing]: the trampoline), lit in its
/// kind's [SpriteBatch] like a plant, on whole art pixels, hazed by the
/// row it stands on and sorted by it. Its frame follows what's on it: the
/// trampoline's leaf sags as a bug lands ([sag]).
class ThingSprite extends PositionComponent with DepthSorted {
  ThingSprite({
    required this.thing,
    required this.kind,
    required this.foot,
    required this.slot,
  }) {
    size = Vector2(kind.size.width, kind.size.height);
    final p = topLeft;
    position = Vector2(p.dx, p.dy);
    slot
      ..offset = p
      ..depth = SceneLight.depthOfRow(foot.dy);
    _show();
    updateDepth();
  }

  final Thing thing;
  final ThingKind kind;

  /// Where it stands: its plot's foot.
  final ui.Offset foot;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// Its canvas's top-left in the jar, on whole art pixels.
  ui.Offset get topLeft {
    final p = foot - kind.foot;
    return ui.Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
  }

  /// Where a bug's feet land on it, in the jar.
  ui.Offset get bounceAt => topLeft + kind.bounce;

  /// Whether its leaf is pressed down, a bug landing on it.
  bool get sag => _sag;
  bool _sag = false;
  set sag(bool to) {
    if (to == _sag) return;
    _sag = to;
    _show();
  }

  void _show() => slot.cell = kind.cellOf(_sag ? 'sag' : 'rest');

  @override
  double get footY => foot.dy;

  @override
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
