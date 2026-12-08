import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/sowing.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';

/// What a tap while sowing did (`TerrariumGame.sowTapAt`).
enum SowTap {
  /// It dug a scoop out of the hole; there's more to dig.
  dug,

  /// It dug the last scoop: the hole is ready for the seed.
  holeDug,

  /// It dropped the seed in.
  seeded,

  /// It patted the soil back in; there's more to pat.
  patted,

  /// It patted the last: the seed is in and covered, waiting for water.
  covered,

  /// It landed away from the plot being sown.
  missed,
}

/// Draws one coarse pixel at ([x], [y]) coarse pixels from [origin].
void _pixel(ui.Canvas canvas, ui.Offset origin, num x, num y, ui.Color color) {
  const c = TerrariumArt.coarse * 1.0;
  canvas.drawRect(
    ui.Rect.fromLTWH(origin.dx + x * c, origin.dy + y * c, c, c),
    ui.Paint()
      ..isAntiAlias = false
      ..color = color,
  );
}

/// Eases out: fast, then settling.
double _out(double k) => 1 - math.pow(1 - k.clamp(0.0, 1.0), 3).toDouble();

/// Eases in: slow, then fast (a fall, a plunge).
double _in(double k) => math.pow(k.clamp(0.0, 1.0), 2).toDouble();

/// Eases out past the end and back (a landing with a little give).
double _back(double k) {
  final t = k.clamp(0.0, 1.0) - 1;
  const s = 1.70158;
  return 1 + t * t * ((s + 1) * t + s);
}

