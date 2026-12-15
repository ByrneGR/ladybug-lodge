import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';

/// The bamboo ladder the jar's visitors (the carpenter ants) climb in and
/// out by: it stands on the floor beside the planter, at the side nearer
/// where they're going, and leans on its side rim just over its front
/// corner, clear of the tool bar. It faces us, so its rungs read and an ant
/// climbs it with its back to us. Drawn by `art/source/draw_ladder.py`
/// (keep [size], [origin], [foot], [top], [rung] and [rungs] in step with
/// its `SIZE`, `ORIGIN`, `FOOT`, `TOP`, `RUNG` and `RUNGS`; a test checks
/// the rungs), its maps by `art/pipeline/build_visitors.py`: a frame for
/// the left side, then it mirrored for the right.
abstract final class Ladder {
  static const sheet = 'visitors/ladder.png';
  static const normal = 'visitors/ladder_normal.png';
  static const occlusion = 'visitors/ladder_occlusion.png';
  static const haze = 'visitors/ladder_haze.png';

  static const size = ui.Size(50, 106);

  /// Its canvas's top-left in the jar, beside the left side.
  static const origin = ui.Offset(-25, 536);

  /// Its middle line's foot, on the floor, and top, on the rim, beside the
  /// left side: where a climbing ant's feet start and step off.
  static const foot = ui.Offset(-6, 638);
  static const top = ui.Offset(4, 548);

  /// How far apart its rungs are, in rows, and how many: a climbing ant's
  /// feet stop on each, the top one at the rim.
  static const rung = 9.0;
  static const rungs = 10;

  /// The row it sorts by: just behind an ant on its foot's row, so one
  /// climbing it or walking past its foot is in front of it.
  static const sortRow = 637.0;

  /// [p] beside the left side, beside the right instead if not [left]:
  /// mirrored across the art's middle.
  static ui.Offset sideOf(ui.Offset p, {required bool left}) =>
      left ? p : ui.Offset(TerrariumArt.size.width - p.dx, p.dy);

  /// How long it takes to fade in as the visitors come and out once
  /// they've gone, seconds.
  static const fadeTime = 0.4;
}

/// The [Ladder] beside the planter's left side, or its right if not
/// [left], lit in its own batch like a thing, on whole art pixels, sorted
/// by its foot ([Ladder.sortRow]). It fades in as it's put
/// up and out once it's [putAway] (at once with [still], Reduce Motion),
/// then goes.
class LadderSprite extends PositionComponent with DepthSorted {
  LadderSprite({required this.left, required this.slot, this.still = false}) {
    size = Vector2(Ladder.size.width, Ladder.size.height);
    final p = topLeft;
    position = Vector2(p.dx, p.dy);
    slot
      ..cell = left ? 0 : 1
      ..offset = p
      ..depth = SceneLight.depthOfRow(Ladder.sortRow);
    updateDepth();
  }

  /// Whether it's beside the planter's left side.
  final bool left;

  /// Where it's lit, in its batch.
  final SpriteSlot slot;

  /// Whether it shows at once (Reduce Motion).
  final bool still;

  /// Where a climbing ant's feet start, on the floor, and step off, on
  /// the rim.
  ui.Offset get foot => Ladder.sideOf(Ladder.foot, left: left);
  ui.Offset get top => Ladder.sideOf(Ladder.top, left: left);

  /// Its canvas's top-left in the jar.
  ui.Offset get topLeft => left
      ? Ladder.origin
      : ui.Offset(
          TerrariumArt.size.width - Ladder.origin.dx - Ladder.size.width,
          Ladder.origin.dy,
        );

  /// How much of it shows, 0 to 1.
  double get opacity => _opacity;
  late double _opacity = still ? 1 : 0;

  /// Whether it's being taken down.
  bool get goingAway => _away;
  bool _away = false;

  /// The visitors have gone: it fades out and goes.
  void putAway() => _away = true;

  @override
  double get footY => Ladder.sortRow;

  @override
  void update(double dt) {
    final step = still ? 1.0 : dt / Ladder.fadeTime;
    _opacity = (_opacity + (_away ? -step : step)).clamp(0.0, 1.0);
    if (_away && _opacity <= 0) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    if (_opacity <= 0) return;
    if (_opacity >= 1) return slot.render(canvas);
    canvas.saveLayer(
      null,
      ui.Paint()..color = ui.Color.fromARGB((_opacity * 255).round(), 0, 0, 0),
    );
    slot.render(canvas);
    canvas.restore();
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
