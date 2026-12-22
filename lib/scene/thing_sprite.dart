import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/move_in.dart';
import '../world/things.dart';
import 'bed_pulse.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'scene_light.dart';
import 'seed_glow.dart';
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
    required Thing thing,
    required this.kind,
    required ui.Offset foot,
    required this.slot,
  }) : _thing = thing, // ignore: prefer_initializing_formals
       // ignore: prefer_initializing_formals
       _foot = foot {
    size = Vector2(kind.size.width, kind.size.height);
    _place();
    _show();
  }

  /// What it is and where, as saved; another plot once moved ([moveTo]).
  Thing get thing => _thing;
  Thing _thing;
  final ThingKind kind;

  /// Where it stands: its plot's foot.
  ui.Offset get foot => _foot;
  ui.Offset _foot;

  void _place() {
    final load = _carried;
    final ui.Offset p;
    if (load != null) {
      final q = load.at.translate(0, -load.lift) - kind.foot;
      p = ui.Offset(q.dx.roundToDouble(), q.dy.roundToDouble());
    } else {
      p = topLeft + ui.Offset(_wobble.toDouble(), 0);
    }
    position = Vector2(p.dx, p.dy);
    slot
      ..offset = p
      ..depth = SceneLight.depthOfRow(load?.at.dy ?? _foot.dy);
    updateDepth();
  }

  /// Where the movers have it while they carry it in (a thing that's
  /// `ThingKind.delivered`: `MoveIn.load`), on whole art pixels; null
  /// once it's set down on its plot, or if it was never carried. Set
  /// each frame by the game.
  LoadPose? get carried => _carried;
  LoadPose? _carried;
  set carried(LoadPose? to) {
    if (to == null && _carried == null) return;
    _carried = to;
    _place();
  }

  /// Whether it's still on its way in: carried, or waiting for the
  /// movers to bring it, till they've set it down. It isn't drawn on its
  /// plot, can't be picked or played and casts no shadow there till then.
  bool arriving = false;

  /// Whether it's built and here: not being built nor on its way in.
  bool get ready => building == null && !arriving;

  /// Moves it to the plot called [plot], whose foot is [foot] (the Move
  /// tool, `TerrariumGame.moveTo`), popping there if [animate]. It's put
  /// down: no longer [lifted].
  void moveTo(String plot, ui.Offset foot, {bool animate = true}) {
    _thing = _thing.on(plot);
    _foot = foot;
    lifted = false;
    _place();
    if (animate) pop();
  }

  /// Whether the player has picked it up to move it: it's drawn
  /// see-through (`PlantSprite.liftedOpacity`) where it stands, while the
  /// guide shows where it would go.
  bool lifted = false;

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

  /// Whether its covers are off (a bed a bug naps in: `BedCovers` draws
  /// its quilt over it and the bug, from its `rest` look).
  bool get covered => _covered;
  bool _covered = false;
  set covered(bool to) {
    if (to == _covered) return;
    _covered = to;
    _show();
  }

  /// Whether it's on a beat of its music (the boombox's speakers pumped
  /// out, its `beat` frame).
  bool get pumping => _pumping;
  bool _pumping = false;
  set pumping(bool to) {
    if (to == _pumping) return;
    _pumping = to;
    _show();
  }

  void _show() => slot.cell = kind.cellOf(
    _building ??
        (_covered
            ? 'sheet'
            : _sag
            ? 'sag'
            : _pumping
            ? 'beat'
            : 'rest'),
  );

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

  /// Whether it calls for a finger (a bed a sleepy bug waits by, its
  /// covers to swipe: `TuckIn.beckons`), so it glows ([BedGlow]).
  bool get beckoning => _beckoning;
  bool _beckoning = false;
  set beckoning(bool to) {
    if (to == _beckoning) return;
    _beckoning = to;
    _glowTime = 0;
  }

  /// Seconds it has glowed for.
  double _glowTime = 0;

  /// How it pulses now, a bug just tucked in it ([BedPulse]); null when
  /// still. Set each frame by the game.
  BedShake? shake;

  double? _popTime;

  /// Whether it's popping, just built.
  bool get popping => _popTime != null;

  /// Pops, just built: a squash and stretch about its foot
  /// (`PlantSprite.pop`).
  void pop() => _popTime = 0;

  @override
  void update(double dt) {
    if (_beckoning) _glowTime += game.reduceMotion ? 0 : dt;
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
  double get footY => _carried?.sortY ?? foot.dy;

  @override
  void render(ui.Canvas canvas) {
    if (arriving && _carried == null) return;
    if (!lifted) return _render(canvas);
    canvas.saveLayer(
      null,
      ui.Paint()
        ..color = const ui.Color.fromRGBO(0, 0, 0, PlantSprite.liftedOpacity),
    );
    _render(canvas);
    canvas.restore();
  }

  void _render(ui.Canvas canvas) {
    final t = _popTime;
    if (t == null) {
      if (_beckoning) _renderGlow(canvas);
      final s = shake;
      if (s == null) return slot.render(canvas);
      canvas.save();
      BedPulse.apply(canvas, s, ui.Offset(x, y));
      slot.render(canvas);
      canvas.restore();
      return;
    }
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

  /// Its [BedGlow]: a pool of light on the ground under it with a ring
  /// rippling out (but with Reduce Motion), then its silhouette a coarse
  /// pixel out each way in [BedGlow.color], which it's drawn over: an
  /// outline breathing in and out.
  void _renderGlow(ui.Canvas canvas) {
    final w = _glowTime, still = game.reduceMotion;
    final under = kind.foot - ui.Offset(0, kind.size.height * BedGlow.poolRise);
    drawGlowPool(
      canvas,
      under,
      BedGlow.poolReach,
      still ? BedGlow.pool.high : BedGlow.poolAt(w),
      BedGlow.color,
    );
    if (!still) {
      if (BedGlow.ringAt(w) case (final r, final a)) {
        drawGlowRing(canvas, under, r, a, BedGlow.color);
      }
    }
    final a = still ? BedGlow.outline.high : BedGlow.outlineAt(w);
    if (a <= 0) return;
    const c = TerrariumArt.coarse * 1.0;
    canvas.saveLayer(
      (ui.Offset.zero & kind.size).inflate(c),
      ui.Paint()
        ..colorFilter = ui.ColorFilter.mode(
          BedGlow.color.withValues(alpha: a),
          ui.BlendMode.srcIn,
        ),
    );
    for (final d in const [
      ui.Offset(-c, 0),
      ui.Offset(c, 0),
      ui.Offset(0, -c),
      ui.Offset(0, c),
    ]) {
      canvas
        ..save()
        ..translate(d.dx, d.dy);
      slot.render(canvas);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}

/// The glow round a bed while a sleepy bug waits by it to be tucked in
/// (`TuckIn.beckons`), so it's plain the bed wants a swipe: a soft cream
/// outline breathing in and out, a pool of light on the ground under it
/// and, every [every] seconds, a ring rippling out from it, as a patted
/// seed calls for its water ([SeedGlow]). Steady with Reduce Motion, and
/// no ring.
abstract final class BedGlow {
  static const color = Palette.cream3;

  /// Seconds from one breath (and ring) to the next.
  static const every = 2.4;

  /// Seconds it takes to fade in.
  static const fadeIn = 0.6;

  /// The outline's and the pool's brightness, dimmest to brightest over a
  /// breath.
  static const outline = (low: 0.35, high: 0.85), pool = (low: 0.2, high: 0.45);

  /// How wide the pool is from its middle, art pixels: about the bed's
  /// half-width; and how far up the bed it centers, a share of its height
  /// (on the ground under the mattress).
  static const poolReach = 34.0, poolRise = 0.12;

  /// A ring's reach, start to end, art pixels; its time to spread; its
  /// brightness at its brightest.
  static const ringStart = 14.0, ringReach = 50.0, ringFor = 1.4;
  static const ringPeak = 0.55;

  static double _breath(double t) {
    final fade = math.min(1.0, math.max(0.0, t) / fadeIn);
    return fade * (0.5 - 0.5 * math.cos(2 * math.pi * t / every));
  }

  /// The outline's brightness [t] seconds after it started glowing.
  static double outlineAt(double t) {
    final fade = math.min(1.0, math.max(0.0, t) / fadeIn);
    return fade * outline.low + (outline.high - outline.low) * _breath(t);
  }

  /// The pool's brightness [t] seconds after it started glowing.
  static double poolAt(double t) {
    final fade = math.min(1.0, math.max(0.0, t) / fadeIn);
    return fade * pool.low + (pool.high - pool.low) * _breath(t);
  }

  /// The ring [t] seconds in: its radius and brightness, or null between
  /// rings; each starts as the glow is at its brightest.
  static (double, double)? ringAt(double t) {
    final start = t - every / 2;
    if (start < 0) return null;
    final k = (start % every) / ringFor;
    if (k >= 1) return null;
    final spread = 1 - math.pow(1 - k, 3).toDouble();
    final rise = math.min(1.0, k / 0.12);
    final fade = math.pow(1 - k, 1.25).toDouble();
    return (
      ringStart + (ringReach - ringStart) * spread,
      ringPeak * rise * fade,
    );
  }
}
