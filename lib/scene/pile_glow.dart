import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'seed_glow.dart';
import 'terrarium_game.dart';

/// The glow round the litter once the rake has pulled it all into one pile
/// (`Litter.pile`), saying "sweep me": a soft pool of light breathing under
/// it, a ring rippling out every [every] seconds and pixel sparkles
/// twinkling over it. It flares as the pile forms ([flare]). Over the
/// ground band, under the light. With Reduce Motion the pool holds still,
/// with no ring or sparkles.
class PileGlow extends Component with HasGameReference<TerrariumGame> {
  PileGlow() : super(priority: Depth.guide - 4);

  /// Where the pile's middle is, or null when there's no pile.
  ui.Offset? at;

  /// Seconds it takes to fade in, and from one ring (and breath) to the
  /// next.
  static const fadeIn = 0.35, every = 1.2;

  /// How wide the pool is (art pixels from the middle) and how bright,
  /// dimmest to brightest over a breath.
  static const poolReach = 16.0, pool = (low: 0.35, high: 0.7);

  /// How far a ring spreads (art pixels), how long it takes and how bright
  /// it starts.
  static const ringReach = (4.0, 24.0), ringFor = 0.9, ringPeak = 0.8;

  /// How long the flare as the pile forms lasts, and how far its ring
  /// spreads.
  static const flareFor = 0.5, flareReach = 34.0;

  /// The sparkles over the pile: where each twinkles from the middle, in
  /// coarse pixels, and when in each [every] it's lit.
  static const sparkles = [
    (dx: -5, dy: -6, phase: 0.0),
    (dx: 4, dy: -8, phase: 0.33),
    (dx: 6, dy: -3, phase: 0.66),
    (dx: -3, dy: -10, phase: 0.5),
  ];

  /// Seconds since the pile formed, or null with none.
  double? get age => _age;
  double? _age;

  /// The pile just formed: the glow fades in and flares.
  void flare() => _age = 0;

  /// The burst as the pile is swept off: a bright flash and two rings
  /// rushing out over [burstFor] seconds, and [burstSparks] sparks flying
  /// out from it, [burstReach] art pixels at most.
  static const burstFor = 0.6, burstReach = 46.0, burstSparks = 10;

  ui.Offset? _burstAt;
  double _burstAge = 0;

  /// Where the last burst went off and how long ago, if it still shows.
  ui.Offset? get bursting => _burstAt;

  /// The pile was swept off from [mid]: it bursts. Not with Reduce Motion.
  void burst(ui.Offset mid) {
    if (game.reduceMotion) return;
    _burstAt = mid;
    _burstAge = 0;
  }

  @override
  void update(double dt) {
    if (_burstAt != null) {
      _burstAge += dt;
      if (_burstAge >= burstFor) _burstAt = null;
    }
    if (at == null) {
      _age = null;
      return;
    }
    _age = (_age ?? 0) + dt;
  }

  void _renderBurst(ui.Canvas canvas, ui.Offset mid) {
    final k = _burstAge / burstFor;
    final out = 1 - math.pow(1 - k, 3).toDouble();
    final color = waterGlowColor(game.lighting.glow);
    drawGlowPool(canvas, mid, 10 + 20 * out, 0.9 * (1 - k), Palette.cream3);
    drawGlowRing(canvas, mid, 6 + burstReach * out, 1 - k, Palette.cream3);
    drawGlowRing(canvas, mid, 4 + burstReach * 0.6 * out, 0.8 * (1 - k), color);
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    for (var i = 0; i < burstSparks; i++) {
      final a = i / burstSparks * 2 * math.pi + 0.3;
      final reach = burstReach * (0.55 + 0.45 * ((i * 7) % 5) / 4) * out;
      final p = mid + ui.Offset(math.cos(a) * reach, math.sin(a) * reach * 0.6);
      paint.color = (i.isEven ? Palette.cream3 : Palette.cream2).withValues(
        alpha: 1 - k,
      );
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

  /// The pool's brightness now.
  double get poolAlpha {
    final t = _age;
    if (t == null) return 0;
    final fade = math.min(1.0, t / fadeIn);
    if (game.reduceMotion) return fade * pool.high;
    final breath = 0.5 - 0.5 * math.cos(2 * math.pi * t / every);
    return fade * (pool.low + (pool.high - pool.low) * breath);
  }

  @override
  void render(ui.Canvas canvas) {
    if (_burstAt case final b?) _renderBurst(canvas, b);
    final mid = at, t = _age;
    if (mid == null || t == null) return;
    final color = waterGlowColor(game.lighting.glow);
    drawGlowPool(canvas, mid, poolReach, poolAlpha, color);
    if (game.reduceMotion) return;
    if (t < flareFor) {
      final k = t / flareFor;
      final spread = 1 - math.pow(1 - k, 3).toDouble();
      drawGlowRing(canvas, mid, 6 + flareReach * spread, 1 - k, Palette.cream3);
    }
    final k = (t % every) / ringFor;
    if (k < 1) {
      final spread = 1 - math.pow(1 - k, 2).toDouble();
      final r = ringReach.$1 + (ringReach.$2 - ringReach.$1) * spread;
      drawGlowRing(canvas, mid, r, ringPeak * (1 - k), color);
    }
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    for (final s in sparkles) {
      final p = ((t / every + s.phase) % 1.0);
      if (p > 0.45) continue;
      final big = p < 0.2;
      paint.color = Palette.cream3.withValues(alpha: big ? 1 : 0.7);
      final x = TerrariumArt.snapCoarse(mid.dx) + s.dx * c;
      final y = TerrariumArt.snapCoarse(mid.dy) + s.dy * c;
      canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
      if (big) {
        for (final (ox, oy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          canvas.drawRect(
            ui.Rect.fromLTWH(x + ox * c, y + oy * c, c, c),
            paint..color = Palette.cream2.withValues(alpha: 0.8),
          );
        }
      }
    }
  }
}