/// A seed's sowing on the ground ([PlantSprite] of a seed, `Plant.sowing`):
/// the hole as it's dug (deeper and darker each scoop, `Sowing.holeDepth`)
/// with its mound of dug soil beside it (`Sowing.moundSize`), the seed in
/// the hole once dropped, the soil pushed back and patted over it; once
/// patted down, a seed packet on a twig standing in its soil patch, so
/// it's plain what's planted there till it sprouts. It shows the steps
/// the trowel has struck so far ([SowingEffects.shown]), not the taps, so
/// the ground changes as the trowel lands; the hole and mound ease to
/// their new size ([ease]) as the scoops land. The twig grows up and the
/// packet drops onto it and sways ([packetIn]); when the seed sprouts the
/// packet hops off and fades ([packetOut]), and then it goes. On whole
/// coarse pixels in the soil patch's browns, sorted with the plant's soil.
/// With Reduce Motion it all just shows.
class SowingSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  SowingSprite(this.plant) {
    final patch = plant.type.patch;
    final topLeft = plant.foot - patch.foot;
    position = Vector2(
      TerrariumArt.snapCoarse(topLeft.dx),
      TerrariumArt.snapCoarse(topLeft.dy),
    );
    size = Vector2(patch.size.width, patch.size.height);
    updateDepth();
    final steps = plant.plant.sowing ?? 0;
    _depth = Sowing.holeDepth(steps);
    _mound = Sowing.moundSize(steps);
    // Already patted down (a saved seed): the packet's just there.
    if (plant.plant.sown) _packet = packetIn;
  }

  final PlantSprite plant;

  /// The hole's middle, in coarse pixels on the patch.
  ui.Offset get holeAt {
    final f = plant.type.patch.foot;
    const c = TerrariumArt.coarse;
    return ui.Offset((f.dx / c).roundToDouble(), (f.dy / c).roundToDouble());
  }

  /// Where the mound of dug soil sits, in coarse pixels from [holeAt]: to
  /// the hole's right, a little in front.
  static const moundFrom = ui.Offset(10, 1);

  /// The hole's half-width and half-height at its widest, in coarse pixels.
  static const holeHalf = (7.0, 2.7);

  /// Where the seed packet's twig stands, in coarse pixels from [holeAt].
  static const packetFrom = ui.Offset(11, -1);

  /// How quickly the hole and the mound reach their new size, per second
  /// (the share of the way left they go).
  static const ease = (hole: 16.0, mound: 7.0);

  /// Seconds the packet takes to come in (its twig grows, it drops on and
  /// sways), and to hop off and fade once the seed sprouts.
  static const packetIn = 0.9, packetOut = 0.45;

  double _depth = 0, _mound = 0;
  double? _packet, _gone;

  /// The steps it shows: the trowel's struck steps while it's being sown,
  /// else the plant's.
  int? get shown {
    final e = game.sowingEffects;
    if (e != null && e.plant == plant) return e.shown;
    return plant.plant.sowing;
  }

  @override
  double get footY => plant.footY - PlantSprite.step;

  @override
  void update(double dt) {
    if (!plant.isMounted) return removeFromParent();
    final still = game.reduceMotion;
    if (!plant.plant.isSeed) {
      // Sprouted: the packet hops off, then it goes.
      final g = (_gone ?? 0) + dt;
      if (still || _packet == null || g >= packetOut) return removeFromParent();
      _gone = g;
      return;
    }
    final steps = shown ?? 0;
    final depth = Sowing.holeDepth(steps), mound = Sowing.moundSize(steps);
    if (still) {
      _depth = depth;
      _mound = mound;
    } else {
      _depth += (depth - _depth) * math.min(1, dt * ease.hole);
      _mound += (mound - _mound) * math.min(1, dt * ease.mound);
    }
    if (Sowing.phaseOf(steps) == SowPhase.water) {
      _packet = still ? packetIn : math.min(packetIn, (_packet ?? 0) + dt);
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final hole = holeAt;
    final gone = _gone;
    if (gone != null) {
      final k = gone / packetOut;
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, 1 - _in(k)),
      );
      renderPacket(canvas, hole + packetFrom, drop: 4 * math.sin(math.pi * k));
      canvas.restore();
      return;
    }
    final steps = shown;
    if (steps == null) return;
    if (_packet case final t?) return _renderPacketIn(canvas, hole, t);
    // The soil turned over where it'll go back in, once patting starts.
    if (Sowing.phaseOf(steps) == SowPhase.pat) _turned(canvas, hole);
    if (_depth > 0.04) _hole(canvas, hole, _depth);
    if (_mound > 0.04) _mound_(canvas, hole + moundFrom, _mound);
    if (Sowing.seedShows(steps)) {
      renderSeed(canvas, ui.Offset.zero, hole.dx, hole.dy);
    }
  }

  /// The packet coming in, [t] seconds along: the twig grows up out of the
  /// soil, then the packet drops onto it and sways to a stop.
  void _renderPacketIn(ui.Canvas canvas, ui.Offset hole, double t) {
    final at = hole + packetFrom;
    const grow = 0.25, fall = 0.2;
    if (t < grow) {
      return renderPacket(
        canvas,
        at,
        twig: (twigRows * _out(t / grow)).round().clamp(1, twigRows),
      );
    }
    final f = (t - grow) / fall;
    if (f < 1) {
      return renderPacket(canvas, at, drop: 8 * (1 - _in(f)));
    }
    final s = (t - grow - fall) / (packetIn - grow - fall);
    final lean = (1.6 * (1 - s) * math.sin(s * math.pi * 3)).round();
    renderPacket(canvas, at, lean: lean);
  }

  /// Whether the coarse pixel ([x], [y]) from an oval's middle is inside it,
  /// [rx] by [ry] coarse pixels.
  static bool _inOval(int x, int y, double rx, double ry) {
    final dx = (x + 0.5) / rx - 0.5 / rx, dy = (y + 0.5) / ry - 0.5 / ry;
    return dx * dx + dy * dy <= 1;
  }

  /// The patted earth where the hole was: loose soil with crumbs on top.
  void _turned(ui.Canvas canvas, ui.Offset at) {
    final (hx, hy) = holeHalf;
    for (var y = -5; y <= 5; y++) {
      for (var x = -11; x <= 11; x++) {
        if (!_inOval(x, y, hx + 0.5, hy)) continue;
        final lump = (x * 7 + y * 13) % 5 == 0;
        _pixel(
          canvas,
          ui.Offset.zero,
          at.dx + x,
          at.dy + y,
          lump ? Palette.wood12 : (y < 0 ? Palette.wood7 : Palette.wood5),
        );
      }
    }
  }

  /// The hole, [depth] (0 to 1) dug: wider and darker as it deepens, its
  /// far lip lit, its deep middle near black.
  void _hole(ui.Canvas canvas, ui.Offset at, double depth) {
    final (hx, hy) = holeHalf;
    final rx = hx * (0.45 + 0.55 * depth), ry = hy * (0.6 + 0.4 * depth);
    for (var y = -5; y <= 5; y++) {
      for (var x = -11; x <= 11; x++) {
        if (_inOval(x, y, rx, ry)) {
          final r = math.sqrt(
            math.pow(x / rx, 2) + math.pow((y + 0.5) / ry, 2),
          );
          final color = r < depth * 0.6
              ? Palette.bark1
              : r < depth * 0.85
              ? Palette.bark2
              : r < 0.85
              ? Palette.wood0
              : Palette.wood1;
          _pixel(canvas, ui.Offset.zero, at.dx + x, at.dy + y, color);
        } else if (_inOval(x, y + 1, rx, ry)) {
          // The far lip, catching the light.
          _pixel(canvas, ui.Offset.zero, at.dx + x, at.dy + y, Palette.wood9);
        }
      }
    }
  }

  /// The mound of dug soil, [size] (0 to 1) of its full height: a little
  /// dome, lit on its top left (the sun's side), shaded on its right and
  /// foot, with a few pale lumps.
  void _mound_(ui.Canvas canvas, ui.Offset base, double size) {
    final rows = math.max(1, (4 * size).round());
    final wide = 2 + 2.5 * size;
    int halfAt(int k) {
      final share = (k + 0.5) / rows;
      return (wide * math.sqrt(1 - share * share)).round();
    }

    // Its shadow on the soil, down and to the right of it.
    final foot = halfAt(0);
    for (var x = -foot + 1; x <= foot + 1; x++) {
      _pixel(canvas, ui.Offset.zero, base.dx + x, base.dy + 1, Palette.wood1);
    }
    for (var k = 0; k < rows; k++) {
      final half = halfAt(k);
      for (var x = -half; x <= half; x++) {
        final top = k == rows - 1 || (k < rows - 1 && halfAt(k + 1) < x.abs());
        final color = (x * 5 + k * 3) % 11 == 0
            ? Palette.wood12
            : top && x <= 0
            ? Palette.wood12
            : top
            ? Palette.wood9
            : x == half
            ? Palette.wood3
            : x > half / 2
            ? Palette.wood5
            : Palette.wood7;
        _pixel(canvas, ui.Offset.zero, base.dx + x, base.dy - k, color);
      }
    }
  }

  /// The seed, at ([x], [y]) coarse pixels from [origin]: a little brown
  /// bean with a pale glint.
  static void renderSeed(ui.Canvas canvas, ui.Offset origin, num x, num y) {
    // A bean three wide and two high, outlined, lit on its top left.
    for (var dy = -1; dy <= 2; dy++) {
      for (var dx = -1; dx <= 3; dx++) {
        final inside = dx >= 0 && dx <= 2 && dy >= 0 && dy <= 1;
        final corner = (dx == -1 || dx == 3) && (dy == -1 || dy == 2);
        if (corner) continue;
        final color = !inside
            ? Palette.bark1
            : dx == 0 && dy == 0
            ? Palette.cream2
            : dy == 0
            ? Palette.bark7
            : Palette.bark4;
        _pixel(canvas, origin, x + dx - 1, y + dy - 1, color);
      }
    }
  }

  /// The seed packet on its twig, the twig's foot at [at] (coarse pixels
  /// on the patch), so a patted-down seed shows what's planted: [twig] of
  /// its rows grown up so far, the packet [drop] coarse pixels above where
  /// it hangs (none once it's landed) and leaning [lean] pixels sideways.
  static void renderPacket(
    ui.Canvas canvas,
    ui.Offset at, {
    int twig = twigRows,
    double drop = 0,
    int lean = 0,
  }) {
    for (var y = 0; y < twig; y++) {
      _pixel(canvas, ui.Offset.zero, at.dx, at.dy - y, Palette.bark4);
    }
    if (twig < twigRows) return;
    // The packet, hung on the twig's top: an outline, pale paper, a rosy
    // band with the plant's color.
    const w = 6, h = 7;
    final left = at.dx - 2 + lean, top = at.dy - 15 - drop.round();
    for (var y = -1; y <= h; y++) {
      for (var x = -1; x <= w; x++) {
        final edge = x < 0 || y < 0 || x == w || y == h;
        final color = edge
            ? Palette.wood1
            : y == 3 || y == 4
            ? Palette.rose5
            : y == 0 && x <= 1
            ? Palette.cream3
            : Palette.cream2;
        _pixel(canvas, ui.Offset.zero, left + x, top + y, color);
      }
    }
  }

  /// How tall the packet's twig is, in coarse pixels.
  static const twigRows = 10;
}

