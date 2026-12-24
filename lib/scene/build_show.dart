import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/build_story.dart';
import '../world/things.dart';
import 'carpenter_ant.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';
import 'terrarium_game.dart';
import 'thing_sprite.dart';

/// A thing's [BuildStory] playing in the jar: while the carpenter ants
/// are at it, each frame it tells each ant what the story has it doing
/// ([act]) and the thing which build frame it shows, and it draws the
/// story's props round it (the tape, pebble, X marks and stakes behind
/// them, [BuildProps]; the leaf and the mallet's sparks in front).
///
/// It's pinned to the build's end: [timeAt] is how far into the story it
/// is, counting back from when the thing's ready ([readyAt]) in real
/// seconds (garden seconds over the play rate), cut to fill the build
/// ([cut]: which of its gags it plays), or, if the build's shorter than
/// walking in and the story, played that much quicker ([pace], up to
/// [quickest]), so they never get there partway in. So opened mid-build
/// it's wherever it'd be, and it ends as the thing's built.
class BuildShow {
  BuildShow({
    required this.story,
    required this.thing,
    required this.cut,
    required this.readyAt,
    this.pace = 1,
    this.arriveIn = 0,
    this.squeeze = StorySqueeze.none,
  });

  /// How long after the thing's placed the ants get to it, coming in by
  /// the ladder (as near as walking it out says), seconds.
  final double arriveIn;

  final BuildStory story;
  final ThingSprite thing;

  /// The story as this build plays it.
  final StoryCut cut;

  /// How much quicker than written it plays (1: as written).
  final double pace;

  /// The quickest it plays, so it still reads; a build shorter than that
  /// allows has them get there partway in.
  static const quickest = 1.6;

  /// The slowest, taking its time over the seconds no gag fits.
  static const slowest = 0.9;

  /// Fitted to [time] seconds from their getting there to the thing's
  /// being ready: with the gags there's time for, picked by [seed], and
  /// the [pace] that then fills it.
  static ({StoryCut cut, double pace}) fit(
    BuildStory story,
    double time, {
    int seed = 0,
  }) {
    final cut = story.cutFor(time, seed: seed);
    if (time <= 0) return (cut: cut, pace: quickest);
    final pace = cut.lengthOf(story) / time;
    return (cut: cut, pace: pace.clamp(slowest, quickest));
  }

  /// When the thing's ready, on the garden's clock.
  final DateTime readyAt;

  /// How it's fitted beside the thing's plot.
  final StorySqueeze squeeze;

  /// Its length as it plays, in its own seconds.
  double get length => cut.lengthOf(story);

  /// How far into it, played as it plays, it is at garden time [now] with
  /// the garden's clock running [rate] times as fast.
  double timeAt(DateTime now, double rate) {
    final left = readyAt.difference(now).inMicroseconds / 1e6;
    return length - left / math.max(rate, 1e-6) * pace;
  }

  /// [timeAt] as it is in the story's own time, gags and all.
  double storyTime(DateTime now, double rate) =>
      cut.timeIn(story, math.max(0, timeAt(now, rate)));

  /// Sets what each of [ants] (by their kind's id) is doing at [t] into
  /// the story played once, and the thing's frame and wobble; with [still]
  /// (Reduce Motion) nothing hops, cycles or wobbles.
  StoryScene act(double t, List<CarpenterAnt> ants, {bool still = false}) {
    final poses = <String, StoryPose>{};
    for (final a in ants) {
      final p = story.poseOf(a.kind.id, t, still: still, squeeze: squeeze);
      // Set even while it's on its way (it's used only once it's there),
      // so the frame it gets there it's already in the story, with no
      // flicker of its work loop first.
      a.visit.acting = p;
      if (p != null && a.visit.building) poses[a.kind.id] = p;
    }
    ui.Offset? hand(String who) {
      final pose = poses[who];
      if (pose == null) return null;
      final kind = ants.firstWhere((a) => a.kind.id == who).kind;
      return story.handOf(who, pose, kind.size.width, kind.foot);
    }

    final scene = story.sceneAt(
      t,
      hand,
      facing: (who) => switch (poses[who]) {
        final p? => (left: p.left, row: p.at.dy),
        null => null,
      },
      still: still,
      squeeze: squeeze,
    );
    thing
      ..building = scene.frame == 'rest' || scene.frame == 'sag'
          ? (thing.kind.frames.contains(scene.frame) ? scene.frame : 'rest')
          : scene.frame
      ..wobble = scene.wobble;
    behind.scene = scene;
    front.scene = scene;
    for (final p in pieces) {
      p.show(scene.pieces.where((q) => q.id == p.id).firstOrNull, thing);
    }
    return scene;
  }

