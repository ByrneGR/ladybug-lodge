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

  /// Just caught the pile: dipping, its burner flaring.
  cheering,

  /// Lifting off up out of the window after a hit.
  lifting,

  /// Sinking back behind the sill: the pile came apart, or missed.
  sinking,
}

/// A little hot-air balloon in the window's view, the raked pile's target
/// (`docs/balloon-basket-plan.md`): once the whole litter's in one pile,
/// ready to fling ([arrive]), it rises from behind the sill and sways
/// across the view on the breeze. A piece flung out the window that comes
/// near its basket's [mouth] is drawn in ([pullOf]) and dropped in
/// ([take]); the first is a hit ([TerrariumGame.basketHit]): it dips, its
/// burner flares, sparkles burst and it lifts off. A miss, or a pile come
/// apart ([leave]), and it sinks away.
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
  static const hitNote = 'Right in the basket!';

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
  ({ui.Offset pull, bool inside}) pullOf(ui.Offset at, double dt) {
    if (!catching) return (pull: ui.Offset.zero, inside: false);
    final d = mouth - at;
    if (d.distance <= catchReach) return (pull: ui.Offset.zero, inside: true);
    if (d.distance > pullReach) return (pull: ui.Offset.zero, inside: false);
    final nearness = 1 - d.distance / pullReach;
    final k = 1 - math.exp(-pullRate * (0.5 + nearness) * dt);
    return (pull: d * k, inside: false);
  }

  /// A piece dropped in: the basket dips and sparkles. The first is the
  /// hit ([TerrariumGame.basketHit]); true if this was it.
  bool take() {
    _caught++;
    _dipV += 46;
    _burst(_caught == 1 ? 14 : 5);
    if (_caught > 1) return false;
    _sinceFling = null;
    _flare = cheerFor + liftTime;
    _go(BalloonPhase.cheering);
    game.basketHit(mouth);
    return true;
  }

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
    }
    _stepSparks(dt);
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
        if (_t >= cheerFor) _go(BalloonPhase.lifting);
      case BalloonPhase.lifting:
        final k = (_t / liftTime).clamp(0.0, 1.0);
        _offset = _offsetFrom - (above + _offsetFrom) * _easeIn(k);
        if (k >= 1) _phase = BalloonPhase.away;
      case BalloonPhase.swaying || BalloonPhase.away:
        break;
    }
  }

  /// Sparkles burst out round the basket.
  void _burst(int n) {
    final m = mouth;
    for (var i = 0; i < n; i++) {
      final a = -math.pi * _random.nextDouble();
      final speed = 30 + _random.nextDouble() * 40;
      _sparks.add(
        _Spark(
          at: m,
          v: ui.Offset(math.cos(a), math.sin(a)) * speed,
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

  /// The burner's flame, flickering, while it flares.
  List<(int, int, ui.Color)> get _flame {
    if (_flare <= 0) return const [];
    final flick = (_clock * 14).floor().isEven;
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
    if (_phase == BalloonPhase.away && _sparks.isEmpty) return;
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    canvas.save();
    canvas.clipRect(opening);
    if (_phase != BalloonPhase.away) {
      final m = mouth;
      final x0 = TerrariumArt.snapCoarse(m.dx);
      final y0 = TerrariumArt.snapCoarse(m.dy);
      for (final (cx, cy, color) in [...cells, ..._flame]) {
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
    canvas.restore();
  }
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