/// A bit of soil (or the seed, or dust) on its way somewhere: from [from]
/// to [to] (art pixels) over [time] seconds, along an arc [arc] art pixels
/// high, fading if [fades].
class _Bit {
  _Bit({
    required this.from,
    required this.to,
    required this.color,
    required this.time,
    this.arc = 0,
    this.fades = false,
    this.delay = 0,
  });

  final ui.Offset from, to;
  final ui.Color color;
  final double time, arc, delay;
  final bool fades;
  double t = 0;

  bool get done => t >= delay + time;

  double get share => ((t - delay) / time).clamp(0.0, 1.0);

  ui.Offset get at {
    final k = share;
    final p = ui.Offset.lerp(from, to, k)!;
    return p - ui.Offset(0, arc * 4 * k * (1 - k));
  }
}

/// What the trowel is doing.
enum _MoveKind {
  /// Coming down from above to hover over the hole.
  enter,

  /// A dig: a little dip, a high swing up, a hang, a plunge into the hole
  /// (the strike), stuck a beat, then pulled back up.
  dig,

  /// The hole's dug: lifted out and laid down beside it, turning onto its
  /// back, while the seed floats down over the hole.
  toRest,

  /// The seed drops into the hole and bounces.
  sow,

  /// Picked up and carried over the hole, on its back, to pat.
  toHole,