  /// The makings lying round it and in their hands, a sprite each
  /// ([BuildStory.pieceIds]), added by the game.
  final pieces = <BuildPiece>[];

  /// Everything it has in the scene.
  Iterable<Component> get parts => [behind, front, ...pieces];

  /// Its props behind the ants and in front of them.
  late final behind = BuildProps(this, front: false);
  late final front = BuildProps(this, front: true);
}

/// One of a thing's makings as the ants build it (a [StoryPiece]: a plank,
/// the hoop, a boulder), one of the thing's own frames, lit in its batch
/// like the thing, on whole art pixels, sorted by whoever has it or where
/// it lies.
class BuildPiece extends PositionComponent with DepthSorted {
  BuildPiece({required this.id, required this.kind, required this.slot}) {
    size = Vector2(kind.size.width, kind.size.height);
  }

  final String id;
  final ThingKind kind;
  final SpriteSlot slot;

  /// Where it is now; null, not here (part of the thing).
  StoryPiece? get piece => _piece;
  StoryPiece? _piece;
  double _row = 0;

  /// Puts it where [to] has it, round [thing].
  void show(StoryPiece? to, ThingSprite thing) {
    _piece = to;
    if (to == null) return;
    final p = thing.foot + to.at - kind.foot;
    final at = ui.Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
    position = Vector2(at.dx, at.dy);
    _row = thing.foot.dy + to.row;
    slot
      ..cell = kind.cellOf(to.frame)
      ..offset = at
      ..depth = SceneLight.depthOfRow(_row);
    updateDepth();
  }

  @override
  double get footY => _row;

  @override
  void render(ui.Canvas canvas) {
    if (_piece != null) slot.render(canvas);
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}

/// A [BuildShow]'s props, drawn on whole art pixels in palette colors
/// (unlit, like the jar's other little effects) round the thing's foot:
/// behind everyone ([front] false: the X marks, the pebble, the stakes
/// and the tape, which runs behind the ants to their hands), or in front
/// (the leaf held between their hands, the mallet's sparks).
class BuildProps extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  BuildProps(this.show, {required this.front}) {
    updateDepth();
  }

  final BuildShow show;
  final bool front;

  /// What it shows now (set by [BuildShow.act]).
  StoryScene? scene;

  ui.Offset get site => show.thing.foot;

  /// How far behind or in front of the thing's row it sorts: behind any
  /// ant the story has standing a few rows back, in front of any a couple
  /// in front.
  static const behindBy = 6.0;
  static const frontBy = 6.0;

  @override
  double get footY => site.dy + (front ? frontBy : -behindBy);

  /// The colors: the tape's gold and its underside, a pencil mark, the
  /// pebble, the stakes' wood, light and flag, the leaf, a spark, dust.
  static const tape = Palette.bark14;
  static const tapeUnder = Palette.bark5;
  static const mark = Palette.wood4;
  static const pebble = Palette.rock1;
  static const pebbleLit = Palette.rock8;
  static const stake = Palette.bark3;
  static const stakeLit = Palette.dirt2;
  static const flag = Palette.shell3;
  static const leaf = Palette.fern3;
  static const leafUnder = Palette.fern1;
  static const spark = Palette.cream3;
  static const sparkGold = Palette.bark16;
  static const dust = Palette.cream1;
  static const dustLit = Palette.cream2;

  /// The ways a whack's lines burst.
  static const _rays = [
    (0.0, -1.0),
    (0.7, -0.7),
    (1.0, 0.0),
    (0.7, 0.5),
    (-0.7, 0.5),
    (-1.0, 0.0),
    (-0.7, -0.7),
  ];

  /// How tall a stake stands, art pixels.
  static const stakeHeight = 7;

  /// How high over the ground the mallet's spark shows.
  static const sparkUp = 12;

  /// How much of its slack a tape sags, at its middle.
  static const sag = 0.7;

