import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import '../world/ladder_trip.dart';
import 'depth.dart';
import 'ground_mark.dart';
import 'rake_marks.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';

/// The bamboo ladder the jar's visitors (the carpenter ants) climb in and
/// out by: they carry it in and out ([LadderTrip]), and it stands on the
/// floor beside the planter, at the side nearer where they're going, and
/// leans on its side rim just over its front corner, clear of the tool
/// bar: it stands just off the planter, slanting in to it, its top rung at
/// the rim and its near rail's tip resting on the moss's edge
/// ([restsOn], with a [LadderShadow] under it). It faces us, so its rungs
/// read and an ant climbs it with its back to us, then steps over the rim
/// onto the moss ([stepOver]). Drawn by `art/source/draw_ladder.py` (keep [size], [anchor],
/// [frames], [foot], [top], [rung] and [rungs] in step with its `SIZE`,
/// `ANCHOR`, `FRAMES`, `FOOT`, `TOP`, `RUNG` and `RUNGS`; a test checks the
/// rungs), its maps by `art/pipeline/build_visitors.py`: its frames beside
/// the left side, then a row of them mirrored for the right.
abstract final class Ladder {
  static const sheet = 'visitors/ladder.png';
  static const normal = 'visitors/ladder_normal.png';
  static const occlusion = 'visitors/ladder_occlusion.png';
  static const haze = 'visitors/ladder_haze.png';

  /// Each frame's canvas, and where its foot is on it.
  static const size = ui.Size(56, 200);
  static const anchor = ui.Offset(22, 103);

  /// Its frames: swinging up from lying (carried, it's `raise0`), then
  /// tipping onto the rim and leaning on it.
  static final frames = [
    for (var k = 0; k < LadderTrip.raises; k++) 'raise$k',
    'lean',
    'up',
  ];

  /// Its middle line's foot, on the floor, and top, on the rim, beside the
  /// left side: where a climbing ant's feet start and step off.
  static const foot = ui.Offset(-13, 640);
  static const top = ui.Offset(-3, 550);

  /// Where an ant steps over the rim to, from [top]: onto the moss, clear
  /// of the ladder.
  static const stepOver = ui.Offset(16, 2);

  /// Where its near rail's tip rests, on the moss's edge just over the rim
  /// (`RAILS` and `PAST` in `draw_ladder.py`).
  static const restsOn = ui.Offset(10, 545);

  /// How far apart its rungs are, in rows, and how many: a climbing ant's
  /// feet stop on each, the top one at the rim.
  static const rung = 9.0;
  static const rungs = 10;

  /// [p] beside the left side, beside the right instead if not [left]:
  /// mirrored across the art's middle.
  static ui.Offset sideOf(ui.Offset p, {required bool left}) =>
      left ? p : ui.Offset(TerrariumArt.size.width - p.dx, p.dy);

  /// Its cell in its sheet: [frame], beside the left side or mirrored.
  static int cellOf(String frame, {required bool left}) {
    final i = frames.indexOf(frame);
    return (left ? 0 : frames.length) + (i < 0 ? frames.length - 1 : i);
  }
}

/// The [Ladder] on its [trip]: carried in, put up beside the planter's
/// left side (or its right if not `trip.left`), taken down and carried
/// off, lit in its own batch like a thing, on whole art pixels, sorted
/// by the trip (between the ants carrying it, by its foot standing). The
/// game runs the trip (`TerrariumGame.update`, before anything is placed
/// by it); it goes once the trip's gone.
class LadderSprite extends PositionComponent with DepthSorted {
  LadderSprite({required this.trip, required this.slot}) {
    size = Vector2(Ladder.size.width, Ladder.size.height);
    _place();
  }

  final LadderTrip trip;

  /// Where it's lit, in its batch.
  final SpriteSlot slot;

  bool get left => trip.left;

  /// Where a climbing ant's feet start, on the floor, and step off, on
  /// the rim.
  ui.Offset get foot => Ladder.sideOf(Ladder.foot, left: left);
  ui.Offset get top => Ladder.sideOf(Ladder.top, left: left);

  /// Its canvas's top-left in the jar now.
  ui.Offset get topLeft {
    final a = trip.anchor;
    if (left) return a - Ladder.anchor;
    // Mirrored, pixel for pixel: its foot's column is mirrored too.
    final l = ui.Offset(TerrariumArt.size.width - a.dx, a.dy) - Ladder.anchor;
    return ui.Offset(TerrariumArt.size.width - l.dx - Ladder.size.width, l.dy);
  }

  @override
  double get footY => trip.sortRow;

  void _place() {
    final p = topLeft;
    position = Vector2(p.dx, p.dy);
    slot
      ..cell = Ladder.cellOf(trip.frame, left: left)
      ..offset = p
      ..depth = SceneLight.depthOfRow(Ladder.foot.dy);
    updateDepth();
  }

  @override
  void update(double dt) {
    // The game moves its trip on (before the ants carrying it are placed).
    if (trip.gone) {
      removeFromParent();
      return;
    }
    _place();
  }

  @override
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }

  /// The shadow its rail's tip casts where it rests on the rim.
  late final shadow = LadderShadow(this);
}

/// Where the [Ladder] rests on the planter while it's up: a little
/// contact shadow on the moss under and beside its near rail's tip
/// ([Ladder.restsOn]), so it reads as leaning on it.
class LadderShadow implements GroundMark {
  LadderShadow(this.ladder);

  final LadderSprite ladder;

  /// How many light-ramp steps darker it is.
  static const steps = 1.5;

  bool get _on => ladder.isMounted && ladder.trip.frame == 'up';

  ui.Offset get _tip => Ladder.sideOf(Ladder.restsOn, left: ladder.left);

  /// Down the rail's outer side from its tip, the moss's side.
  ui.Rect get _oval {
    final t = _tip;
    return ladder.left
        ? ui.Rect.fromLTRB(t.dx, t.dy - 1, t.dx + 4, t.dy + 7)
        : ui.Rect.fromLTRB(t.dx - 4, t.dy - 1, t.dx, t.dy + 7);
  }

  @override
  Object get look => (_on, ladder.left);

  @override
  ui.Rect get area => _oval.inflate(1);

  @override
  int get priority => 1 << 40;

  @override
  void paint(ui.Canvas canvas) {
    if (_on) canvas.drawOval(_oval, shadePaint(steps));
  }
}