  /// A pat: raised, then slapped down flat (the strike), and back up.
  pat,

  /// Patted down: it rises up and away, fading.
  leave,
}

/// One move of the trowel: [time] seconds long, striking (the ground
/// changes to [steps], the finger feels [tap]) at [strikeAt].
class _Move {
  _Move(this.kind, this.time, {this.strikeAt, this.tap, this.steps});

  final _MoveKind kind;
  final double time;
  final double? strikeAt;
  final SowTap? tap;
  final int? steps;
  double t = 0;
  bool struck = false;
}

/// The trowel over the plot being sown, and what flies off it. Each tap is
/// a move ([play]), played in turn; a tap while one plays finishes the rest
/// at once, so it never lags the finger. The ground ([shown]), the finger's
/// haptic and the hint change when it strikes (`TerrariumGame.onSowStrike`),
/// not on the tap. A dig swings it high overhead and plunges it in;
/// scoops of soil arc onto the mound, and dust puffs up from the last.
/// Then it's laid down beside the hole as the seed floats down over it;
/// the seed drops in and bounces; it's carried over the hole, turning onto
/// its back, and each pat slaps down with a ring of crumbs. Patted down, it
/// rises away and fades, and then sowing's done (`TerrariumGame.onSowDone`).
/// All on whole coarse pixels over the ground ([Depth.guide]). With Reduce
/// Motion nothing moves or flies: each tap strikes at once.
class SowingEffects extends Component with HasGameReference<TerrariumGame> {
  SowingEffects(this.plant, {math.Random? random})
    : _random = random ?? math.Random(),
      shown = plant.plant.sowing ?? 0,
      super(priority: Depth.guide);

  final PlantSprite plant;
  final math.Random _random;
  final _bits = <_Bit>[];
  final _moves = <_Move>[];

  /// The steps the trowel has struck so far: what the ground shows.
  int shown;

  double _time = 0;

  /// Seconds of each move.
  static const enterTime = 0.42,
      digTime = 0.5,
      digStrike = 0.32,
      toRestTime = 0.5,
      sowTime = 0.36,
      sowStrike = 0.22,
      toHoleTime = 0.42,
      patTime = 0.42,
      patStrike = 0.25,
      leaveTime = 0.4;

  /// How high the trowel swings over the hole, in coarse pixels: a dig,
  /// and a pat.
  static const digSwing = 20.0, patSwing = 13.0;

