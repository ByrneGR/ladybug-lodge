import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/mist_zones.dart';
import '../world/plants.dart';
import 'depth.dart';
import 'dew_chain.dart';
import 'grown_finale.dart';
import 'misting.dart';
import 'scene_light.dart';
import 'spring.dart';
import 'sprite_batch.dart';
import 'sprout_burst.dart';
import 'terrarium_game.dart';

/// A plant standing on its plot of the moss bed, its foot on [foot]
/// (`MossBed.footOf`), in the depth-sorted band.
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
/// Its kind's batch has a row of stages per color the kind comes in
/// ([PlantType.cellOf]); painted ([paintNext]), it shows its stage in the
/// next color and pops.
///
/// It's drawn grown to [shown], in stages (`PlantType.positionOf`), which
/// glides up toward how far it has really grown ([growToward]), a frame at
/// a time ([framesPerSecond], or faster to catch up within [glideTime]),
/// so the player sees it grow, after v1's mycena: each stage is drawn in
/// its kind's `growFrames`, from the stage to nearly the next. It starts
/// where the player last saw it (`Plant.seen`), so growth done while the
/// jar was closed plays when it opens, after a beat ([revealDelay]). As it
/// reaches a stage ([growTo]) its slot shows the new stage's cell and it
/// pops: a few frames of squash and stretch about its foot ([pop]), to
/// whole physical pixels, still crisp; the scene follows
/// (`TerrariumGame.plantGrew`). Watered, it's drawn growing at once to
/// where that watering will grow it (`Plant.wateredPosition`), short of the
/// next stage (well short of its last, `PlantType.drawnAt`), after
/// [soakDelay] (and after a seed's sprout). With Reduce Motion it's shown as grown at
/// once, without the pop.
///
/// Grown, it shows the bites out of it ([bitten]): its kind's bitten look
/// ([PlantType.lookOf]). Bitten ([eat]) or growing one back ([showBites]),
/// it pops too; a watering's bite grows back in its kind's frames first,
/// its leaf growing back out from the plant ([regrowing]).
///
/// Grown, it shows its overgrowth ([showOvergrowth], `Overgrowing`): each
/// dried piece is a slot of its own in its kind's batch, drawn over it
/// (leaning and popping with it) in the look of how far it's dried; a
/// whole one wears a soft outline ([glow]) that says "trim me", brighter
/// with the shears out. A saw stroke shakes a piece ([shake]); sawn off
/// ([snip]), it drops toward the moss and fades.
class PlantSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  PlantSprite({
    required Plant plant,
    required this.type,
    required Offset foot,
    required this.slot,
    Bitten bitten = Bitten.none,
  }) : _plant = plant, // ignore: prefer_initializing_formals
       // ignore: prefer_initializing_formals
       _bitten = bitten,
       // ignore: prefer_initializing_formals
       _foot = foot {
    size = Vector2(type.size.width, type.size.height);
    _shown = _goal = plant.seenPosition(type);
    _show();
    _place();
  }

  /// How far grown it's drawn, in stages (`PlantType.positionOf`): from
  /// its [stage] to just short of the next.
  double get shown => _shown;
  late double _shown;

  /// How far grown it really is, which [shown] glides up to.
  double get goal => _goal;
  late double _goal;

  /// How long it waits before it starts to glide ([growToward]'s delay).
  double _wait = 0;

  /// Whether it's still to be drawn grown to its [goal].
  bool get gliding => _shown < _goal;

  /// How many of its frames it grows through a second, at least: with a
  /// kind's 48 frames a stage and one watering a stage, a watering plays
  /// in about five seconds, smooth enough that it's plainly growing.
  static const framesPerSecond = 10.0;

  /// The longest a glide takes: further behind, it grows faster.
  static const glideTime = 7.0;

  /// How long after the jar opens the growth done while it was closed
  /// starts to play, so the player sees it as they left it first.
  static const revealDelay = 1.0;

  /// How much later each plant's starts than the one to its left.
  static const revealStagger = 0.6;

  /// How long after a watering (or a seed's sprouting) it starts to grow
  /// through that watering's frames.
  static const soakDelay = 0.5;

  /// Glides on to [goal] (how far it has really grown, in stages; never
  /// back), starting after [delay] seconds if it isn't gliding yet.
  void growToward(double goal, {double delay = 0}) {
    final last = (type.stages.length - 1).toDouble();
    final to = math.min(goal, last);
    if (to <= _goal) return;
    if (!gliding) _wait = delay;
    _goal = to;
  }

  /// Moves [shown] on by [dt] seconds toward [goal]: at most one stage at
  /// a time, so each one it reaches pops.
  void _glide(double dt) {
    if (_wait > 0) {
      _wait -= dt;
      if (_wait > 0) return;
      // What's left of the frame after the wait.
      dt = -_wait;
      _wait = 0;
    }
    final pace = math.max(
      framesPerSecond / type.growFrames,
      (_goal - _shown) / glideTime,
    );
    final reduce = game.reduceMotion;
    var next = reduce ? _goal : math.min(_goal, _shown + pace * dt);
    if (next >= stage + 1 && !reduce && stage + 1 == type.stages.length - 1) {
      // Its last stage: it gathers itself and bursts into it ([Finale]).
      _finaleTime = 0;
      game.plantGrowingUp(this);
      return;
    }
    if (next >= stage + 1) {
      next = math.min(next, stage + 1.0);
      _shown = next;
      growTo(stage + 1, animate: !reduce);
      game.plantGrew(this);
    } else {
      final before = type.frameAt(_shown);
      _shown = next;
      if (type.frameAt(_shown) != before) _show();
    }
    if (!gliding) {
      _plant = _plant.copyWith(seen: type.growthOf(_shown));
      game.plantShowed(this);
    }
  }

  /// The bites out of it it shows (`Plant.bittenAt` as the jar last
  /// checked).
  Bitten get bitten => _bitten;
  Bitten _bitten;

  void _show() {
    final f = type.frameAt(_shown);
    slot.cell = type.cellOf(
      stage,
      color,
      _bitten,
      f.stage == stage ? f.frame : 0,
    );
    _showPieces();
  }

  /// Shows [now] (the bites out of it, as `Plant.bittenAt` says), popping
  /// if [animate] and it changed. Returns whether it changed. A bite
  /// already on its way back to [now] ([showBitesAfter], [regrowing])
  /// carries on.
  bool showBites(Bitten now, {bool animate = true}) {
    if (_regrow?.to == now || _pendingBites == now) return false;
    _pendingBites = null;
    _endRegrow();
    if (now == _bitten) return false;
    _bitten = now;
    _show();
    _pop(animate);
    return true;
  }

  /// Shows [now] as [showBites] does, but after [delay] seconds (a
  /// watering's bite growing back once the water has soaked in); if
  /// [animate] and it's one bite back, it grows back in its kind's frames
  /// ([regrowing]).
  void showBitesAfter(Bitten now, double delay, {bool animate = true}) {
    if (delay <= 0) {
      _regrowTo(now, animate: animate);
      return;
    }
    _endRegrow();
    _pendingBites = now;
    _bitesWait = delay;
    _bitesAnimate = animate;
  }

  Bitten? _pendingBites;
  double _bitesWait = 0;
  bool _bitesAnimate = true;

  void _updateBites(double dt) {
    _updateRegrow(dt);
    final pending = _pendingBites;
    if (pending == null) return;
    _bitesWait -= dt;
    if (_bitesWait > 0) return;
    _pendingBites = null;
    _regrowTo(pending, animate: _bitesAnimate);
  }

  /// A bite growing back: the bites it'll show once it's back, which side
  /// and bite it is (1, the first eaten), seconds in, and the slot its
  /// overlay is lit in (`PlantType.regrowCellOf`), drawn over its bitten
  /// look.
  ({Bitten to, bool left, int bite, double t, SpriteSlot slot})? _regrow;

  /// Whether a bite is growing back in frames: its leaf grows back out
  /// from the plant a frame at a time ([framesPerSecond], as it grows),
  /// then it shows the bite back and pops.
  bool get regrowing => _regrow != null;

  /// Grows back to [now], one bite fewer on a side, in its kind's frames
  /// if [animate] and it has them; else as [showBites].
  void _regrowTo(Bitten now, {required bool animate}) {
    _endRegrow();
    final frames = type.bites?.regrowFrames ?? 0;
    final from = _bitten;
    final left = from.left - now.left == 1 && from.right == now.right;
    final right = from.right - now.right == 1 && from.left == now.left;
    if (!animate || frames < 2 || game.reduceMotion || !(left || right)) {
      showBites(now, animate: animate);
      return;
    }
    _regrow = (
      to: now,
      left: left,
      bite: left ? from.left : from.right,
      t: 0,
      slot: slot.batch.add(),
    );
    _showRegrow();
    _place();
  }

  void _showRegrow() {
    final r = _regrow;
    if (r == null) return;
    final cell = type.regrowCellOf(
      left: r.left,
      bite: r.bite,
      k: (r.t * framesPerSecond).floor() + 1,
      color: color,
    );
    if (cell != null) r.slot.cell = cell;
  }

  void _updateRegrow(double dt) {
    final r = _regrow;
    if (r == null) return;
    final t = r.t + dt;
    final frames = type.bites?.regrowFrames ?? 0;
    if (t * framesPerSecond >= frames - 1 || game.reduceMotion) {
      _endRegrow();
      _bitten = r.to;
      _show();
      _pop(!game.reduceMotion);
      return;
    }
    _regrow = (to: r.to, left: r.left, bite: r.bite, t: t, slot: r.slot);
    _showRegrow();
  }

  /// Stops a bite growing back where it is (its overlay's slot goes).
  void _endRegrow() {
    _regrow?.slot.remove();
    _regrow = null;
  }

  /// It's eaten: it shows [eaten] (the same plant with a bite out of it,
  /// `Plant.eaten`) and its bites at [now], popping if [animate]. Its
  /// overgrowth goes till it's whole again.
  void eat(Plant eaten, DateTime now, {bool animate = true}) {
    assert(eaten.plot == _plant.plot && eaten.type == _plant.type);
    _plant = eaten.copyWith(stage: math.max(eaten.stage, stage));
    showBites(_plant.bittenAt(type, now), animate: animate);
    showOvergrowth(_plant.overgrowthAt(type, now));
  }

  /// The plant it shows, at the stage it's grown to.
  Plant get plant => _plant;
  Plant _plant;

  /// Its stage now (an index into its type's stages).
  int get stage => _plant.stage;

  /// Its color now (an index into its type's colors).
  int get color => type.colorIndex(_plant.color);

  /// The name of its color.
  String get colorName => type.colors[color].name;

  final PlantType type;

  /// Where its foot stands, in art pixels.
  Offset get foot => _foot;
  Offset _foot;

  /// Moves it to the plot called [plot], its foot to [foot]
  /// (`TerrariumGame.startMoving`), popping there if [animate]. Everything
  /// else about it stays as it was.
  void moveTo(String plot, Offset foot, {bool animate = true}) {
    _plant = _plant.copyWith(plot: plot);
    _foot = foot;
    lifted = false;
    _place();
    _pop(animate);
  }

  /// Whether the player has picked it up to move it: it's drawn
  /// see-through ([liftedOpacity]) where it stands, while the guide shows
  /// where it would go.
  bool lifted = false;

  /// How opaque it's drawn while [lifted].
  static const liftedOpacity = 0.4;

  void _place() {
    final topLeft = _foot - type.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    for (final s in [slot, ?_regrow?.slot, ..._pieces.values]) {
      s
        ..offset = topLeft
        ..depth = hazeDepth;
    }
    updateDepth();
  }

  // --- overgrowth ---

  /// Its dried pieces' slots, by index into its kind's
  /// [PlantOvergrowth.pieces], and how far each is dried (above 0, 1
  /// whole).
  final _pieces = <int, SpriteSlot>{};
  final _dried = <int, double>{};

  /// Its pieces drying or dried, and how far ([showOvergrowth]).
  Map<int, double> get dried => Map.unmodifiable(_dried);

  /// Its dried pieces ready to saw off ([PlantOvergrowth.trimmable]), by
  /// index.
  List<int> get toTrim => [
    for (final MapEntry(key: p, value: g) in _dried.entries)
      if (PlantOvergrowth.trimmable(g)) p,
  ]..sort();

  /// Shows [pieces] (`Overgrowing.overgrowthAt`): each dried piece in the
  /// look of how far it's dried. None until it's drawn grown and whole (a
  /// bite still growing back counts as out of it), or while a seed.
  void showOvergrowth(Map<int, double> pieces) {
    final over = type.overgrowth;
    final whole =
        stage >= type.stages.length - 1 && !_plant.isSeed && _bitten.total == 0;
    final now = over == null || !whole ? const <int, double>{} : pieces;
    for (final gone
        in _pieces.keys.where((p) => !now.containsKey(p)).toList()) {
      _pieces.remove(gone)!.remove();
      _dried.remove(gone);
    }
    for (final MapEntry(key: p, value: g) in now.entries) {
      if (p < 0 || p >= over!.pieces.length) continue;
      _pieces[p] ??= slot.batch.add();
      _dried[p] = g;
    }
    _showPieces();
    _place();
  }

  void _showPieces() {
    final over = type.overgrowth;
    if (over == null) return;
    for (final MapEntry(key: p, value: s) in _pieces.entries) {
      s.cell = type.pieceCellOf(p, over.frameOf(_dried[p] ?? 0), color);
    }
  }

  /// When each piece was last shaken by a saw stroke, and which way.
  final _shakes = <int, ({double t, int side})>{};

  /// How long a saw stroke shakes a piece, and how far (art pixels).
  static const shakeTime = 0.16, shakeReach = 1.0;

  /// A saw stroke went across piece [piece] toward [side] (-1 or 1): it
  /// shakes a pixel that way and back (not with Reduce Motion).
  void shake(int piece, int side) {
    if (game.reduceMotion || !_pieces.containsKey(piece)) return;
    _shakes[piece] = (t: 0, side: side == 0 ? 1 : side);
  }

  ui.Offset _shakeOf(int piece) {
    final k = _shakes[piece];
    if (k == null) return ui.Offset.zero;
    final step = (k.t / shakeTime * 4).floor();
    final dx = step.isEven ? k.side * shakeReach : 0.0;
    return ui.Offset(dx, 0);
  }

  /// Pieces sawn off, falling: their slots, seconds since, and their
  /// shake when cut.
  final _falling = <({SpriteSlot slot, double t, int piece})>[];

  /// How long a sawn-off piece takes to drop and fade, and how fast it
  /// falls (art pixels a second squared).
  static const fallTime = 0.5, fallGravity = 160.0;

  /// Piece [piece] is sawn off: it's [trimmed] (the plant with it gone,
  /// `Overgrowing.trimmed`); the piece drops and fades if [animate].
  void snip(int piece, Plant trimmed, {bool animate = true}) {
    _plant = trimmed.copyWith(stage: math.max(trimmed.stage, stage));
    final s = _pieces.remove(piece);
    _dried.remove(piece);
    _shakes.remove(piece);
    if (s == null) return;
    if (animate) {
      _falling.add((slot: s, t: 0, piece: piece));
    } else {
      s.remove();
    }
  }

  /// It, shown as [plant] (the same plant, its overgrowth or anything
  /// else saved changed).
  void becomes(Plant plant) {
    assert(plant.plot == _plant.plot && plant.type == _plant.type);
    _plant = plant.copyWith(stage: math.max(plant.stage, stage));
  }

  /// The soft halo round a dried piece ready to saw off, after v1's
  /// peach one that quietly says "trim me": a pixel ring in [glowColor],
  /// a fainter one a pixel further out ([haloShare] as strong) and a
  /// faintest one past that ([outerShare]), so it shows from across the
  /// jar, breathing between [glowLow] and [glowHigh] over [glowBreath]
  /// seconds; brighter with the shears out ([glowOut]); steady with
  /// Reduce Motion.
  static const glowColor = Palette.blush1;
  static const glowBreath = 2.4;
  static const glowLow = 0.5, glowHigh = 0.9;
  static const glowOut = (low: 0.75, high: 1.0);
  static const haloShare = 0.55, outerShare = 0.2;

  double _glowTime = 0;

  /// How opaque the outline round its whole pieces is now.
  double get glow {
    final (lo, hi) = game.trimming
        ? (glowOut.low, glowOut.high)
        : (glowLow, glowHigh);
    if (game.reduceMotion) return hi;
    final k = (1 - math.cos(2 * math.pi * _glowTime / glowBreath)) / 2;
    return lo + (hi - lo) * k;
  }

  static const _around = [
    ui.Offset(-1, 0),
    ui.Offset(1, 0),
    ui.Offset(0, -1),
    ui.Offset(0, 1),
  ];

  /// A pixel further out: the halo's fainter ring.
  static const _further = [
    ui.Offset(-2, 0),
    ui.Offset(2, 0),
    ui.Offset(0, -2),
    ui.Offset(0, 2),
    ui.Offset(-1, -1),
    ui.Offset(1, -1),
    ui.Offset(-1, 1),
    ui.Offset(1, 1),
  ];

  /// The faintest ring, a pixel past [_further].
  static const _furthest = [
    ui.Offset(-3, 0),
    ui.Offset(3, 0),
    ui.Offset(0, -3),
    ui.Offset(0, 3),
    ui.Offset(-2, -1),
    ui.Offset(2, -1),
    ui.Offset(-2, 1),
    ui.Offset(2, 1),
    ui.Offset(-1, -2),
    ui.Offset(1, -2),
    ui.Offset(-1, 2),
    ui.Offset(1, 2),
  ];

  /// Draws its pieces over it with [draw] (a slot, shifted): the halo
  /// round the ones ready to saw off, then every piece, then those falling.
  void _renderPieces(
    ui.Canvas canvas,
    void Function(SpriteSlot slot, ui.Offset shift) draw,
  ) {
    final whole = toTrim;
    final a = glow;
    if (whole.isNotEmpty && a > 0) {
      for (final (ring, alpha) in [
        (_furthest, a * outerShare),
        (_further, a * haloShare),
        (_around, a),
      ]) {
        canvas.saveLayer(
          (ui.Offset.zero & type.size).inflate(4),
          ui.Paint()
            ..colorFilter = ui.ColorFilter.mode(
              glowColor.withValues(alpha: alpha),
              ui.BlendMode.srcIn,
            ),
        );
        for (final p in whole) {
          for (final d in ring) {
            draw(_pieces[p]!, d + _shakeOf(p));
          }
        }
        canvas.restore();
      }
    }
    for (final MapEntry(key: p, value: s) in _pieces.entries) {
      draw(s, _shakeOf(p));
    }
    for (final f in _falling) {
      final drop = (0.5 * fallGravity * f.t * f.t).roundToDouble();
      final fade = (1 - f.t / fallTime).clamp(0.0, 1.0);
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, fade),
      );
      draw(f.slot, ui.Offset(0, drop));
      canvas.restore();
    }
  }

  void _updatePieces(double dt) {
    _glowTime += dt;
    for (final p in _shakes.keys.toList()) {
      final k = _shakes[p]!;
      if (k.t + dt >= shakeTime) {
        _shakes.remove(p);
      } else {
        _shakes[p] = (t: k.t + dt, side: k.side);
      }
    }
    for (var i = _falling.length - 1; i >= 0; i--) {
      final f = _falling[i];
      if (f.t + dt >= fallTime || game.reduceMotion) {
        f.slot.remove();
        _falling.removeAt(i);
      } else {
        _falling[i] = (slot: f.slot, t: f.t + dt, piece: f.piece);
      }
    }
  }

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// The row of ground it stands on: its foot's.
  double get groundRow => foot.dy;

  /// The top row of its soil patch in the jar ([PlantType.patch]): flat
  /// ground, so its patch (and a seed's hole) sorts by it.
  double get patchTop => foot.dy - type.patch.foot.dy;

  /// One step of [Depth.of].
  static const step = 1 / 16;

  /// Its foot's row: a plant in front and its soil draw over one behind.
  @override
  double get footY => groundRow;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// ground it stands on. Its depth map
  /// is its haze map times this.
  double get hazeDepth => SceneLight.depthOfRow(groundRow);

  /// The pop when it grows: its width and height as shares of its canvas,
  /// about its foot (wide and low, then tall and thin, settling), each
  /// [popFrame] seconds apart; it eases smoothly from one to the next and
  /// back to its own size ([squashAt]).
  static const pop = [(1.2, 0.8), (0.86, 1.16), (1.06, 0.95), (0.98, 1.02)];
  static const popFrame = 0.12;

  double? _popTime;

  /// The pop it's popping: [pop], or the bigger [Finale.pop] as it bursts
  /// into its grown look.
  List<(double, double)> _popKeys = pop;
  double _popStep = popFrame;

  /// Whether it's popping from growing.
  bool get popping => _popTime != null;

  /// The pop's frame now ([pop]), or null when it's not popping.
  (double, double)? get popFrameNow {
    final t = _popTime;
    if (t == null) return null;
    return squashAt(_popKeys, t, _popStep);
  }

  /// Seconds into its grown-up finale ([Finale]), or null when it isn't
  /// having one: drawn reaching the end of its last-but-one stage, it
  /// trembles, gathering itself, bursts into its grown look at
  /// [Finale.burstAt] (`TerrariumGame.plantGrew`) and the finale ends at
  /// [Finale.end] (`TerrariumGame.plantGrownUp`). Not with Reduce Motion.
  double? get finaleTime => _finaleTime;
  double? _finaleTime;

  void _playFinale(double dt) {
    final t = _finaleTime!;
    final next = t + dt;
    if (t < Finale.burstAt && next >= Finale.burstAt) {
      _shown = math.max(_shown, stage + 1.0);
      growTo(stage + 1);
      _popKeys = Finale.pop;
      _popStep = Finale.popFrame;
      game.plantGrew(this);
    }
    if (next >= Finale.end || game.reduceMotion) {
      if (t < Finale.burstAt) {
        _shown = math.max(_shown, stage + 1.0);
        growTo(stage + 1, animate: false);
        game.plantGrew(this);
      }
      _finaleTime = null;
      game.plantGrownUp(this);
      return;
    }
    _finaleTime = next;
  }

  /// Where a squash and stretch through [keys] (widths and heights as
  /// shares of the canvas, [step] seconds apart) is [t] seconds in: eased
  /// in and out from each to the next, and from the last back to its own
  /// size (1, 1), so it moves smoothly however long each is held. Drawn to
  /// whole physical pixels ([popRect]), it stays crisp.
  static (double, double) squashAt(
    List<(double, double)> keys,
    double t,
    double step,
  ) {
    final at = (t / step).clamp(0.0, keys.length.toDouble());
    final i = at.floor().clamp(0, keys.length - 1);
    final (ax, ay) = keys[i];
    final (bx, by) = i + 1 < keys.length ? keys[i + 1] : (1.0, 1.0);
    final f = at - i;
    final e = f * f * (3 - 2 * f);
    return (ax + (bx - ax) * e, ay + (by - ay) * e);
  }

  /// Pops into the jar, just planted, if [animate] (not with Reduce
  /// Motion).
  void popIn({bool animate = true}) {
    if (animate) _pop(true);
  }

  /// Sprouts from its seed, just watered, if [animate] (not with Reduce
  /// Motion): hidden under the soil while it swells and cracks, then
  /// bursting up, short and squat to tall, and settling ([Sprouting]).
  void sprout({bool animate = true}) {
    _sproutTime = animate ? 0 : null;
  }

  double? _sproutTime;

  /// Whether it's sprouting, from the watering that sprouted it till it
  /// has risen.
  bool get sprouting => _sproutTime != null;

  /// Whether it's still under the soil, sprouting.
  bool get hiddenSprouting {
    final t = _sproutTime;
    return t != null && Sprouting.hiddenAt(t);
  }

  /// A step further along its sowing: it shows [next] (`Plant.sowStep`).
  /// A seed isn't drawn.
  void sow(Plant next) {
    assert(next.plot == _plant.plot && next.type == _plant.type);
    _plant = next;
  }

  /// Waters it: it shows [watered], the same plant watered just now
  /// (`Plant.watered`), at the stage it's at. A seed sprouts.
  void water(Plant watered) {
    assert(watered.plot == _plant.plot && watered.type == _plant.type);
    _plant = watered.copyWith(stage: math.max(watered.stage, stage));
  }

  /// Grows to [next] (a later stage; an earlier one is ignored: it only
  /// ever grows): its slot shows that stage, popping if [animate].
  /// Returns whether it grew.
  bool growTo(int next, {bool animate = true}) {
    if (next <= stage) return false;
    _plant = _plant.copyWith(stage: next, seen: type.growthTo(next));
    _shown = math.max(_shown, next.toDouble());
    _goal = math.max(_goal, _shown);
    _show();
    _pop(animate);
    return true;
  }

  /// Starts a stage's pop if [animate].
  void _pop(bool animate) {
    _popTime = animate ? 0 : null;
    _popKeys = pop;
    _popStep = popFrame;
  }

  /// Puts it in its kind's next color (back to the first after the last),
  /// popping if [animate]. Returns the new color.
  int paintNext({bool animate = true}) {
    final next = (color + 1) % type.colors.length;
    _plant = _plant.copyWith(color: next);
    _show();
    _pop(animate);
    return next;
  }

  /// Where a tap counts as on it, in art pixels: [drawn] (where its
  /// stage's painted pixels are on its canvas) and its soil patch, but at
  /// least [minTapSize] logical pixels each way at [zoom] logical pixels
  /// per art pixel, about their middle.
  Rect hitBox(Rect drawn, {double zoom = 1}) {
    final topLeft = _foot - type.foot;
    final patch = type.patch;
    final box = drawn
        .shift(topLeft)
        .expandToInclude((_foot - patch.foot) & patch.size);
    final least = minTapSize / zoom;
    return Rect.fromCenter(
      center: box.center,
      width: box.width < least ? least : box.width,
      height: box.height < least ? least : box.height,
    );
  }

  /// The least a finger needs, each way, in logical pixels (v1's).
  static const minTapSize = 44.0;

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

  /// How far its top leans with the breeze now, art pixels (right is
  /// positive): it springs toward [leanMax] times the gust where it stands
  /// (`Breeze.gustAt`) and the breeze's steady breath (`Breeze.breathNow`,
  /// so it sways a little between gusts too) and back, overshooting a
  /// little, as a stem would.
  double get lean => _lean;
  double _lean = 0;
  double _leanSpeed = 0;

  /// How far a gust leans a plant's top at its strongest, art pixels.
  static const leanMax = 1.6;

  /// The lean's spring: how stiff, and how damped.
  static const leanStiffness = 26.0;
  static const leanDamping = 4.5;

  /// Shivers as if something stirred in it (a bug hiding behind it, or a
  /// finger looking for one): its top shakes side to side for
  /// [rustleFor], dying away. Not with Reduce Motion.
  void rustle() {
    if (!game.reduceMotion) _rustleTime = 0;
  }

  /// Seconds into its rustle, or null.
  double? _rustleTime;

  /// Whether it's rustling now.
  bool get rustling => _rustleTime != null;

  /// How long a rustle lasts, how far it shakes its top at first (art
  /// pixels) and how quickly (radians a second).
  static const rustleFor = 0.7, rustleLean = 2.4, rustleRate = 30.0;

  // --- misting ---

  /// The mist on it: its droplets and glisten ([PlantMist]), or null
  /// until it's first misted over.
  PlantMist? mist;

  /// How much the mister's breath is on it now, 0 to 1 (easing off once
  /// it moves away), and which way it's going (-1 left, 1 right).
  double _mistOn = 0, _mistWay = 0;

  /// How far the mister's breath leans its top at most, art pixels, and
  /// how much it flutters it.
  static const mistLean = 0.9, mistFlutter = 0.35;

  /// How quickly the breath eases off once the mister moves away.
  static const mistEase = 5.0;

  /// The mister is over it for [dt] seconds, going [way] (-1 left, 1
  /// right, 0 still): droplets settle on [spots] and it glistens
  /// ([PlantMist.spray]), and it sways a little with the mist.
  void mistOver(
    double dt, {
    required double way,
    required List<math.Point<int>> spots,
  }) {
    (mist ??= PlantMist(spots)).spray(dt);
    _mistOn = 1;
    if (way != 0) _mistWay = way.clamp(-1.0, 1.0);
  }

  // --- the dew glow ---

  /// Seconds since it was last misted ([dewGlow]), or null if it isn't
  /// glowing.
  double? _dewTime;

  /// Seconds since its glow began to dry off ([dryDew]), or null.
  double? _dryTime;

  /// The dew glow after a spritz: a soft halo of the window sky's palest
  /// blues round its whole outline, after the trim halo: an inner ring in
  /// [dewColors]' first, a fainter one a pixel further and a faintest one
  /// past that. It blooms in over [dewIn] with a flare past full, breathes
  /// over [dewBreath] seconds while it holds, and once [dewHold] is up
  /// eases over [dewFade] to [dewLinger] of that, still breathing, which
  /// it keeps while the jar's open, till its misting wears off ([dryDew]).
  /// Steady (no flare or breath) with Reduce Motion.
  static const dewColors = (
    inner: Palette.room103,
    middle: Palette.room94,
    outer: Palette.room80,
  );
  static const dewIn = 0.35, dewHold = 10.0, dewFade = 5.0;
  static const dewBreath = 2.0;
  static const dewFlare = 0.35;
  static const dewLow = 0.6, dewHigh = 0.9;
  static const dewLinger = 0.6;

  /// The halo's rings' shares of [dewGlow] (inner, middle, outer).
  static const dewShares = (inner: 1.0, middle: 0.6, outer: 0.28);

  /// Behind the rings a soft bloom of [dewColors]' middle: its silhouette
  /// grown to the outer ring and blurred by [dewBlur] art pixels, at
  /// [dewBloom] of [dewGlow]: soft light, so smooth.
  static const dewBlur = 3.0, dewBloom = 0.85;

  /// Which link of a dew chain it was misted as ([DewChain], 1 alone):
  /// the longer the chain, the brighter and wider its bloom.
  int _dewLink = 1;

  /// Its dew chain link ([_dewLink]).
  int get dewLink => _dewLink;

  /// Seconds until a chain flare fires ([chainFlare]), and since it did.
  double? _flareIn;
  double? _flareTime;

  /// Starts its dew glow over: it was just misted, as [link] of a dew
  /// chain ([DewChain]; 1 alone).
  void glowWithDew({int link = 1}) {
    _dewTime = 0;
    _dryTime = null;
    _dewLink = link;
  }

  /// A newer plant joined its dew chain: in [delay] seconds its glow
  /// flares ([DewChain.flareAt]; not with Reduce Motion) and its hold
  /// starts over, so the chain keeps glowing while it grows. Its breath
  /// keeps its beat.
  void chainFlare(double delay) {
    if (_dewTime == null) return;
    _flareIn = delay;
  }

  void _fireFlare() {
    _flareIn = null;
    final t = _dewTime;
    if (t == null) return;
    const settled = dewIn + 0.5;
    if (t > settled) _dewTime = settled + (t - settled) % dewBreath;
    if (!game.reduceMotion) _flareTime = 0;
  }

  /// Whether it's wearing its dew glow.
  bool get dewy => _dewTime != null;

  /// Whether its glow is still bright from its misting (or a chain flare),
  /// not yet eased to its lingering glow: what keeps it in a dew chain.
  bool get dewBright {
    final t = _dewTime;
    return t != null && _dryTime == null && t < dewHold + dewFade;
  }

  /// Its misting has worn off: its lingering glow fades out over
  /// [dewFade], so it wants misting again.
  void dryDew() {
    if (_dewTime == null || _dryTime != null) return;
    _dryTime = 0;
  }

  /// How much of [dewGlow] is a chain flare's ([chainFlare]) just now.
  double get chainFlareGlow => _dewTime == null
      ? 0
      : switch (_flareTime) {
          final f? => DewChain.flareAt(f),
          null => 0.0,
        };

  /// How strong its dew glow is now, 0 to 1 (a little past 1 at the flare).
  double get dewGlow {
    final t = _dewTime;
    if (t == null) return 0;
    final flare = switch (_flareTime) {
      final f? => DewChain.flareAt(f),
      null => 0.0,
    };
    final dry = switch (_dryTime) {
      final d? => 1 - (d / dewFade).clamp(0.0, 1.0),
      null => 1.0,
    };
    return (_baseGlow(t) + flare) * dry;
  }

  double _baseGlow(double t) {
    final still = game.reduceMotion;
    final breath = still
        ? dewHigh
        : dewLow +
              (dewHigh - dewLow) *
                  (1 + math.cos(2 * math.pi * t / dewBreath)) /
                  2;
    if (t < dewIn) {
      final k = t / dewIn;
      return still ? dewHigh * k : k * (dewHigh + dewFlare);
    }
    if (!still && t < dewIn + 0.5) {
      // Settling from the flare to its breath.
      final k = (t - dewIn) / 0.5;
      return dewHigh + dewFlare * (1 - k) + (breath - dewHigh) * k;
    }
    if (t < dewHold) return breath;
    final k = ((t - dewHold) / dewFade).clamp(0.0, 1.0);
    return breath * (1 - (1 - dewLinger) * k);
  }

  void _updateDew(double dt) {
    if (_flareTime case final f?) {
      _flareTime = f + dt >= DewChain.flareFor ? null : f + dt;
    }
    if (_flareIn case final w?) {
      if (w - dt <= 0) {
        _fireFlare();
      } else {
        _flareIn = w - dt;
      }
    }
    final t = _dewTime;
    if (t == null) return;
    _dewTime = t + dt;
    if (_dryTime case final d?) {
      _dryTime = d + dt;
      if (d + dt >= dewFade) {
        _dewTime = _dryTime = _flareIn = _flareTime = null;
      }
    }
  }

  // --- its mist sections ---

  /// While the mister's out and it wants mist (`TerrariumGame
  /// .wantsMistZones`), its outline wears the dew glow's rings split into
  /// its mist zones' sections (`TerrariumGame.mistSections`): a section
  /// still dry in warm golds ([dryColors]), breathing between [dryLow] and
  /// [dryHigh] over [dryBreath] in a wave round the plant ([dryStep]
  /// radians a section, so they read as parts to fill), one misted in the
  /// dew's blues ([dewColors]), flaring to [sectionFlare] over
  /// [sectionIn] as it turns and settling to [sectionHeld] by
  /// [sectionSettle], each with the dew glow's soft bloom behind its
  /// rings. Once all are blue the whole dew glow blooms in over
  /// them ([dewIn]) as they give way to it, so it's one glow. Steady with
  /// Reduce Motion.
  static const dryColors = (
    inner: Palette.cream2,
    middle: Palette.glow3,
    outer: Palette.glow2,
  );
  static const dryLow = 0.55, dryHigh = 1.0, dryBreath = 1.6, dryStep = 1.1;
  static const sectionIn = 0.12, sectionSettle = 0.5;
  static const sectionFlare = 1.4, sectionHeld = 1.0;

  /// Its sections' clock, and when each misted section turned blue on it.
  double _sectionClock = 0;
  final _sectionAt = <int, double>{};

  /// Section [zone] of it was just misted (`TerrariumGame.sprayOn`).
  void sectionMisted(int zone) => _sectionAt[zone] = _sectionClock;

  /// How strong dry section [zone]'s glow is now.
  double _dryGlow(int zone) => game.reduceMotion
      ? (dryLow + dryHigh) / 2
      : dryLow +
            (dryHigh - dryLow) *
                (0.5 +
                    0.5 *
                        math.sin(
                          2 * math.pi * _sectionClock / dryBreath -
                              zone * dryStep,
                        ));

  /// How strong misted section [zone]'s glow is now.
  double _misted(int zone) {
    final since = _sectionClock - (_sectionAt[zone] ?? -9);
    if (game.reduceMotion || since >= sectionSettle) return sectionHeld;
    if (since < sectionIn) return sectionFlare * since / sectionIn;
    final k = (since - sectionIn) / (sectionSettle - sectionIn);
    return sectionFlare + (sectionHeld - sectionFlare) * k;
  }

  /// Draws its mist sections round [slot] with [draw] (shifted), under it.
  void _renderSections(
    ui.Canvas canvas,
    void Function(SpriteSlot slot, ui.Offset shift) draw,
  ) {
    final masks = game.mistSections(type);
    if (masks.isEmpty) return;
    final t = _dewTime;
    // Giving way to the dew glow as it blooms in.
    final handoff = t != null && t < dewIn
        ? sectionHeld * (1 - t / dewIn)
        : 0.0;
    final zoned = game.misting && game.wantsMistZones(this);
    if (!zoned && handoff <= 0) return;
    final filled = game.mistFill[plant.plot]?.filled ?? const <int>{};
    const pad = MistZones.maskPad * 1.0;
    final bounds = (ui.Offset.zero & type.size).inflate(pad);
    final maskPaint = ui.Paint()..blendMode = ui.BlendMode.dstIn;
    for (var i = 0; i < masks.length; i++) {
      final (colors, a) = !zoned
          ? (dewColors, handoff)
          : filled.contains(i)
          ? (dewColors, _misted(i))
          : (dryColors, _dryGlow(i));
      if (a <= 0) continue;
      canvas.saveLayer(bounds, ui.Paint());
      // The dew glow's soft bloom behind its rings, in the section's colors.
      canvas.saveLayer(
        bounds,
        ui.Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: dewBlur, sigmaY: dewBlur)
          ..colorFilter = ui.ColorFilter.mode(
            colors.middle.withValues(alpha: (a * dewBloom).clamp(0.0, 1.0)),
            ui.BlendMode.srcIn,
          ),
      );
      for (final d in _furthest) {
        draw(slot, d);
      }
      canvas.restore();
      for (final (ring, color, share) in [
        (_furthest, colors.outer, dewShares.outer),
        (_further, colors.middle, dewShares.middle),
        (_around, colors.inner, dewShares.inner),
      ]) {
        canvas.saveLayer(
          bounds,
          ui.Paint()
            ..colorFilter = ui.ColorFilter.mode(
              color.withValues(alpha: (a * share).clamp(0.0, 1.0)),
              ui.BlendMode.srcIn,
            ),
        );
        for (final d in ring) {
          draw(slot, d);
        }
        canvas.restore();
      }
      canvas.drawImage(masks[i], const ui.Offset(-pad, -pad), maskPaint);
      canvas.restore();
    }
  }

  /// Draws its dew glow round [slot] with [draw] (shifted), under it.
  void _renderDew(
    ui.Canvas canvas,
    void Function(SpriteSlot slot, ui.Offset shift) draw,
  ) {
    final a = dewGlow;
    if (a <= 0) return;
    final blur = dewBlur * DewChain.blurScale(_dewLink);
    final bloom = dewBloom * DewChain.bloomScale(_dewLink);
    canvas.saveLayer(
      (ui.Offset.zero & type.size).inflate(blur * 4),
      ui.Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur)
        ..colorFilter = ui.ColorFilter.mode(
          dewColors.middle.withValues(alpha: (a * bloom).clamp(0.0, 1.0)),
          ui.BlendMode.srcIn,
        ),
    );
    for (final d in _furthest) {
      draw(slot, d);
    }
    canvas.restore();
    for (final (ring, color, share) in [
      (_furthest, dewColors.outer, dewShares.outer),
      (_further, dewColors.middle, dewShares.middle),
      (_around, dewColors.inner, dewShares.inner),
    ]) {
      canvas.saveLayer(
        (ui.Offset.zero & type.size).inflate(4),
        ui.Paint()
          ..colorFilter = ui.ColorFilter.mode(
            color.withValues(alpha: (a * share).clamp(0.0, 1.0)),
            ui.BlendMode.srcIn,
          ),
      );
      for (final d in ring) {
        draw(slot, d);
      }
      canvas.restore();
    }
  }

  void _sway(double dt) {
    if (game.reduceMotion || !game.isLoaded) {
      _lean = _leanSpeed = 0;
      _mistOn = 0;
      return;
    }
    _mistOn = math.max(0, _mistOn - dt * mistEase);
    var rustle = 0.0;
    if (_rustleTime case final t?) {
      final left = 1 - t / rustleFor;
      rustle = rustleLean * left * math.sin(t * rustleRate);
      _rustleTime = left <= 0 ? null : t + dt;
    }
    final breeze = game.breeze;
    final target =
        rustle +
        leanMax * (breeze.gustAt(_foot) + breeze.breathNow(_foot)) +
        _mistOn *
            (mistLean * _mistWay +
                mistFlutter * math.sin((mist?.time ?? 0) * 17));
    final (n, h) = SpringSteps.of(dt);
    for (var i = 0; i < n; i++) {
      final accel = leanStiffness * (target - _lean) - leanDamping * _leanSpeed;
      _leanSpeed += accel * h;
      _lean += _leanSpeed * h;
    }
  }

  /// Whether it's growing where the player should see it: sprouting,
  /// having its grown-up finale, or gliding through its frames (or about
  /// to, within [makeWayLead]). Plants in front of it make way
  /// (`TerrariumGame.makeWayOf`).
  bool get showingGrowth =>
      sprouting ||
      _finaleTime != null ||
      (gliding && !_plant.isSeed && _wait <= makeWayLead);

  /// How long before a glide starts the plants in front start to make way.
  static const makeWayLead = 0.4;

  /// Which way it's stepping aside for a plant growing behind it (-1 left,
  /// 1 right, 0 not), held [makeWayLinger] after that plant is done, so it
  /// springs back after the pop.
  int get makesWay => _makesWay;
  int _makesWay = 0;
  double _wayHeld = 0;

  /// How long it stays aside once the plant behind it has stopped growing.
  static const makeWayLinger = 0.8;

  /// How far its top bends aside making way, art pixels (added to [lean]
  /// as drawn).
  double get aside => _aside;
  double _aside = 0;
  double _asideSpeed = 0;

  /// How far its top bends making way, at most, art pixels.
  static const makeWayLean = 14.0;

  /// The bend's spring: softer than the breeze's, overshooting a little,
  /// as a stem pushed aside and let go.
  static const makeWayStiffness = 16.0;
  static const makeWayDamping = 5.0;

  /// How opaque it's drawn making way, at most see-through: the plant
  /// behind shows through what still covers it.
  double get opacity => _opacity;
  double _opacity = 1;

  /// How see-through it goes making way, and how fast (shares a second).
  static const makeWayOpacity = 0.55;
  static const makeWayFade = 2.5;

  /// How far its top bends aside as a bug walks through it, at most, art
  /// pixels (`TerrariumGame.brushOf`).
  static const brushLean = 5.0;

  /// How see-through it goes, at most, with a bug walking through just
  /// behind it, so the bug shows through as it comes out in front.
  static const brushOpacity = 0.4;

  /// How fast it fades for a bug walking through it and back, shares a
  /// second: quick enough to keep up with the bug.
  static const brushFade = 3.0;

  /// How fast it fades as it's picked up and back as it's put down,
  /// shares a second: quicker than making way, so it answers the finger.
  static const liftFade = 8.0;

  void _makeWay(double dt) {
    if (!game.isLoaded) {
      _makesWay = 0;
      _aside = _asideSpeed = 0;
      _opacity = lifted ? liftedOpacity : 1;
      return;
    }
    final brush = game.brushOf(this);
    final seeThrough = brush.behind
        ? 1 - (1 - brushOpacity) * brush.strength
        : 1.0;
    if (game.reduceMotion) {
      // Nothing bends, but a bug walking through still shows through it.
      _makesWay = 0;
      _aside = _asideSpeed = 0;
      _opacity = lifted ? liftedOpacity : seeThrough;
      return;
    }
    final side = game.makeWayOf(this);
    if (side != 0) {
      _makesWay = side;
      _wayHeld = makeWayLinger;
    } else if (_makesWay != 0) {
      _wayHeld -= dt;
      if (_wayHeld <= 0) _makesWay = 0;
    }
    final target =
        makeWayLean * _makesWay + brushLean * brush.side * brush.strength;
    final (n, h) = SpringSteps.of(dt);
    for (var i = 0; i < n; i++) {
      final accel =
          makeWayStiffness * (target - _aside) - makeWayDamping * _asideSpeed;
      _asideSpeed += accel * h;
      _aside += _asideSpeed * h;
    }
    if (target == 0 && _aside.abs() < 0.05 && _asideSpeed.abs() < 0.05) {
      _aside = _asideSpeed = 0;
    }
    final goal = lifted
        ? liftedOpacity
        : math.min(_makesWay == 0 ? 1.0 : makeWayOpacity, seeThrough);
    final step =
        (lifted
            ? liftFade
            : _makesWay == 0
            ? brushFade
            : makeWayFade) *
        dt;
    _opacity = _opacity < goal
        ? math.min(goal, _opacity + step)
        : math.max(goal, _opacity - step);
  }

  /// How far the row [row] of its canvas is drawn aside when its top leans
  /// [lean]: nothing at its foot, the most at its top, bending more toward
  /// the top, to whole physical pixels ([scale] to an art pixel).
  static double leanOfRow({
    required double row,
    required double footRow,
    required double lean,
    required int scale,
  }) {
    if (footRow <= 0) return 0;
    final h = ((footRow - row) / footRow).clamp(0.0, 1.0);
    return (lean * math.pow(h, 1.6) * scale).roundToDouble() / scale;
  }

  @override
  void update(double dt) {
    _sway(dt);
    mist?.update(dt);
    _updateDew(dt);
    _sectionClock += dt;
    if (!game.misting || game.mistFill[plant.plot] == null) _sectionAt.clear();
    _makeWay(dt);
    _updatePieces(dt);
    _updateBites(dt);
    if (_finaleTime != null) {
      _playFinale(dt);
    } else if (gliding && !_plant.isSeed && !sprouting) {
      _glide(dt);
    }
    final s = _sproutTime;
    if (s != null) {
      final next = s + dt;
      _sproutTime = next >= Sprouting.risen || game.reduceMotion ? null : next;
    }
    final t = _popTime;
    if (t == null) return;
    final next = t + dt;
    _popTime = next >= _popKeys.length * _popStep || game.reduceMotion
        ? null
        : next;
  }

  @override
  void render(ui.Canvas canvas) {
    if (_plant.isSeed || hiddenSprouting) return;
    if (_opacity >= 1) return _render(canvas);
    canvas.saveLayer(
      null,
      ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, _opacity),
    );
    _render(canvas);
    canvas.restore();
  }

  void _render(ui.Canvas canvas) {
    final s = _sproutTime;
    final k = (s == null ? null : Sprouting.riseAt(s)) ?? popFrameNow;
    if (k == null) {
      final f = _finaleTime;
      final tremble = ui.Offset(
        f == null ? 0 : Finale.trembleAt(f).toDouble(),
        0,
      );
      _renderDew(
        canvas,
        (slot, shift) => _renderLeaning(canvas, slot, shift + tremble),
      );
      _renderSections(
        canvas,
        (slot, shift) => _renderLeaning(canvas, slot, shift + tremble),
      );
      _renderLeaning(canvas, slot, tremble);
      if (_regrow case final r?) _renderLeaning(canvas, r.slot, tremble);
      _renderPieces(
        canvas,
        (slot, shift) => _renderLeaning(canvas, slot, shift + tremble),
      );
      _renderMist(canvas, tremble);
      return;
    }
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
    void shifted(SpriteSlot slot, ui.Offset shift) {
      canvas
        ..save()
        ..translate(shift.dx, shift.dy);
      slot.render(canvas);
      canvas.restore();
    }

    _renderDew(canvas, shifted);
    _renderSections(canvas, shifted);
    slot.render(canvas);
    _regrow?.slot.render(canvas);
    _renderPieces(canvas, (slot, shift) {
      canvas
        ..save()
        ..translate(shift.dx, shift.dy);
      slot.render(canvas);
      canvas.restore();
    });
    canvas.restore();
  }

  /// Draws its droplets of mist ([mist]), leaning with it.
  void _renderMist(ui.Canvas canvas, ui.Offset shift) {
    final m = mist;
    if (m == null || !m.showing) return;
    final scale = game.fit?.scale ?? 1;
    final footRow = type.foot.dy;
    canvas
      ..save()
      ..translate(shift.dx, shift.dy);
    m.render(
      canvas,
      (row) => leanOfRow(
        row: row.toDouble(),
        footRow: footRow,
        lean: _lean + _aside,
        scale: scale,
      ),
      still: game.reduceMotion,
    );
    canvas.restore();
  }

  /// Draws [slot] (it, or a piece of its overgrowth), [shift] aside,
  /// leaning with the breeze ([lean]): its rows slid aside in bands, each
  /// by its [leanOfRow], so it bends from its foot.
  void _renderLeaning(ui.Canvas canvas, SpriteSlot slot, ui.Offset shift) {
    final scale = game.fit?.scale ?? 1;
    final footRow = type.foot.dy;
    final lean = _lean + _aside;
    if (leanOfRow(row: 0, footRow: footRow, lean: lean, scale: scale) == 0) {
      if (shift == ui.Offset.zero) return slot.render(canvas);
      final all = ui.Offset.zero & type.size;
      return slot.batch.renderPart(canvas, slot, all, all.shift(shift));
    }
    final w = type.size.width, rows = type.size.height.toInt();
    var start = 0;
    var aside = leanOfRow(row: 0, footRow: footRow, lean: lean, scale: scale);
    for (var r = 1; r <= rows; r++) {
      final next = r == rows
          ? double.nan
          : leanOfRow(
              row: r.toDouble(),
              footRow: footRow,
              lean: lean,
              scale: scale,
            );
      if (next == aside) continue;
      final part = ui.Rect.fromLTWH(0, start.toDouble(), w, (r - start) * 1.0);
      slot.batch.renderPart(
        canvas,
        slot,
        part,
        part.shift(ui.Offset(aside, 0) + shift),
      );
      start = r;
      aside = next;
    }
  }

  @override
  void onRemove() {
    slot.remove();
    _endRegrow();
    for (final s in _pieces.values) {
      s.remove();
    }
    for (final f in _falling) {
      f.slot.remove();
    }
    _pieces.clear();
    _falling.clear();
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
    size = Vector2(patch.size.width, patch.size.height);
    follow();
  }

  final PlantSprite plant;

  /// Where it's lit, in its batch (one per patch and kind of plant, a cell
  /// per stage: the plant's shadow is drawn into each cell's occlusion;
  /// then a row of them wet).
  final SpriteSlot slot;

  /// Whether its soil is wet (the plant's been watered and it hasn't
  /// dried): it shows its wet cell, darker ([SoilPatch.wet]).
  bool get wet => _wet;
  bool _wet = false;
  set wet(bool value) {
    if (value == _wet) return;
    _wet = value;
    follow();
  }

  /// Stands where the plant stands now, showing its shadow at its stage.
  void follow() {
    final topLeft = plant.foot - plant.type.patch.foot;
    position = Vector2(topLeft.dx, topLeft.dy);
    slot
      ..cell = plant.stage + (_wet ? plant.type.stages.length : 0)
      ..offset = topLeft
      ..depth = plant.hazeDepth;
    updateDepth();
  }

  /// Sorted by its top row, not the plant's foot: it lies flat, so a bug
  /// walking across its back is drawn over it, never with its feet under it.
  @override
  double get footY => plant.patchTop - PlantSprite.step;

  /// A seed's soil shows from its first scoop (`Plant.sowing`), its hole
  /// and mound drawn on it (`SowingSprite`).
  @override
  void render(ui.Canvas canvas) {
    if (plant.plant.sowing == 0) return;
    slot.render(canvas);
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
