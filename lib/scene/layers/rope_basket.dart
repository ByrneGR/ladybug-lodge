import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../../art/terrarium_art.dart';
import '../../world/leaf_toss.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// Where the basket is in its visit (`docs/rope-basket-plan.md`).
enum BasketPhase {
  /// Not in the window.
  away,

  /// Being lowered on its rope from above the window.
  lowering,

  /// Swinging across the view, waiting for the pile.
  swaying,

  /// Just caught the pile: bouncing on its rope, wiggling.
  cheering,

  /// Hauled up out of the window, full, after a hit.
  lifting,

  /// Hauled back up empty: the pile came apart, or missed.
  sinking,
}

/// A wicker leaf basket hanging on a rope in the window's view, the raked
/// pile's target (`docs/rope-basket-plan.md`): once the whole litter's in
/// one pile, ready to fling ([arrive]), it's lowered on its rope from
/// above the window and swings across the view, as if on a pulley line
/// out of sight above it. The pile flung out the window as one bundle
/// ([PileBundle]) that comes near its [mouth] is drawn in ([pullOf]) and
/// drops in whole ([catchBundle]), the hit ([TerrariumGame.basketHit]): a
/// big moment, then it's hauled up full. A miss, or a pile come apart
/// ([leave]), and it's hauled back up empty. Nothing lives in it.
///
/// Each hit clears a leaf toss [level] ([LeafToss]): once the fireworks
/// are up it swells, then pops down to the next level's size ([shrinkAt])
/// before it's hauled away, and that's the size it comes back.
///
/// Drawn on whole coarse pixels in palette colors, unlit like the rest of
/// the view, clipped to the window's opening (so its rope runs up behind
/// the frame), under the leaves flying out ([Depth.outside]).
class RopeBasket extends Component with HasGameReference<TerrariumGame> {
  RopeBasket({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.birds);

  final math.Random _random;

  /// Seconds it takes to be lowered in, hauled back up empty and hauled
  /// up full.
  static const lowerTime = 1.6, sinkTime = 1.3, liftTime = 2.6;

  /// How long it bounces on its rope after a hit before it's hauled up.
  static const cheerFor = 0.9;

  /// How far either side of the window's middle it swings, and how long a
  /// swing there and back takes, in seconds; and its bob, up and down.
  static const swayReach = 78.0, swayEvery = 10.0;
  static const bobReach = 2.0, bobEvery = 2.8;

  /// How far above the sill its basket's mouth hangs: where leaves flung
  /// up are still about half size.
  static const mouthAbove = 45.0;

  /// How far above its place it hangs out of sight, where it's lowered
  /// from and hauled up to.
  static const above = 170.0;

  /// How far its rope leans in toward the window's middle for each pixel
  /// it's swung out, so it reads as swinging on the rope.
  static const ropeLean = 0.22;

  /// A piece within [pullReach] of the mouth is drawn toward it, at
  /// [pullRate] a second; within [catchReach] it drops in.
  static const pullReach = 30.0, catchReach = 8.0, pullRate = 7.0;

  /// How long after a fling with nothing caught it waits for the leaves to
  /// sail off before sinking away.
  static const missWait = 2.6;

  /// The exp a hit gives toward the caretaker level.
  static const exp = 2;

  /// What the screen says on a hit.
  static const hitNote = 'Bullseye! Right in the basket!';

  BasketPhase get phase => _phase;
  BasketPhase _phase = BasketPhase.away;

  /// Seconds into its phase.
  double _t = 0;

  /// How far below its place it's drawn (negative: above), and where its
  /// phase started from.
  double _offset = -above, _offsetFrom = -above;

  /// Its swing's clock.
  double _clock = 0;

  /// Its dip on a catch: a spring, the rope stretching and bouncing back.
  double _dip = 0, _dipV = 0;

  /// Seconds since a fling with nothing caught, or null.
  double? _sinceFling;

  /// How many pieces it's caught this visit.
  int get caught => _caught;
  int _caught = 0;

  /// The leaf toss level it came for ([LeafToss]).
  int get level => _level;
  int _level = 1;

  /// How near the pile must come, of [PileBundle]'s reaches.
  double get reach => LeafToss.reachAt(_level);

  /// When, after a hit, it starts to swell, and how long it takes before
  /// it pops down a size ([poppedDown]) and flashes for [popFlashFor].
  static const shrinkAt = 1.2, swellFor = 0.3, popFlashFor = 0.12;

  /// Seconds since it popped down to the next level's size, or null.
  double? _sincePop;

  /// Whether it's popped down to the next level's size, after a hit.
  bool get poppedDown => _sincePop != null;

  /// How wide it's drawn now, in coarse cells: its level's size, a cell
  /// then two more as it swells, then the next level's.
  int get width {
    final now = LeafToss.widthAt(_level);
    if (poppedDown) return LeafToss.widthAt(_level + 1);
    final t = (_sinceCatch ?? 0) - shrinkAt;
    if (t < 0 || !LeafToss.shrinksAfter(_level)) return now;
    return now + (t < swellFor / 2 ? 1 : 2);
  }

  final _sparks = <_Spark>[];

  /// The window's opening, which it's seen through.
  static ui.Rect get opening => TerrariumArt.windowPanes.first;

  /// Whether a piece can drop in now.
  bool get catching =>
      _phase == BasketPhase.swaying || _phase == BasketPhase.cheering;

  /// Whether it's in the window at all.
  bool get showing => _phase != BasketPhase.away;

  /// The middle of its basket's mouth, in art pixels.
  ui.Offset get mouth => mouthIn(0);

  /// Where its mouth will be in [seconds] if it swings on as it is (a
  /// demo's fling leads it).
  ui.Offset mouthIn(double seconds) {
    final at = _clock + seconds;
    return ui.Offset(
      opening.center.dx + swayReach * math.sin(at / swayEvery * 2 * math.pi),
      opening.bottom -
          mouthAbove +
          bobReach * math.sin(at / bobEvery * 2 * math.pi) +
          _offset +
          _dip,
    );
  }

  /// The pile's ready: it's lowered in on its rope (from wherever it was,
  /// if it was being hauled up), the size of leaf toss [level].
  void arrive({int level = 1}) {
    if (_phase != BasketPhase.away && _phase != BasketPhase.sinking) {
      return;
    }
    if (_phase == BasketPhase.away) {
      _clock = _random.nextDouble() * swayEvery;
      _caught = 0;
      _full = false;
      _level = level;
      _sincePop = null;
      _sinceCatch = null;
      _cheerFor = cheerFor;
    }
    _go(BasketPhase.lowering);
    _sinceFling = null;
  }

  /// The pile came apart before it was flung: it's hauled back up.
  void leave() {
    if (_phase == BasketPhase.lowering || _phase == BasketPhase.swaying) {
      _go(BasketPhase.sinking);
    }
  }

  /// The pile was flung: if nothing drops in by [missWait], it's hauled
  /// back up.
  void flung() {
    if (_caught == 0 && showing) _sinceFling = 0;
  }

  /// The pull toward the mouth for a piece at [at] this frame of [dt]
  /// seconds (zero if it's not near), and whether it's in.
  ///
  /// [reach] and [catchAt] are how near it's drawn in and drops in
  /// ([pullReach] and [catchReach] unless said: a bundle's are wider).
  ({ui.Offset pull, bool inside}) pullOf(
    ui.Offset at,
    double dt, {
    double reach = pullReach,
    double catchAt = catchReach,
  }) {
    if (!catching) return (pull: ui.Offset.zero, inside: false);
    final d = mouth - at;
    if (d.distance <= catchAt) return (pull: ui.Offset.zero, inside: true);
    if (d.distance > reach) return (pull: ui.Offset.zero, inside: false);
    final nearness = 1 - d.distance / reach;
    final k = 1 - math.exp(-pullRate * (0.5 + nearness) * dt);
    return (pull: d * k, inside: false);
  }

  /// The whole pile dropped in as one bundle of [pieces]
  /// ([PileBundle]): the big moment. The basket's heaped with leaves
  /// ([full]), it plunges on its rope and bounces back ([jiggling]), the
  /// window flashes, two rings rush out from it, sparkles burst and
  /// confetti flies up and flutters down, stars twinkle round it and it
  /// wiggles for joy for [bigCheerFor] before it's hauled up. The hit
  /// ([TerrariumGame.basketHit]).
  void catchBundle(int pieces) {
    _caught += pieces;
    _full = true;
    _dipV += 110;
    _flash = flashFor;
    _sinceCatch = 0;
    _burst(36, speed: 70);
    for (var i = 0; i < confettiCount; i++) {
      final a = -math.pi * (0.1 + 0.8 * _random.nextDouble());
      final speed = 60 + _random.nextDouble() * 70;
      _confetti.add(
        _Confetti(
          at: mouth,
          v: ui.Offset(math.cos(a), math.sin(a)) * speed,
          color: _confettiColors[i % _confettiColors.length],
          phase: _random.nextDouble() * 2 * math.pi,
        ),
      );
    }
    // Dewdrops pop up out of the basket: the bonus, off to the bank.
    for (var i = 0; i < dewCount; i++) {
      final a = -math.pi / 2 + (i / (dewCount - 1) - 0.5) * 1.9;
      _dew.add(
        _Ember(
          at: mouth + const ui.Offset(0, -4),
          v: ui.Offset(math.cos(a), math.sin(a)) * (80 + 25 * (i % 3)),
          life: 1.1 + 0.1 * (i % 4),
          color: Palette.dusk2,
        ),
      );
    }
    // Fireworks go up round it, one after another.
    final m = mouth;
    for (final (i, (dx, dy)) in _shellSpots.indexed) {
      final to = ui.Offset(
        (m.dx + dx).clamp(opening.left + 16, opening.right - 16),
        (m.dy + dy).clamp(opening.top + 14, opening.bottom - 30),
      );
      _shells.add(
        _Shell(
          from: ui.Offset(to.dx + (i.isEven ? -10 : 10), opening.bottom),
          to: to,
          t: -_shellDelays[i],
          colors: _shellColors[i % _shellColors.length],
        ),
      );
    }
    _hold = holdFor;
    _sinceFling = null;
    _cheerFor = bigCheerFor;
    _go(BasketPhase.cheering);
    game.basketHit(mouth, big: true);
  }

  /// How long everything holds still as it drops in (a hitstop, so the
  /// hit lands), and how long after it the bonus dew sets off for the
  /// bank (the screen's flight).
  static const holdFor = 0.14;
  static const bonusAfter = Duration(milliseconds: 650);

  /// How many dewdrops pop up out of the basket.
  static const dewCount = 9;

  /// Where each firework bursts, from the basket's mouth, and when it
  /// goes up after the catch.
  static const _shellSpots = [
    (-62.0, -54.0),
    (58.0, -64.0),
    (-24.0, -88.0),
    (74.0, -26.0),
    (-78.0, -18.0),
    (12.0, -100.0),
  ];
  static const _shellDelays = [0.12, 0.38, 0.6, 0.86, 1.1, 1.4];

  /// Each firework's colors: its sparks' and their glints'.
  static const _shellColors = [
    (Palette.bark15, Palette.cream3),
    (Palette.coral1, Palette.blush1),
    (Palette.lacquer3, Palette.cream3),
    (Palette.dusk2, Palette.cream2),
    (Palette.glow3, Palette.bark15),
  ];

  /// How long a firework takes to go up, how many sparks it bursts into
  /// and how fast, and how long they last.
  static const shellRise = 0.42, shellSparks = 28;
  static const shellSpeed = 85.0, emberLife = 1.1;

  /// The sunburst behind it while it cheers: its reach and rays.
  static const raysReach = 110.0, rayCount = 10;

  /// Called as each firework bursts (the screen's haptic pop).
  void Function()? onFirework;

  double _hold = 0;
  final _shells = <_Shell>[];
  final _embers = <_Ember>[];
  final _dew = <_Ember>[];

  /// Whether fireworks are going up or still falling.
  bool get fireworks => _shells.isNotEmpty || _embers.isNotEmpty;

  /// How long it cheers after a bundle drops in, and how long the window
  /// flashes.
  static const bigCheerFor = 2.4, flashFor = 0.35;

  /// How much confetti a bundle's catch throws, and how long it flutters.
  static const confettiCount = 44, confettiLife = 2.1;

  /// How fast its rings rush out (art pixels a second) and how far.
  static const ringSpeed = 90.0, ringReach = 46.0;

  static const _confettiColors = [
    Palette.coral1,
    Palette.bark15,
    Palette.cream3,
    Palette.lacquer3,
    Palette.blush1,
    Palette.glow3,
  ];

  /// Whether its basket's heaped with the pile's leaves.
  bool get full => _full;
  bool _full = false;

  /// How long it cheers this time.
  double _cheerFor = cheerFor;

  /// The window's flash, and seconds since a bundle's catch (its rings
  /// and stars), or null.
  double _flash = 0;
  double? _sinceCatch;

  final _confetti = <_Confetti>[];

  /// Whether it's bouncing on its rope for joy: a bundle's catch.
  bool get jiggling => _sinceCatch != null;

  void _go(BasketPhase p) {
    _phase = p;
    _t = 0;
    _offsetFrom = _offset;
  }

  static double _easeOut(double k) => 1 - (1 - k) * (1 - k);
  static double _easeIn(double k) => k * k;

  @override
  void update(double dt) {
    if (game.reduceMotion && _phase != BasketPhase.away) {
      _phase = BasketPhase.away;
      _sparks.clear();
      _confetti.clear();
      _shells.clear();
      _embers.clear();
      _dew.clear();
      _sinceCatch = null;
      _hold = 0;
    }
    // A hitstop as the bundle drops in: everything holds a beat.
    if (_hold > 0) {
      _hold -= dt;
      return;
    }
    _stepSparks(dt);
    _stepFireworks(dt);
    _flash = math.max(0, _flash - dt);
    if (_sinceCatch case final t?) _sinceCatch = t + dt;
    if (_sincePop case final t?) {
      _sincePop = t + dt;
    } else if (LeafToss.shrinksAfter(_level) &&
        (_sinceCatch ?? 0) >= shrinkAt + swellFor) {
      _popDown();
    }
    if (_phase == BasketPhase.away) return;
    _t += dt;
    _clock += dt;
    // The dip springs back.
    _dipV += (-120 * _dip - 9 * _dipV) * dt;
    _dip += _dipV * dt;
    if (_sinceFling case final s?) {
      _sinceFling = s + dt;
      if (_sinceFling! >= missWait) {
        _sinceFling = null;
        _go(BasketPhase.sinking);
      }
    }
    switch (_phase) {
      case BasketPhase.lowering:
        final k = (_t / lowerTime).clamp(0.0, 1.0);
        _offset = _offsetFrom * (1 - _easeOut(k));
        if (k >= 1) _go(BasketPhase.swaying);
      case BasketPhase.sinking:
        final k = (_t / sinkTime).clamp(0.0, 1.0);
        _offset = _offsetFrom - (above + _offsetFrom) * _easeIn(k);
        if (k >= 1) _phase = BasketPhase.away;
      case BasketPhase.cheering:
        if (_t >= _cheerFor) _go(BasketPhase.lifting);
      case BasketPhase.lifting:
        final k = (_t / liftTime).clamp(0.0, 1.0);
        _offset = _offsetFrom - (above + _offsetFrom) * _easeIn(k);
        if (k >= 1) {
          _phase = BasketPhase.away;
          _sinceCatch = null;
        }
      case BasketPhase.swaying || BasketPhase.away:
        break;
    }
  }

  /// It pops down to the next level's size: a hop on its rope, a flash, a
  /// ring and sparkles.
  void _popDown() {
    _sincePop = 0;
    _dipV -= 60;
    _burst(22, speed: 50);
    onPop?.call();
  }

  /// Called as it pops down a size (the screen's haptic).
  void Function()? onPop;

  /// Sparkles burst out round the basket.
  void _burst(int n, {double speed = 30}) {
    final m = mouth;
    for (var i = 0; i < n; i++) {
      final a = -math.pi * _random.nextDouble();
      final v = speed + _random.nextDouble() * speed * 1.3;
      _sparks.add(
        _Spark(
          at: m,
          v: ui.Offset(math.cos(a), math.sin(a)) * v,
          life: 0.5 + _random.nextDouble() * 0.4,
          gold: _random.nextBool(),
        ),
      );
    }
  }

  void _stepSparks(double dt) {
    for (final s in _sparks) {
      s.t += dt;
      s.v = s.v * math.exp(-3 * dt) + const ui.Offset(0, 40) * dt;
      s.at += s.v * dt;
    }
    _sparks.removeWhere((s) => s.t >= s.life);
    for (final c in _confetti) {
      c.t += dt;
      // Thrown up, it's slowed hard by the air and flutters down.
      c.v = c.v * math.exp(-2.6 * dt) + const ui.Offset(0, 55) * dt;
      c.at += c.v * dt;
    }
    _confetti.removeWhere((c) => c.t >= confettiLife);
  }

  /// Where it's drawn aside as it wiggles for joy after a bundle's catch.
  double get _wiggle {
    final t = _sinceCatch;
    if (t == null || t > bigCheerFor) return 0;
    return 3 * math.sin(t * 18) * (1 - t / bigCheerFor);
  }

  /// Its pixels at [width] coarse cells wide, in cells from the mouth's
  /// middle, each with its color: a round wicker basket lit from the upper
  /// left and outlined, its woven sides, and a bent willow handle over its
  /// mouth, where its rope is tied ([ropeFrom]). Each size is drawn anew
  /// on the same pixels, never scaled.
  static List<(int, int, ui.Color)> cellsAt(int width) =>
      _cells[width] ??= _draw(width);
  static final _cells = <int, List<(int, int, ui.Color)>>{};

  /// How many rows above its rim the handle's top is at [width].
  static int _handleTop(int width) => switch (width - 2) {
    >= 11 => 6,
    >= 9 => 5,
    >= 7 => 4,
    5 || 6 => 3,
    _ => 2,
  };

  /// The cell its rope is tied on at [width], at the top of its handle.
  static (int, int) ropeFrom(int width) =>
      (width.isEven ? -1 : 0, -_handleTop(width) - 1);

  static List<(int, int, ui.Color)> _draw(int width) {
    final out = <(int, int, ui.Color)>[];
    final left = -(width ~/ 2), right = left + width - 1;
    // Where its right side falls into shade.
    final shade = left + (width * 0.7).round();
    // The handle: an arch from one end of the rim to the other, lit on
    // its left; on a small basket a square one the rim's whole width, so
    // it doesn't come to a point.
    final top = _handleTop(width);
    final small = width <= 8;
    for (var c = left; small && c <= right; c++) {
      final color = c < 0 ? Palette.wood10 : Palette.wood7;
      if (c > left && c < right) {
        out.add((c, -top, color));
      } else {
        for (var r = 1; r < top; r++) {
          out.add((c, -r, color));
        }
      }
    }
    for (var c = left + 1; !small && c < right; c++) {
      final color = c < 0 ? Palette.wood10 : Palette.wood7;
      switch (math.min(c - left - 1, right - 1 - c)) {
        case 0:
          for (var r = 1; r <= math.max(1, top - 2); r++) {
            out.add((c, -r, color));
          }
        case 1:
          out.add((c, -math.max(2, top - 1), color));
        default:
          out.add((c, -top, color));
      }
    }
    // The knot its rope's tied in.
    final (kx, ky) = ropeFrom(width);
    out.add((kx, ky, Palette.wood7));
    if (width.isEven) out.add((kx + 1, ky, Palette.wood5));
    // The rim: a thick lit lip, shaded at its right.
    for (var c = left; c <= right; c++) {
      out.add((
        c,
        0,
        c == left || c == right
            ? Palette.ink0
            : c >= shade
            ? Palette.wood10
            : Palette.wood13,
      ));
    }
    // The woven sides: a checker of light and dark strands, darker toward
    // the shaded right.
    final deep = (width * 0.3).round();
    for (var r = 1; r <= deep; r++) {
      for (var c = left; c <= right; c++) {
        final ui.Color color;
        if (c == left || c == right) {
          color = Palette.ink0;
        } else {
          final over = (c + r).isEven;
          color = c >= shade
              ? (over ? Palette.wood7 : Palette.wood5)
              : c == left + 1
              ? (over ? Palette.wood12 : Palette.wood10)
              : (over ? Palette.wood10 : Palette.wood7);
        }
        out.add((c, r, color));
      }
    }
    // Its foot, tucked in and shaded, and the outline under it; a small
    // one's just outlined.
    if (small) {
      for (var c = left + 1; c < right; c++) {
        out.add((c, deep + 1, Palette.ink0));
      }
      return out;
    }
    for (var c = left + 1; c < right; c++) {
      final end = c == left + 1 || c == right - 1;
      out.add((c, deep + 1, end ? Palette.ink0 : Palette.wood4));
    }
    for (var c = left + 2; c < right - 1; c++) {
      out.add((c, deep + 2, Palette.ink0));
    }
    return out;
  }

  /// The pile's leaves heaped over its rim, once a bundle's in: a row
  /// across its mouth and a rougher one on top of it.
  static List<(int, int, ui.Color)> _heapAt(int width) {
    const leaves = [
      Palette.bark7,
      Palette.bark10,
      Palette.bark12,
      Palette.bark5,
    ];
    final left = -(width ~/ 2), right = left + width - 1;
    return [
      for (var c = left + 2; c <= right - 2; c++)
        (c, -1, leaves[(c * 3) % leaves.length]),
      for (var c = left + 3; c <= right - 3; c++)
        if (c % 3 != 0) (c, -2, leaves[(c * 3 + 2) % leaves.length]),
    ];
  }

  /// Its rope's coarse cells, from the knot at [x0], [y0] (the mouth's
  /// cell) up out of the top of the opening, leaning in toward the
  /// window's middle the further it's swung out, a twisted strand of two
  /// tans.
  List<(double, double, ui.Color)> _rope(double x0, double y0) {
    const c = TerrariumArt.coarse * 1.0;
    final (kx, ky) = ropeFrom(width);
    final fromX = x0 + kx * c;
    final fromY = y0 + ky * c;
    final topX = fromX - ropeLean * (fromX - opening.center.dx);
    final rows = ((fromY - opening.top) / c).ceil() + 1;
    return [
      for (var i = 1; i <= rows; i++)
        (
          TerrariumArt.snapCoarse(fromX + (topX - fromX) * i / rows),
          fromY - i * c,
          i.isEven ? Palette.wood10 : Palette.wood7,
        ),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    if (_phase == BasketPhase.away &&
        _sparks.isEmpty &&
        _confetti.isEmpty &&
        !fireworks &&
        _dew.isEmpty) {
      return;
    }
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    canvas.save();
    canvas.clipRect(opening);
    if (_flash > 0) {
      canvas.drawRect(
        opening,
        ui.Paint()
          ..blendMode = ui.BlendMode.screen
          ..color = Palette.cream3.withValues(alpha: 0.4 * _flash / flashFor),
      );
    }
    if (_sinceCatch case final t? when _phase != BasketPhase.away) {
      _renderRays(canvas, t);
    }
    _renderFireworks(canvas, paint);
    if (_sinceCatch case final t?) _renderRings(canvas, paint, t);
    if (_sincePop case final t?) _renderRings(canvas, paint, t);
    if (_phase != BasketPhase.away) {
      final m = mouth;
      final x0 = TerrariumArt.snapCoarse(m.dx + _wiggle);
      final y0 = TerrariumArt.snapCoarse(m.dy);
      for (final (x, y, color) in _rope(x0, y0)) {
        paint.color = color;
        canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
      }
      // White-hot for a blink as it pops down a size.
      final flash = (_sincePop ?? popFlashFor) < popFlashFor;
      for (final (cx, cy, color) in [
        ...cellsAt(width),
        if (_full) ..._heapAt(width),
      ]) {
        paint.color = flash ? Palette.cream3 : color;
        canvas.drawRect(
          ui.Rect.fromLTWH(x0 + cx * c, y0 + cy * c, c, c),
          paint,
        );
      }
    }
    for (final s in _sparks) {
      final k = 1 - s.t / s.life;
      paint.color = (s.gold ? Palette.bark15 : Palette.cream3).withValues(
        alpha: k,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(s.at.dx),
          TerrariumArt.snapCoarse(s.at.dy),
          c,
          c,
        ),
        paint,
      );
    }
    for (final f in _confetti) {
      final k = (1 - f.t / confettiLife).clamp(0.0, 1.0);
      // Each flutters, flat (two wide) then edge on (one) and back.
      final flat = math.sin(f.t * 12 + f.phase) > 0;
      paint.color = f.color.withValues(alpha: math.min(1, k * 2.5));
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(f.at.dx),
          TerrariumArt.snapCoarse(f.at.dy),
          flat ? 2 * c : c,
          c,
        ),
        paint,
      );
    }
    if (_sinceCatch case final t? when _phase != BasketPhase.away) {
      _renderStars(canvas, paint, t);
    }
    canvas.restore();
  }

  void _stepFireworks(double dt) {
    for (final sh in _shells) {
      sh.t += dt;
      if (sh.t >= shellRise && !sh.burst) {
        sh.burst = true;
        for (var k = 0; k < shellSparks; k++) {
          final a = k / shellSparks * 2 * math.pi + _random.nextDouble() * 0.2;
          final v = shellSpeed * (0.8 + 0.4 * _random.nextDouble());
          _embers.add(
            _Ember(
              at: sh.to,
              v: ui.Offset(math.cos(a), math.sin(a)) * v,
              life: emberLife * (0.8 + 0.4 * _random.nextDouble()),
              color: k.isEven ? sh.colors.$1 : sh.colors.$2,
            ),
          );
        }
        onFirework?.call();
      }
    }
    _shells.removeWhere((sh) => sh.burst);
    for (final e in [..._embers, ..._dew]) {
      e.t += dt;
      e.v = e.v * math.exp(-1.8 * dt) + const ui.Offset(0, 38) * dt;
      e.at += e.v * dt;
    }
    _embers.removeWhere((e) => e.t >= e.life);
    _dew.removeWhere((e) => e.t >= e.life);
  }

  /// A dewdrop's coarse pixels, from its middle: a point, then round.
  static const _dewDrop = [
    (0, -1, Palette.dusk2),
    (-1, 0, Palette.dusk0),
    (0, 0, Palette.cream3),
    (1, 0, Palette.dusk3),
    (-1, 1, Palette.dusk0),
    (0, 1, Palette.dusk2),
    (1, 1, Palette.dusk0),
  ];

  /// The fireworks going up (a spark with a short tail) and bursting
  /// (sparks falling and twinkling out), and the dewdrops popping up out
  /// of the basket, on whole coarse pixels.
  void _renderFireworks(ui.Canvas canvas, ui.Paint paint) {
    const c = TerrariumArt.coarse * 1.0;
    void cell(ui.Offset at, ui.Color color, double alpha) {
      paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(at.dx),
          TerrariumArt.snapCoarse(at.dy),
          c,
          c,
        ),
        paint,
      );
    }

    for (final sh in _shells) {
      if (sh.t < 0) continue;
      final k = 1 - math.pow(1 - sh.t / shellRise, 2).toDouble();
      final at = ui.Offset.lerp(sh.from, sh.to, k)!;
      for (var i = 1; i <= 3; i++) {
        final back = ui.Offset.lerp(sh.from, sh.to, math.max(0, k - i * 0.08))!;
        cell(back, Palette.bark15, 0.8 - i * 0.22);
      }
      cell(at, Palette.cream3, 1);
    }
    for (final e in _embers) {
      final k = e.t / e.life;
      // Twinkling out over its second half.
      if (k > 0.5 && ((e.t * 20).floor() + e.at.dx.floor()).isOdd) continue;
      cell(e.at, e.color, 1.4 - k);
    }
    for (final d in _dew) {
      final k = d.t / d.life;
      final x = TerrariumArt.snapCoarse(d.at.dx);
      final y = TerrariumArt.snapCoarse(d.at.dy);
      for (final (dx, dy, color) in _dewDrop) {
        paint.color = color.withValues(alpha: (1.5 - k).clamp(0.0, 1.0));
        canvas.drawRect(ui.Rect.fromLTWH(x + dx * c, y + dy * c, c, c), paint);
      }
    }
  }

  /// A slow-turning sunburst of soft gold behind it while it cheers.
  void _renderRays(ui.Canvas canvas, double t) {
    final fade = t < 0.2
        ? t / 0.2
        : (1 - (t - 0.2) / (bigCheerFor + 0.4)).clamp(0.0, 1.0);
    if (fade <= 0) return;
    final m = mouth + const ui.Offset(0, -20);
    final paint = ui.Paint()
      ..blendMode = ui.BlendMode.screen
      ..color = Palette.glow3.withValues(alpha: 0.45 * fade);
    final path = ui.Path();
    for (var i = 0; i < rayCount; i++) {
      final a = i / rayCount * 2 * math.pi + t * 0.6;
      const half = math.pi / rayCount * 0.45;
      path
        ..moveTo(m.dx, m.dy)
        ..lineTo(
          m.dx + raysReach * math.cos(a - half),
          m.dy + raysReach * math.sin(a - half),
        )
        ..lineTo(
          m.dx + raysReach * math.cos(a + half),
          m.dy + raysReach * math.sin(a + half),
        )
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  /// Two rings rushing out from the basket, cream then gold, on whole
  /// coarse pixels.
  void _renderRings(ui.Canvas canvas, ui.Paint paint, double t) {
    const c = TerrariumArt.coarse * 1.0;
    final m = mouth;
    for (final (i, color) in [Palette.cream3, Palette.bark15].indexed) {
      final r = (t - i * 0.12) * ringSpeed;
      if (r <= 2 || r >= ringReach) continue;
      paint.color = color.withValues(alpha: 1 - r / ringReach);
      final steps = (r * 2 * math.pi / c).ceil();
      final seen = <(double, double)>{};
      for (var k = 0; k < steps; k++) {
        final a = k / steps * 2 * math.pi;
        final x = TerrariumArt.snapCoarse(m.dx + r * math.cos(a));
        final y = TerrariumArt.snapCoarse(m.dy + r * 0.8 * math.sin(a));
        if (!seen.add((x, y))) continue;
        canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
      }
    }
  }

  /// Gold stars twinkling round it in turn while it cheers.
  void _renderStars(ui.Canvas canvas, ui.Paint paint, double t) {
    const c = TerrariumArt.coarse * 1.0;
    final m = mouth;
    const spots = [(-26, -40), (22, -46), (-30, -14), (28, -20), (0, -58)];
    for (final (i, (dx, dy)) in spots.indexed) {
      final k = math.sin((t * 2.2 - i * 0.37) * math.pi);
      if (k <= 0.2) continue;
      final x = TerrariumArt.snapCoarse(m.dx + dx);
      final y = TerrariumArt.snapCoarse(m.dy + dy);
      paint.color = Palette.cream3;
      canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
      if (k > 0.6) {
        paint.color = Palette.bark15;
        for (final (ox, oy) in [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          canvas.drawRect(
            ui.Rect.fromLTWH(x + ox * c, y + oy * c, c, c),
            paint,
          );
        }
      }
    }
  }
}

class _Shell {
  _Shell({
    required this.from,
    required this.to,
    required this.t,
    required this.colors,
  });

  final ui.Offset from, to;
  final (ui.Color, ui.Color) colors;
  double t;
  bool burst = false;
}

class _Ember {
  _Ember({
    required this.at,
    required this.v,
    required this.life,
    required this.color,
  });

  ui.Offset at, v;
  final double life;
  final ui.Color color;
  double t = 0;
}

class _Confetti {
  _Confetti({
    required this.at,
    required this.v,
    required this.color,
    required this.phase,
  });

  ui.Offset at, v;
  final ui.Color color;
  final double phase;
  double t = 0;
}

class _Spark {
  _Spark({
    required this.at,
    required this.v,
    required this.life,
    required this.gold,
  });

  ui.Offset at, v;
  final double life;
  final bool gold;
  double t = 0;
}