  /// Where the trowel hovers, in coarse pixels from the hole: point down
  /// to dig (its tip), on its back to pat (its blade's underside), and
  /// lying beside it while the seed goes in.
  static const digHover = ui.Offset(0, -4),
      patHover = ui.Offset(0, -5),
      rest = ui.Offset(-18, 3);

  /// Where the seed waits over the hole before it's dropped, in coarse
  /// pixels from it.
  static const seedHover = -8.0;

  bool _done = false;

  /// Whether anything is still moving.
  bool get busy => _bits.isNotEmpty || _moves.isNotEmpty;

  bool get _still => game.reduceMotion;

  @override
  void onMount() {
    if (!_still && Sowing.phaseOf(shown) == SowPhase.dig) {
      _moves.add(_Move(_MoveKind.enter, enterTime));
    }
  }

  /// The hole's middle, in art pixels.
  ui.Offset get _hole {
    final patch = plant.type.patch;
    final topLeft = plant.foot - patch.foot;
    const c = TerrariumArt.coarse;
    return ui.Offset(
      TerrariumArt.snapCoarse(topLeft.dx) +
          (patch.foot.dx / c).roundToDouble() * c,
      TerrariumArt.snapCoarse(topLeft.dy) +
          (patch.foot.dy / c).roundToDouble() * c,
    );
  }

  /// Plays a tap's step, [tap], which took the seed to [steps]: a dig, the
  /// seed, a pat, and after the hole's dug, the seed and the last pat, the
  /// move that carries on to the next part.
  void play(SowTap tap, int steps) {
    _finishMoves();
    if (_still) {
      shown = steps;
      game.sowStruck(tap);
      if (tap == SowTap.covered) _finish();
      return;
    }
    switch (tap) {
      case SowTap.dug:
      case SowTap.holeDug:
        _moves.add(
          _Move(
            _MoveKind.dig,
            digTime,
            strikeAt: digStrike,
            tap: tap,
            steps: steps,
          ),
        );
        if (tap == SowTap.holeDug) {
          _moves.add(_Move(_MoveKind.toRest, toRestTime));
        }
      case SowTap.seeded:
        _moves
          ..add(
            _Move(
              _MoveKind.sow,
              sowTime,
              strikeAt: sowStrike,
              tap: tap,
              steps: steps,
            ),
          )
          ..add(_Move(_MoveKind.toHole, toHoleTime));
      case SowTap.patted:
      case SowTap.covered:
        _moves.add(
          _Move(
            _MoveKind.pat,
            patTime,
            strikeAt: patStrike,
            tap: tap,
            steps: steps,
          ),
        );
        if (tap == SowTap.covered) {
          _moves.add(_Move(_MoveKind.leave, leaveTime));
        }
      case SowTap.missed:
        break;
    }
  }

  /// Finishes every move still to play at once, striking what hasn't.
  void _finishMoves() {
    for (final m in _moves) {
      if (!m.struck && m.strikeAt != null) _strike(m);
      if (m.kind == _MoveKind.leave) _finish();
    }
    _moves.clear();
  }

  /// [move] strikes: the ground shows its step, soil flies, and the finger
  /// feels it.
  void _strike(_Move move) {
    move.struck = true;
    shown = move.steps ?? shown;
    if (!_still) {
      switch (move.kind) {
        case _MoveKind.dig:
          _scoop(last: move.tap == SowTap.holeDug);
        case _MoveKind.pat:
          _crumbs(last: move.tap == SowTap.covered);
        case _MoveKind.sow:
          _puff(_hole, Palette.wood7, count: 4, reach: 3);
        default:
          break;
      }
    }
    if (move.tap case final tap?) game.sowStruck(tap);
  }

  /// Sowing's done: it goes once what's still flying lands.
  void _finish() {
    if (_done) return;
    _done = true;
    game.sowDone(this);
  }

