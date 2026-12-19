import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/sowing.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'seed_glow.dart';
import 'soil_surprise.dart';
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

  /// Seconds the seed has waited for its water, its packet in ([SeedGlow]).
  double? get waiting => _waiting;
  double? _waiting;

  /// The steps it shows: the trowel's struck steps while it's being sown,
  /// else the plant's.
  int? get shown {
    final e = game.sowingEffects;
    if (e != null && e.plant == plant) return e.shown;
    return plant.plant.sowing;
  }

  @override
  double get footY => plant.patchTop - PlantSprite.step;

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
      if (_packet! >= packetIn) {
        // With Reduce Motion it glows steadily, at its pool's brightest.
        _waiting = still ? SeedGlow.every / 2 : (_waiting ?? 0) + dt;
      }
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
    if (_waiting case final w?) _glow(canvas, hole, w);
    if (_packet case final t?) return _renderPacketIn(canvas, hole, t);
    // The soil turned over where it'll go back in, once patting starts.
    if (Sowing.phaseOf(steps) == SowPhase.pat) _turned(canvas, hole);
    if (_depth > 0.04) _hole(canvas, hole, _depth);
    if (_mound > 0.04) _mound_(canvas, hole + moundFrom, _mound);
    if (Sowing.seedShows(steps)) {
      renderSeed(canvas, ui.Offset.zero, hole.dx, hole.dy);
    }
  }

  /// The glow over a seed waiting for its water, [w] seconds on
  /// ([SeedGlow]): its pool breathing and, but with Reduce Motion, a ring
  /// rippling out now and then.
  void _glow(ui.Canvas canvas, ui.Offset hole, double w) {
    final center =
        (hole + const ui.Offset(0.5, 0.5)) * TerrariumArt.coarse.toDouble();
    final color = waterGlowColor(game.lighting.glow);
    drawGlowPool(canvas, center, SeedGlow.poolReach, SeedGlow.poolAt(w), color);
    if (game.reduceMotion) return;
    if (SeedGlow.ringAt(w) case (final r, final a)) {
      drawGlowRing(canvas, center, r, a, color);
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
  /// back, while the seed bag floats down over the hole.
  toRest,

  /// The seed bag tips over the hole and gives a shake; the seed tumbles
  /// out of its mouth into the hole and bounces; the bag rights itself and
  /// floats away.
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

  /// Whether the seed has left the bag (a [_MoveKind.sow]).
  bool poured = false;
}

/// The trowel over the plot being sown, and what flies off it. Each tap is
/// a move ([play]), played in turn; a tap while one plays finishes the rest
/// at once, so it never lags the finger. The ground ([shown]), the finger's
/// haptic and the hint change when it strikes (`TerrariumGame.onSowStrike`),
/// not on the tap. A dig swings it high overhead and plunges it in;
/// scoops of soil arc onto the mound, and dust puffs up from the last.
/// Then it's laid down beside the hole as a seed bag floats down over it;
/// the bag tips and shakes, and the seed tumbles out into the hole and
/// bounces, and the bag floats away; it's carried over the hole, turning onto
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
      sowTime = 0.95,
      sowStrike = 0.54,
      toHoleTime = 0.42,
      patTime = 1.05,
      patStrike = 0.74,
      leaveTime = 0.4;

  /// How high the trowel swings over the hole, in coarse pixels: a dig,
  /// and a pat.
  static const digSwing = 20.0, patSwing = 28.0;

  /// Where the trowel hovers, in coarse pixels from the hole: point down
  /// to dig (its tip), on its back to pat (its blade's underside), and
  /// lying beside it while the seed goes in.
  static const digHover = ui.Offset(0, -4),
      patHover = ui.Offset(0, -5),
      rest = ui.Offset(-18, 3);

  /// Where the seed bag hangs over the hole waiting to be poured (its
  /// middle, in coarse pixels from the hole), upright, and where its mouth
  /// is when it's tipped right over ([bagTip], radians, mouth down toward
  /// the hole).
  static const bagHover = ui.Offset(9, -19),
      bagMouth = ui.Offset(0, -10),
      bagTip = -135 * math.pi / 180;

  /// Seconds into pouring: the bag's tipped over by [tipped], the seed
  /// slips out at [pourAt] (and lands at [sowStrike]), and it shakes
  /// until [shook], then rights itself and floats away.
  static const tipped = 0.3, pourAt = 0.34, shook = 0.46;

  /// How far the bag's mouth is from its middle, in coarse pixels.
  static const mouthReach = 6.0;

  /// Where a tap takes the seed bag, in art pixels: the bag waiting over
  /// the hole, outline and all, but at least `PlantSprite.minTapSize`
  /// logical pixels each way at [zoom] logical pixels an art pixel. A tap
  /// on it pours the seed in, like one on the hole.
  ui.Rect bagBox({double zoom = 1}) {
    const c = TerrariumArt.coarse * 1.0;
    // The upright bag's pixels run 4 either side and 6 up, 4 down of its
    // middle; one more each way for its outline.
    final middle = _hole + bagHover * c;
    final drawn = ui.Rect.fromLTRB(
      middle.dx - 5 * c,
      middle.dy - 7 * c,
      middle.dx + 6 * c,
      middle.dy + 6 * c,
    );
    final least = PlantSprite.minTapSize / zoom;
    return ui.Rect.fromCenter(
      center: drawn.center,
      width: math.max(drawn.width, least),
      height: math.max(drawn.height, least),
    );
  }

  bool _done = false;

  /// Whether anything is still moving.
  bool get busy => _bits.isNotEmpty || _moves.isNotEmpty;

  bool get _still => game.reduceMotion;

  @override
  void onMount() {
    final phase = Sowing.phaseOf(shown);
    if (!_still && phase == SowPhase.dig) {
      _moves.add(_Move(_MoveKind.enter, enterTime));
    }
    // Picked up with the seed in: the trowel comes over and pats it down.
    if (phase == SowPhase.pat) {
      if (_still) return game.sowAutoPat(this);
      _moves.add(_Move(_MoveKind.toHole, toHoleTime));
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

  /// What the soil has turned up this sowing, if anything (at most one).
  SoilSurprise? get surprise => _surprise;
  SoilSurprise? _surprise;
  bool _surprised = false;

  /// The surprise the next dig turns up, if set (tests, and to see one);
  /// otherwise a dig turns one up now and then ([SoilSurprise.chance]).
  SoilSurpriseKind? nextSurprise;

  /// Maybe turns up a surprise with this scoop.
  void _maybeSurprise() {
    if (_surprised || _still) return;
    var kind = nextSurprise;
    if (kind == null && _random.nextDouble() < SoilSurprise.chance) {
      kind = SoilSurpriseKind
          .values[_random.nextInt(SoilSurpriseKind.values.length)];
    }
    if (kind == null) return;
    nextSurprise = null;
    _surprised = true;
    _surprise = SoilSurprise(kind);
    game.sowSurprised(kind);
  }

  /// Plays a tap's step, [tap], which took the seed to [steps]: a dig, the
  /// seed, a pat, and after the hole's dug, the seed and the last pat, the
  /// move that carries on to the next part.
  void play(SowTap tap, int steps) {
    _finishMoves();
    // The trowel's coming: a worm ducks back down.
    _surprise?.duck();
    if (_still) {
      shown = steps;
      game.sowStruck(tap);
      if (tap == SowTap.covered) _finish();
      if (tap == SowTap.seeded) game.sowAutoPat(this);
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

  /// How long everything holds still when the last scoop bites in, and
  /// when the last pat lands: a beat of hitstop, so it lands with weight
  /// (the view thumps with it, `TerrariumGame.thump`).
  static const hitstop = (dug: 0.09, covered: 0.14);

  /// Seconds of hitstop left.
  double get holding => _hold;
  double _hold = 0;

  /// [move] strikes: the ground shows its step, soil flies, and the finger
  /// feels it. The last scoop and the last pat hold a beat and thump.
  void _strike(_Move move) {
    move.struck = true;
    shown = move.steps ?? shown;
    if (!_still && move.tap == SowTap.holeDug) {
      _hold = hitstop.dug;
      game.thump(pixels: 2);
    } else if (!_still && move.tap == SowTap.covered) {
      _hold = hitstop.covered;
      game.thump(pixels: 3);
    }
    if (!_still) {
      switch (move.kind) {
        case _MoveKind.dig:
          _scoop(last: move.tap == SowTap.holeDug);
          _maybeSurprise();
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

  /// The seed slips out of the bag's mouth, with a little dust.
  void _pour(_Move move) {
    move.poured = true;
    const c = TerrariumArt.coarse * 1.0;
    final mouth = _hole + bagMouth * c;
    for (var i = 0; i < 3; i++) {
      _bits.add(
        _Bit(
          from: mouth + ui.Offset(_spread(1) * c, 0),
          to: mouth + ui.Offset(_spread(2) * c, (3 + i * 2) * c),
          color: Palette.cream1,
          time: 0.35,
          fades: true,
          delay: 0.04 * i,
        ),
      );
    }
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
    final n = last ? 14 : 8;
    final reach = last ? 16.0 : 11.0;
    for (var i = 0; i < n; i++) {
      final a = math.pi * (i / (n - 1));
      final out = ui.Offset(math.cos(a) * reach, math.sin(a) * 5) * c;
      _bits.add(
        _Bit(
          from: _hole,
          to: _hole + out,
          color: i.isEven ? Palette.wood12 : Palette.wood7,
          time: last ? 0.4 : 0.24,
          arc: last ? 9 : 4,
        ),
      );
    }
    if (!last) return;
    // A ring of dust rolls out along the ground both ways, and a puff
    // goes up.
    for (var i = 0; i < 6; i++) {
      final side = i.isEven ? 1.0 : -1.0;
      _bits.add(
        _Bit(
          from: _hole + ui.Offset(side * 4, 1) * c,
          to: _hole + ui.Offset(side * (13 + i), 1 + (i ~/ 2) * 0.5) * c,
          color: Palette.cream0,
          time: 0.5,
          fades: true,
          delay: 0.02 * i,
        ),
      );
    }
    _puff(_hole, Palette.cream0, delay: 0.05, count: 9, reach: 11);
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
    // Hitstop: everything holds still a beat.
    if (_hold > 0) {
      _hold = math.max(0, _hold - dt);
      return;
    }
    _time += dt;
    if (_surprise case final s?) {
      s.t += dt;
      if (s.done) _surprise = null;
    }
    for (final b in _bits) {
      b.t += dt;
    }
    _bits.removeWhere((b) => b.done);
    if (_moves.isNotEmpty) {
      final m = _moves.first..t += dt;
      final at = m.strikeAt;
      if (m.kind == _MoveKind.sow && !m.poured && m.t >= pourAt) _pour(m);
      if (at != null && !m.struck && m.t >= at) _strike(m);
      if (m.t >= m.time) {
        _moves.removeAt(0);
        if (m.kind == _MoveKind.leave) _finish();
        // Over the hole with the seed in: it pats it down by itself.
        if (m.kind == _MoveKind.toHole) game.sowAutoPat(this);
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
          at: patHover + slamAt(t),
          down: false,
          alpha: 1,
          width: 1,
          streak: t > patStrike - slamPlunge && t < patStrike ? 1 : 0,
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

  /// Seconds of the pat's wind-up, hang and plunge.
  static const slamRise = 0.32, slamPlunge = 0.06, slamStuck = 0.1;

  /// Where the trowel is [t] seconds into the pat, from where it hovers
  /// (coarse pixels; up is negative): a little settle, a big slow wind-up
  /// to [patSwing], a hang there trembling side to side, quicker and
  /// quicker (and creeping up a pixel), then a plunge through its hover
  /// into the soil at [patStrike], stuck a beat, and back up.
  static ui.Offset slamAt(double t) {
    const settle = 0.08;
    final hangFrom = settle + slamRise, hangTo = patStrike - slamPlunge;
    const into = 6.0;
    if (t < settle) return ui.Offset(0, 1.2 * math.sin(math.pi * t / settle));
    if (t < hangFrom) {
      return ui.Offset(0, -patSwing * _out((t - settle) / slamRise));
    }
    if (t < hangTo) {
      final k = (t - hangFrom) / (hangTo - hangFrom);
      final shiver = k < 0.25
          ? 0.0
          : (math.sin(26 * k * k * math.pi) >= 0 ? 1.0 : -1.0);
      return ui.Offset(shiver, -patSwing - (k > 0.5 ? 1 : 0));
    }
    if (t < patStrike) {
      final k = (t - hangTo) / slamPlunge;
      return ui.Offset(0, -patSwing - 1 + (patSwing + 1 + into) * _in(k));
    }
    if (t < patStrike + slamStuck) return const ui.Offset(0, into);
    final back = (t - patStrike - slamStuck) / 0.18;
    return ui.Offset(0, into * (1 - _out(back)));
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
    _surprise?.render(canvas, hole);
    final trowel = _trowel;
    if (trowel != null) {
      _renderTrowel(canvas, hole + trowel.at * c, trowel);
    }
    if (bag case final bag?) _renderBag(canvas, hole, bag);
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

  /// The seed bag now: its middle (coarse pixels from the hole), how far
  /// it's tipped (radians; negative tips its mouth left, toward the hole)
  /// and how opaque, or null when it isn't shown. It floats down as the
  /// trowel's laid down, bobs over the hole, then tips, shakes the seed
  /// out, rights itself and floats away.
  ({ui.Offset at, double angle, double alpha})? get bag {
    final m = _moves.isEmpty ? null : _moves.first;
    final bob = _still ? 0.0 : (math.sin(_time * 3) > 0 ? -1.0 : 0.0);
    // Its middle when tipped right over, so its mouth is over the hole.
    final tippedAt =
        bagMouth -
        ui.Offset(
          mouthReach * math.sin(bagTip),
          -mouthReach * math.cos(bagTip),
        );
    switch (m?.kind) {
      case _MoveKind.toRest:
        final k = ((m!.t / m.time - 0.3) / 0.7).clamp(0.0, 1.0);
        if (k <= 0) return null;
        return (
          at: bagHover + ui.Offset(0, -16 * (1 - _out(k))),
          angle: 0,
          alpha: (k * 2).clamp(0.0, 1.0),
        );
      case _MoveKind.sow:
        final t = m!.t;
        if (t < tipped) {
          final k = _out(t / tipped);
          return (
            at: ui.Offset.lerp(bagHover, tippedAt, k)!,
            angle: bagTip * k,
            alpha: 1,
          );
        }
        if (t < shook) {
          // A little shake, back and forth, to get the seed out.
          final k = (t - tipped) / (shook - tipped);
          final wag = math.sin(k * math.pi * 3) * (1 - k) * 0.25;
          return (at: tippedAt, angle: bagTip + wag, alpha: 1);
        }
        final k = ((t - shook) / (m.time - shook)).clamp(0.0, 1.0);
        return (
          at: tippedAt + ui.Offset(3 * _out(k), -14 * _in(k)),
          angle: bagTip * (1 - _out(k)),
          alpha: 1 - _in(k),
        );
      case null when Sowing.phaseOf(shown) == SowPhase.sow:
        return (at: bagHover + ui.Offset(0, bob), angle: 0, alpha: 1);
      default:
        return null;
    }
  }

  /// The seed while it's in the air: tumbling out of the bag's mouth into
  /// the hole, then one little bounce there.
  void _renderSeed(ui.Canvas canvas, ui.Offset hole) {
    final m = _moves.isEmpty ? null : _moves.first;
    if (m?.kind != _MoveKind.sow || m!.t < pourAt) return;
    double x = 0, y;
    if (!m.struck) {
      final k = (m.t - pourAt) / (sowStrike - pourAt);
      x = bagMouth.dx * (1 - k);
      y = (bagMouth.dy + 1) * (1 - _in(k));
    } else {
      // One little bounce in the hole: the ground shows it once it's still.
      final k = (m.t - sowStrike) / bounceTime;
      if (k >= 1) return;
      y = -1.6 * math.sin(math.pi * k);
    }
    SowingSprite.renderSeed(canvas, hole, x.roundToDouble(), y.roundToDouble());
  }

  /// How long the seed bounces in the hole.
  static const bounceTime = 0.16;

  /// The seed bag, [bag], over the hole at [hole]: drawn tipped by turning
  /// its pixels (each pixel takes the bag's pixel under it), outlined after,
  /// so it stays crisp at any angle.
  void _renderBag(
    ui.Canvas canvas,
    ui.Offset hole,
    ({ui.Offset at, double angle, double alpha}) bag,
  ) {
    const c = TerrariumArt.coarse * 1.0;
    final at =
        hole +
        ui.Offset(bag.at.dx.roundToDouble(), bag.at.dy.roundToDouble()) * c;
    final shape = bagPixels(bag.angle);
    final layered = bag.alpha < 1;
    if (layered) {
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, bag.alpha),
      );
    }
    for (final (x, y) in _outlineOf(shape)) {
      _pixel(canvas, at, x, y, Palette.ink0);
    }
    for (final MapEntry(key: (x, y), value: color) in shape.entries) {
      _pixel(canvas, at, x, y, color);
    }
    if (layered) canvas.restore();
  }

  static Set<(int, int)> _outlineOf(Map<(int, int), ui.Color> shape) => {
    for (final (x, y) in shape.keys)
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
        if (!shape.containsKey((x + dx, y + dy))) (x + dx, y + dy),
  };

  /// The seed bag's pixels tipped [angle] radians about its middle (in
  /// coarse pixels from it), cached by the nearest few degrees.
  static Map<(int, int), ui.Color> bagPixels(double angle) {
    final key = (angle * 180 / math.pi / 5).round();
    return _bagCache.putIfAbsent(key, () {
      final a = key * 5 * math.pi / 180;
      final cos = math.cos(a), sin = math.sin(a);
      final pixels = <(int, int), ui.Color>{};
      for (var y = -9; y <= 9; y++) {
        for (var x = -9; x <= 9; x++) {
          // Four by four samples across the pixel: it's the bag's if half
          // of them land on it, in the color most of those do, so the
          // turned bag keeps a clean edge with no stray pixels.
          final votes = <ui.Color, int>{};
          var hits = 0;
          for (var sy = 0; sy < 4; sy++) {
            for (var sx = 0; sx < 4; sx++) {
              final px = x - 0.375 + sx * 0.25, py = y - 0.375 + sy * 0.25;
              final color = _bagAt(
                (px * cos + py * sin).round(),
                (-px * sin + py * cos).round(),
              );
              if (color == null) continue;
              hits++;
              votes[color] = (votes[color] ?? 0) + 1;
            }
          }
          if (hits < 8) continue;
          pixels[(x, y)] = votes.entries
              .reduce((a, b) => b.value > a.value ? b : a)
              .key;
        }
      }
      // Tidy its edge: a lone nub off it goes, a notch in it fills.
      int around((int, int) p) => [
        for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
          if (pixels.containsKey((p.$1 + dx, p.$2 + dy))) 1,
      ].length;
      pixels.removeWhere((p, _) => around(p) <= 1);
      for (var y = -9; y <= 9; y++) {
        for (var x = -9; x <= 9; x++) {
          if (pixels.containsKey((x, y)) || around((x, y)) < 3) continue;
          pixels[(x, y)] = Palette.cream1;
        }
      }
      return pixels;
    });
  }

  static final _bagCache = <int, Map<(int, int), ui.Color>>{};

  /// The upright seed bag's pixel at ([u], [v]) from its middle, or null:
  /// a little paper sack like the packet (pale, lit on its left, with the
  /// plant's rosy band and a seed on it), crimped under its open mouth.
  static ui.Color? _bagAt(int u, int v) {
    final half = switch (v) {
      -6 => 3,
      -5 => 2,
      -4 || 4 => 3,
      >= -3 && <= 3 => 4,
      _ => -1,
    };
    if (u.abs() > half) return null;
    // Its open mouth, a folded lip round the dark inside, then the crimp.
    if (v == -6) return u.abs() <= 2 ? Palette.bark1 : Palette.cream2;
    if (v == -5) return u < 0 ? Palette.cream2 : Palette.cream1;
    // A seed on the band.
    if ((u == 0 || u == 1) && v == 0) return Palette.bark4;
    if (v == -1 || v == 0) return Palette.rose5;
    if (v == 4 || u >= 3) return Palette.cream1;
    if (u <= -3) return Palette.cream3;
    return Palette.cream2;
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
