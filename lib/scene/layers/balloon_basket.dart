import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// Where the balloon is in its visit (`docs/balloon-basket-plan.md`).
enum BalloonPhase {
  /// Not in the window.
  away,

  /// Coming up from behind the sill.
  rising,

  /// Swaying across the view, waiting for the pile.
  swaying,

  /// Just caught the pile: plunging, wiggling, its burner roaring.
  cheering,

  /// Lifting off up out of the window after a hit.
  lifting,

  /// Sinking back behind the sill: the pile came apart, or missed.
  sinking,
}

/// A little hot-air balloon in the window's view, the raked pile's target
/// (`docs/balloon-basket-plan.md`): once the whole litter's in one pile,
/// ready to fling ([arrive]), it rises from behind the sill and sways
/// across the view on the breeze. The pile flung out the window as one
/// bundle ([PileBundle]) that comes near its basket's [mouth] is drawn in
/// ([pullOf]) and drops in whole ([catchBundle]), the hit
/// ([TerrariumGame.basketHit]): a big moment, then it lifts off. A miss,
/// or a pile come apart ([leave]), and it sinks away.
///
/// Drawn on whole coarse pixels in palette colors, unlit like the rest of
/// the view, clipped to the window's opening (so it slips behind the sill
/// and the frame), under the leaves flying out ([Depth.outside]).
class BalloonBasket extends Component with HasGameReference<TerrariumGame> {
  BalloonBasket({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.birds);

  final math.Random _random;

  /// Seconds it takes to come up, sink away and lift off.
  static const riseTime = 1.6, sinkTime = 1.3, liftTime = 2.6;

  /// How long it dips and flares after a hit before lifting off.
  static const cheerFor = 0.9;

  /// How far either side of the window's middle it sways, and how long a
  /// sway there and back takes, in seconds; and its bob, up and down.
  static const swayReach = 78.0, swayEvery = 10.0;
  static const bobReach = 2.0, bobEvery = 2.8;

  /// How far above the sill its basket's mouth hangs: where leaves flung
  /// up are still about half size.
  static const mouthAbove = 45.0;

  /// How far below its place it starts coming up (out of sight behind the
  /// sill), and how far up it lifts off (out of the top).
  static const below = 100.0, above = 170.0;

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

  BalloonPhase get phase => _phase;
  BalloonPhase _phase = BalloonPhase.away;

  /// Seconds into its phase.
  double _t = 0;

  /// How far below its place it's drawn (negative: above), and where its
  /// phase started from.
  double _offset = below, _offsetFrom = below;

  /// Its sway's clock.
  double _clock = 0;

  /// Its dip on a catch: a spring.
  double _dip = 0, _dipV = 0;

  /// How long its burner flares on, in seconds.
  double _flare = 0;

  /// Seconds since a fling with nothing caught, or null.
  double? _sinceFling;

  /// How many pieces it's caught this visit.
  int get caught => _caught;
  int _caught = 0;

  final _sparks = <_Spark>[];

  /// The window's opening, which it's seen through.
  static ui.Rect get opening => TerrariumArt.windowPanes.first;

  /// Whether a piece can drop in now.
  bool get catching =>
      _phase == BalloonPhase.swaying || _phase == BalloonPhase.cheering;

  /// Whether it's in the window at all.
  bool get showing => _phase != BalloonPhase.away;

  /// The middle of its basket's mouth, in art pixels.
  ui.Offset get mouth => ui.Offset(
    opening.center.dx + swayReach * math.sin(_clock / swayEvery * 2 * math.pi),
    opening.bottom -
        mouthAbove +
        bobReach * math.sin(_clock / bobEvery * 2 * math.pi) +
        _offset +
        _dip,
  );

  /// The pile's ready: it comes up from behind the sill (from wherever it
  /// was, if it was sinking).
  void arrive() {
    if (_phase != BalloonPhase.away && _phase != BalloonPhase.sinking) {
      return;
    }
    if (_phase == BalloonPhase.away) {
      _clock = _random.nextDouble() * swayEvery;
      _caught = 0;
      _full = false;
      _sinceCatch = null;
      _cheerFor = cheerFor;
    }
    _go(BalloonPhase.rising);
    _sinceFling = null;
  }

  /// The pile came apart before it was flung: it sinks away.
  void leave() {
    if (_phase == BalloonPhase.rising || _phase == BalloonPhase.swaying) {
      _go(BalloonPhase.sinking);
    }
  }

  /// The pile was flung: if nothing drops in by [missWait], it sinks away.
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
  /// ([full]), it plunges and bounces back, the window flashes, two rings
  /// rush out from it, sparkles burst and confetti flies up and flutters
  /// down, stars twinkle round it, its burner roars ([bigFlame]) and it
  /// wiggles for joy for [bigCheerFor] before lifting off. The hit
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
    _flare = bigCheerFor + liftTime;
    _go(BalloonPhase.cheering);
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
  static const bigCheerFor = 1.8, flashFor = 0.35;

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

  /// Whether its burner roars: a bundle's catch.
  bool get bigFlame => _sinceCatch != null;

  void _go(BalloonPhase p) {
    _phase = p;
    _t = 0;
    _offsetFrom = _offset;
  }

  static double _easeOut(double k) => 1 - (1 - k) * (1 - k);
  static double _easeIn(double k) => k * k;

  @override
  void update(double dt) {
    if (game.reduceMotion && _phase != BalloonPhase.away) {
      _phase = BalloonPhase.away;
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
    if (_phase == BalloonPhase.away) return;
    _t += dt;
    _clock += dt;
    _flare = math.max(0, _flare - dt);
    // The dip springs back.
    _dipV += (-120 * _dip - 9 * _dipV) * dt;
    _dip += _dipV * dt;
    if (_sinceFling case final s?) {
      _sinceFling = s + dt;
      if (_sinceFling! >= missWait) {
        _sinceFling = null;
        _go(BalloonPhase.sinking);
      }
    }
    switch (_phase) {
      case BalloonPhase.rising:
        final k = (_t / riseTime).clamp(0.0, 1.0);
        _offset = _offsetFrom * (1 - _easeOut(k));
        if (k >= 1) _go(BalloonPhase.swaying);
      case BalloonPhase.sinking:
        final k = (_t / sinkTime).clamp(0.0, 1.0);
        _offset = _offsetFrom + (below - _offsetFrom) * _easeIn(k);
        if (k >= 1) _phase = BalloonPhase.away;
      case BalloonPhase.cheering:
        if (_t >= _cheerFor) _go(BalloonPhase.lifting);
      case BalloonPhase.lifting:
        final k = (_t / liftTime).clamp(0.0, 1.0);
        _offset = _offsetFrom - (above + _offsetFrom) * _easeIn(k);
        if (k >= 1) {
          _phase = BalloonPhase.away;
          _sinceCatch = null;
        }
      case BalloonPhase.swaying || BalloonPhase.away:
        break;
    }
  }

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

  /// Its pixels, in coarse cells from the mouth's middle (the basket's
  /// rim's top-left is (-3, 0)), each with its color: its envelope's rose
  /// and cream gores, lit from the upper left and outlined, its burner
  /// and ropes, and its wicker basket.
  static final List<(int, int, ui.Color)> cells = _draw();

  static List<(int, int, ui.Color)> _draw() {
    const rows = 15, top = -18;
    double halfAt(int r) {
      final y = r + 0.5;
      if (r <= 8) return math.sqrt(math.max(0, 49 - (y - 7) * (y - 7)));
      return 7 - (y - 8.5) / 5.5 * 4.6;
    }

    bool inEnvelope(int c, int r) =>
        r >= 0 && r < rows && (c + 0.5).abs() <= halfAt(r);
    final out = <(int, int, ui.Color)>[];
    for (var r = 0; r < rows; r++) {
      for (var c = -7; c <= 6; c++) {
        if (!inEnvelope(c, r)) continue;
        final edge =
            !inEnvelope(c - 1, r) ||
            !inEnvelope(c + 1, r) ||
            !inEnvelope(c, r - 1) ||
            !inEnvelope(c, r + 1);
        final ui.Color color;
        if (edge) {
          color = Palette.ink0;
        } else {
          final u = ((c + 0.5) / halfAt(r)).clamp(-1.0, 1.0);
          final gore = ((math.asin(u) / math.pi + 0.5) * 6).floor().clamp(0, 5);
          final light = -u * 0.7 - (r / rows - 0.35) * 0.9;
          final tone = light > 0.45
              ? 2
              : light > -0.2
              ? 1
              : 0;
          const rose = [Palette.coral0, Palette.coral1, Palette.blush0];
          const cream = [Palette.cream0, Palette.cream2, Palette.cream3];
          color = (gore.isEven ? rose : cream)[tone];
        }
        out.add((c, top + r, color));
      }
    }
    // A glint on its sunny shoulder.
    out.add((-4, top + 3, Palette.cream3));
    // The burner under its throat, and the ropes down to the basket.
    out
      ..add((-1, -3, Palette.chitin3))
      ..add((0, -3, Palette.chitin3))
      ..add((-2, -3, Palette.wood5))
      ..add((1, -3, Palette.wood5));
    for (final r in [-2, -1]) {
      out
        ..add((-3, r, Palette.wood5))
        ..add((2, r, Palette.wood5));
    }
    // The wicker basket: a lit rim, a woven middle, a shaded foot.
    for (var c = -3; c <= 2; c++) {
      out
        ..add((c, 0, c == 2 ? Palette.wood10 : Palette.wood12))
        ..add((c, 1, (c.isEven) ? Palette.wood10 : Palette.wood7))
        ..add((c, 2, (c.isOdd) ? Palette.wood10 : Palette.wood7))
        ..add((c, 3, Palette.wood4));
    }
    return out;
  }

  /// The pile's leaves heaped over its rim, once a bundle's in.
  static const _heaped = [
    (-3, -1, Palette.bark7),
    (-2, -1, Palette.bark10),
    (-1, -2, Palette.bark7),
    (-1, -1, Palette.bark12),
    (0, -1, Palette.bark5),
    (1, -2, Palette.bark10),
    (1, -1, Palette.bark7),
    (2, -1, Palette.bark12),
  ];

  /// The burner's flame, flickering, while it flares.
  List<(int, int, ui.Color)> get _flame {
    if (_flare <= 0) return const [];
    final flick = (_clock * 14).floor().isEven;
    if (bigFlame) {
      return [
        for (final x in [-2, -1, 0, 1]) (x, -4, Palette.glow3),
        (-1, -5, flick ? Palette.cream3 : Palette.glow3),
        (0, -5, Palette.cream3),
        (flick ? -2 : 1, -5, Palette.bark13),
        (-1, -6, flick ? Palette.bark13 : Palette.cream3),
        (0, -6, flick ? Palette.cream3 : Palette.bark13),
        (flick ? -1 : 0, -7, Palette.glow3),
        (flick ? 0 : -1, -8, Palette.bark13),
      ];
    }
    return [
      (-1, -4, Palette.glow3),
      (0, -4, Palette.glow3),
      (-1, -5, flick ? Palette.cream3 : Palette.bark13),
      (0, -5, flick ? Palette.bark13 : Palette.cream3),
      (flick ? -1 : 0, -6, Palette.glow3),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    if (_phase == BalloonPhase.away &&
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
    if (_sinceCatch case final t? when _phase != BalloonPhase.away) {
      _renderRays(canvas, t);
    }
    _renderFireworks(canvas, paint);
    if (_sinceCatch case final t?) _renderRings(canvas, paint, t);
    if (_phase != BalloonPhase.away) {
      final m = mouth;
      final x0 = TerrariumArt.snapCoarse(m.dx + _wiggle);
      final y0 = TerrariumArt.snapCoarse(m.dy);
      for (final (cx, cy, color) in [
        ...cells,
        if (_full) ..._heaped,
        ..._flame,
      ]) {
        paint.color = color;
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
    if (_sinceCatch case final t? when _phase != BalloonPhase.away) {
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