  /// A scoop of soil arcs out of the hole onto the mound; the [last] puffs
  /// dust up out of the dug hole.
  void _scoop({required bool last}) {
    const c = TerrariumArt.coarse * 1.0;
    final mound = _hole + SowingSprite.moundFrom * c;
    for (var i = 0; i < 6; i++) {
      _bits.add(
        _Bit(
          from: _hole + ui.Offset(_spread(3) * c, _spread(1) * c),
          to: mound + ui.Offset(_spread(3) * c, -_random.nextInt(3) * c),
          color: i.isEven ? Palette.wood7 : Palette.wood5,
          time: 0.32 + _random.nextDouble() * 0.14,
          arc: 12 + _random.nextDouble() * 10,
          delay: 0.02 * i,
        ),
      );
    }
    // A little kick of dust where it bit in.
    _puff(_hole, Palette.wood9, count: 4, reach: 4);
    if (last) _puff(_hole, Palette.cream0, delay: 0.1);
  }

  /// A pat: crumbs ring out from under the trowel's back; the [last] puffs
  /// too.
  void _crumbs({required bool last}) {
    const c = TerrariumArt.coarse * 1.0;
    for (var i = 0; i < 8; i++) {
      final a = math.pi * (i / 7);
      final out = ui.Offset(math.cos(a) * 11, math.sin(a) * 4) * c;
      _bits.add(
        _Bit(
          from: _hole,
          to: _hole + out,
          color: i.isEven ? Palette.wood12 : Palette.wood7,
          time: 0.24,
          arc: 4,
        ),
      );
    }
    if (last) _puff(_hole, Palette.cream0, delay: 0.05);
  }

  void _puff(
    ui.Offset at,
    ui.Color color, {
    double delay = 0,
    int count = 7,
    double reach = 8,
  }) {
    const c = TerrariumArt.coarse * 1.0;
    for (var i = 0; i < count; i++) {
      final a = -math.pi * (0.1 + 0.8 * i / math.max(1, count - 1));
      _bits.add(
        _Bit(
          from: at,
          to:
              at +
              ui.Offset(math.cos(a) * reach, math.sin(a) * reach * 0.6) * c,
          color: color,
          time: 0.45,
          fades: true,
          delay: delay,
        ),
      );
    }
  }

  int _spread(int n) => _random.nextInt(2 * n + 1) - n;

  @override
  void update(double dt) {
    // Done and nothing left in the air: it goes.
    if (_done && _bits.isEmpty) return removeFromParent();
    _time += dt;
    for (final b in _bits) {
      b.t += dt;
    }
    _bits.removeWhere((b) => b.done);
    if (_moves.isNotEmpty) {
      final m = _moves.first..t += dt;
      final at = m.strikeAt;
      if (at != null && !m.struck && m.t >= at) _strike(m);
      if (m.t >= m.time) {
        _moves.removeAt(0);
        if (m.kind == _MoveKind.leave) _finish();
      }
    }
  }

  /// The trowel now: where (coarse pixels from the hole), point down or on
  /// its back, how opaque, how wide (narrow through its edge as it turns
  /// over), and how far it moved since a moment ago (for its streak as it
  /// plunges), or null when it isn't shown.
  ({ui.Offset at, bool down, double alpha, double width, double streak})?
  get _trowel {
    final bob = _still ? 0.0 : (math.sin(_time * 4) > 0.3 ? -1.0 : 0.0);
    final m = _moves.isEmpty ? null : _moves.first;
    if (m == null) {
      return switch (Sowing.phaseOf(shown)) {
        SowPhase.dig => (
          at: digHover + ui.Offset(0, bob),
          down: true,
          alpha: 1,
          width: 1,
          streak: 0,
        ),
        SowPhase.sow => (at: rest, down: false, alpha: 1, width: 1, streak: 0),
        SowPhase.pat => (
          at: patHover + ui.Offset(0, bob),
          down: false,
          alpha: 1,
          width: 1,
          streak: 0,
        ),
        SowPhase.water => null,
      };
    }
    final t = m.t;
    switch (m.kind) {
      case _MoveKind.enter:
        final k = t / m.time;
        return (
          at: digHover + ui.Offset(0, -26 * (1 - _back(k))),
          down: true,
          alpha: (k * 2.5).clamp(0.0, 1.0),
          width: 1,
          streak: 0,
        );
      case _MoveKind.dig:
        return (
          at: digHover + ui.Offset(0, _swing(t, digSwing, digStrike, 5)),
          down: true,
          alpha: 1,
          width: 1,
          streak: t > digStrike - 0.06 && t < digStrike ? 1 : 0,
        );
      case _MoveKind.pat:
        return (
          at: patHover + ui.Offset(0, _swing(t, patSwing, patStrike, 5)),
          down: false,
          alpha: 1,
          width: 1,
          streak: t > patStrike - 0.05 && t < patStrike ? 1 : 0,
        );
      case _MoveKind.toRest:
        final k = _out(t / m.time);
        return (
          at:
              ui.Offset.lerp(digHover, rest, k)! +
              ui.Offset(0, -9 * math.sin(math.pi * k)),
          down: k < 0.5,
          alpha: 1,
          width: (2 * (k - 0.5)).abs().clamp(0.25, 1.0),
          streak: 0,
        );
      case _MoveKind.sow:
        return (at: rest, down: false, alpha: 1, width: 1, streak: 0);
      case _MoveKind.toHole:
        final k = _out(t / m.time);
        return (
          at:
              ui.Offset.lerp(rest, patHover, k)! +
              ui.Offset(0, -8 * math.sin(math.pi * k)),
          down: false,
          alpha: 1,
          width: (2 * (k - 0.5)).abs().clamp(0.25, 1.0),
          streak: 0,
        );
      case _MoveKind.leave:
        final k = t / m.time;
        return (
          at: patHover + ui.Offset(0, -24 * _out(k)),
          down: false,
          alpha: 1 - _in(k),
          width: 1,
          streak: 0,
        );
    }
  }