  @override
  void render(ui.Canvas canvas) {
    final s = scene;
    if (s == null) return;
    final sx = site.dx.roundToDouble(), sy = site.dy.roundToDouble();
    final paint = ui.Paint();
    void dot(double x, double y, ui.Color c) {
      paint.color = c;
      canvas.drawRect(
        ui.Rect.fromLTWH(x.roundToDouble(), y.roundToDouble(), 1, 1),
        paint,
      );
    }

    void line(ui.Offset a, ui.Offset b, ui.Color c) {
      final n = math.max((b.dx - a.dx).abs(), (b.dy - a.dy).abs()).ceil();
      for (var i = 0; i <= math.max(n, 1); i++) {
        final p = ui.Offset.lerp(a, b, i / math.max(n, 1))!;
        dot(p.dx, p.dy, c);
      }
    }

    if (front) {
      if (s.leaf case final l?) {
        final a = ui.Offset(sx, sy) + l.from, b = ui.Offset(sx, sy) + l.to;
        line(a, b, leaf);
        line(a.translate(0, 1), b.translate(0, 1), leafUnder);
      }
      for (final tap in s.taps) {
        final x = sx + tap.x, y = sy - sparkUp;
        if (!tap.big) {
          for (final d in const [(0, -2), (-2, 0), (2, 0), (0, 2)]) {
            dot(x + d.$1, y + d.$2, spark);
          }
          continue;
        }
        // A whack: a white flash, then lines bursting out of it, thinning.
        final out = 1 - tap.fade;
        if (out < 0.25) {
          paint.color = spark;
          canvas
            ..drawRect(ui.Rect.fromLTWH(x - 3, y - 2, 7, 5), paint)
            ..drawRect(ui.Rect.fromLTWH(x - 2, y - 3, 5, 7), paint);
        }
        for (final (i, d) in _rays.indexed) {
          final reach = i.isEven ? 10.0 : 7.0;
          final from = 3 + reach * out, to = 4 + reach * math.sqrt(out);
          if (to <= from) continue;
          line(
            ui.Offset(x + d.$1 * from, y + d.$2 * from),
            ui.Offset(x + d.$1 * to, y + d.$2 * to),
            i.isEven ? spark : sparkGold,
          );
        }
      }
      for (final p in s.puffs) {
        // Little round clouds rolling out both ways, up and thinning.
        final out = 1 - p.fade * p.fade;
        for (final (i, way) in const [-1.0, -0.45, 0.45, 1.0].indexed) {
          final r = (3.0 * p.fade + (i.isEven ? 1 : 0)).roundToDouble();
          if (r <= 0) continue;
          final x = (sx + p.x + way * (4 + 13 * out)).roundToDouble();
          final y = (sy - 1 - (way.abs() < 0.6 ? 7 : 3) * out).roundToDouble();
          paint.color = i.isEven ? dust : dustLit;
          canvas
            ..drawRect(ui.Rect.fromLTWH(x - r, y - r / 2, r * 2, r), paint)
            ..drawRect(ui.Rect.fromLTWH(x - r / 2, y - r, r, r * 2), paint);
        }
      }
      return;
    }
    for (final x in s.marks) {
      for (var d = -2; d <= 2; d++) {
        dot(sx + x + d, sy + 3 + d, mark);
        dot(sx + x + d, sy + 3 - d, mark);
      }
    }
    if (s.pebble case final x?) {
      paint.color = pebble;
      canvas.drawRect(ui.Rect.fromLTWH(sx + x - 2, sy - 1, 4, 3), paint);
      paint.color = pebbleLit;
      canvas.drawRect(ui.Rect.fromLTWH(sx + x - 1, sy - 1, 3, 2), paint);
    }
    for (final st in s.stakes) {
      final h = (stakeHeight * st.up).round();
      if (h <= 0) continue;
      final x = sx + st.x, y = sy + 3;
      paint.color = stake;
      canvas.drawRect(ui.Rect.fromLTWH(x - 1, y - h, 3, h.toDouble()), paint);
      paint.color = stakeLit;
      canvas.drawRect(ui.Rect.fromLTWH(x, y - h, 1, h.toDouble()), paint);
      if (h > 5) {
        paint.color = flag;
        canvas.drawRect(ui.Rect.fromLTWH(x - 1, y - h, 3, 2), paint);
      }
    }
    if (s.tape case final t?) {
      final a = ui.Offset(sx, sy) + t.from, b = ui.Offset(sx, sy) + t.to;
      final n = math.max(2, (b.dx - a.dx).abs().round());
      // It never droops below the ground a little in front of the foot.
      final ground = sy + 2;
      var last = a;
      for (var i = 1; i <= n; i++) {
        final u = i / n;
        final y = math.min(
          a.dy + (b.dy - a.dy) * u + math.sin(math.pi * u) * t.slack * sag,
          ground,
        );
        final p = ui.Offset(a.dx + (b.dx - a.dx) * u, y);
        line(last, p, tape);
        dot(p.dx, p.dy + 1, tapeUnder);
        last = p;
      }
    }
  }
}
