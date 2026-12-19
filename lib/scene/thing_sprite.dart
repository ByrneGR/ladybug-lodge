import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/things.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';

/// A thing standing on its plot ([Thing]: the trampoline), lit in its
/// kind's [SpriteBatch] like a plant, on whole art pixels, hazed by the
/// row it stands on and sorted by it. Its frame follows what's on it: the
/// trampoline's leaf sags as a bug lands ([sag]). While the carpenter ants
/// builds it, it shows its build frames ([building]), and once built it
/// pops ([pop], as a plant does).
class ThingSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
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
  ui.Offset get bounceAt => topLeft + (kind.bounce ?? kind.foot);

  /// Whether its leaf is pressed down, a bug landing on it.
  bool get sag => _sag;
  bool _sag = false;
  set sag(bool to) {
    if (to == _sag) return;
    _sag = to;
    _show();
  }

  /// The build frame it shows while being built (`build0`, ...), or null
  /// once it's built.
  String? get building => _building;
  String? _building;
  set building(String? to) {
    if (to == _building) return;
    _building = to;
    _show();
  }

  void _show() => slot.cell = kind.cellOf(_building ?? (_sag ? 'sag' : 'rest'));

  /// How far aside it's drawn, whole art pixels: it wobbles springing
  /// into place as the carpenter ants build it.
  int get wobble => _wobble;
  int _wobble = 0;
  set wobble(int to) {
    if (to == _wobble) return;
    _wobble = to;
    final p = topLeft + ui.Offset(to.toDouble(), 0);
    position = Vector2(p.dx, p.dy);
    slot.offset = p;
  }

  double? _popTime;

  /// Whether it's popping, just built.
  bool get popping => _popTime != null;

  /// Pops, just built: a squash and stretch about its foot
  /// (`PlantSprite.pop`).
  void pop() => _popTime = 0;

  @override
  void update(double dt) {
    final t = _popTime;
    if (t == null) return;
    final next = t + dt;
    _popTime =
        next >= PlantSprite.pop.length * PlantSprite.popFrame ||
            game.reduceMotion
        ? null
        : next;
  }

  @override
  double get footY => foot.dy;

  @override
  void render(ui.Canvas canvas) {
    final t = _popTime;
    if (t == null) return slot.render(canvas);
    final k = PlantSprite.squashAt(PlantSprite.pop, t, PlantSprite.popFrame);
    final r = PlantSprite.popRect(
      size: kind.size,
      footOnCanvas: kind.foot,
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