  /// How far the trowel is from where it hovers [t] seconds into a swing
  /// that strikes at [strike] (coarse pixels; up is negative): a little
  /// dip, up [height] fast and easing, a hang, a plunge [into] past its
  /// hover to the strike, stuck there a beat, then back up.
  static double _swing(double t, double height, double strike, double into) {
    const dip = 0.06, hang = 0.05, plunge = 0.06, stuck = 0.06;
    final up = strike - plunge - hang - dip;
    if (t < dip) return 1.2 * math.sin(math.pi * t / dip);
    if (t < dip + up) return -height * _out((t - dip) / up);
    if (t < strike - plunge) return -height;
    if (t < strike) {
      return -height + (height + into) * _in((t - strike + plunge) / plunge);
    }
    if (t < strike + stuck) return into;
    final back = (t - strike - stuck) / 0.12;
    return into * (1 - _out(back));
  }

  @override
  void render(ui.Canvas canvas) {
    final hole = _hole;
    const c = TerrariumArt.coarse * 1.0;
    final trowel = _trowel;
    if (trowel != null) {
      _renderTrowel(canvas, hole + trowel.at * c, trowel);
    }
    _renderSeed(canvas, hole);
    final paint = ui.Paint()..isAntiAlias = false;
    for (final b in _bits) {
      if (b.t < b.delay) continue;
      final p = b.at;
      paint.color = b.fades ? b.color.withValues(alpha: 1 - b.share) : b.color;
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(p.dx),
          TerrariumArt.snapCoarse(p.dy),
          c,
          c,
        ),
        paint,
      );
    }
  }

  /// The seed while it's in the air: floating down to wait over the hole as
  /// the trowel's laid down, bobbing there, then dropping in and bouncing.
  void _renderSeed(ui.Canvas canvas, ui.Offset hole) {
    final m = _moves.isEmpty ? null : _moves.first;
    final bob = _still ? 0.0 : (math.sin(_time * 3) > 0 ? -1.0 : 0.0);
    double? y;
    var alpha = 1.0;
    if (m?.kind == _MoveKind.toRest) {
      final k = ((m!.t / m.time - 0.3) / 0.7).clamp(0.0, 1.0);
      if (k <= 0) return;
      y = seedHover - 16 * (1 - _out(k));
      alpha = (k * 2).clamp(0.0, 1.0);
    } else if (m?.kind == _MoveKind.sow && !m!.struck) {
      final k = m.t / sowStrike;
      y = seedHover * (1 - _in(k));
    } else if (m?.kind == _MoveKind.sow) {
      final k = (m!.t - sowStrike) / (m.time - sowStrike);
      // One little bounce in the hole: the ground shows it once it's still.
      if (k >= 1) return;
      y = -1.6 * math.sin(math.pi * k);
    } else if (Sowing.phaseOf(shown) == SowPhase.sow && m == null) {
      y = seedHover + bob;
    }
    if (y == null) return;
    if (alpha < 1) {
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, alpha),
      );
    }
    SowingSprite.renderSeed(canvas, hole, 0, y.roundToDouble());
    if (alpha < 1) canvas.restore();
  }

  /// The trowel, [pose] (point down with its tip at [tip], or on its back
  /// with its blade's underside middle there), with a pale streak over it
  /// as it plunges.
  void _renderTrowel(
    ui.Canvas canvas,
    ui.Offset tip,
    ({ui.Offset at, bool down, double alpha, double width, double streak}) pose,
  ) {
    final at = ui.Offset(
      TerrariumArt.snapCoarse(tip.dx),
      TerrariumArt.snapCoarse(tip.dy),
    );
    final shape = pose.down ? _pointDown : _flatBack;
    final outline = <(int, int)>{};
    for (final (x, y) in shape.keys) {
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final n = (x + dx, y + dy);
        if (!shape.containsKey(n)) outline.add(n);
      }
    }
    final layered = pose.alpha < 1;
    if (layered) {
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, pose.alpha),
      );
    }
    canvas.save();
    if (pose.width < 1) {
      final sx = (pose.width * 4).round().clamp(1, 4) / 4;
      canvas
        ..translate(at.dx, 0)
        ..scale(sx, 1)
        ..translate(-at.dx, 0);
    }
    if (pose.streak > 0) {
      // Speed lines trailing up from it as it plunges.
      final top = shape.keys.map((p) => p.$2).reduce(math.min);
      for (final x in pose.down ? const [-2, 2] : const [-5, 3]) {
        for (var y = top - 7; y < top - 1; y++) {
          final fade = (y - top + 7) / 6;
          _pixel(
            canvas,
            at,
            x,
            y,
            Palette.cream3.withValues(alpha: 0.25 + 0.45 * fade),
          );
        }
      }
    }
    for (final (x, y) in outline) {
      _pixel(canvas, at, x, y, Palette.ink0);
    }
    for (final MapEntry(key: (x, y), value: color) in shape.entries) {
      _pixel(canvas, at, x, y, color);
    }
    canvas.restore();
    if (layered) canvas.restore();
  }

  /// The trowel point down, its tip at (0, 0), its handle leaning a
  /// little right: the blade (cool steel, lit on its left, darker on its
  /// right), a pale ferrule, the wooden handle.
  static final Map<(int, int), ui.Color> _pointDown = {
    for (var y = -6; y <= 0; y++)
      for (var x = -2; x <= 2; x++)
        if (x.abs() <= _bladeHalf(y)) (x, y): _steel(x),
    (0, -7): Palette.cream1,
    (1, -7): Palette.cream0,
    for (var y = -13; y <= -8; y++) ...{
      (y > -10 ? 0 : 1, y): Palette.wood13,
      (y > -10 ? 1 : 2, y): Palette.wood10,
    },
  };

  /// How far the blade reaches either side of its middle at row [y] (0 at
  /// the tip, -6 at its shoulder).
  static int _bladeHalf(int y) => y == 0
      ? 0
      : y == -1
      ? 1
      : y == -6
      ? 1
      : 2;

  /// The blade's steel at column [x] from its middle: lit on the sun's
  /// side.
  static ui.Color _steel(int x) => switch (x) {
    -2 => Palette.cream3,
    -1 => Palette.cream2,
    0 => Palette.dusk3,
    1 => Palette.dusk2,
    _ => Palette.dusk1,
  };

  /// The trowel on its flat back, the blade's underside middle at (0, 0),
  /// the handle rising off to the right.
  static final Map<(int, int), ui.Color> _flatBack = {
    (-6, 0): Palette.dusk2,
    for (var x = -5; x <= 3; x++) (x, 0): Palette.dusk1,
    for (var x = -5; x <= 3; x++)
      (x, -1): x < -2
          ? Palette.cream3
          : x < 0
          ? Palette.cream2
          : Palette.dusk3,
    (4, -1): Palette.cream1,
    (4, 0): Palette.cream0,
    for (var x = 5; x <= 10; x++) ...{
      (x, -1 - (x - 5) ~/ 2): Palette.wood13,
      (x, -(x - 5) ~/ 2): Palette.wood10,
    },
  };
}
