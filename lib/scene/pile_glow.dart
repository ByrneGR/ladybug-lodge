import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'pixel_glow.dart';
import 'seed_glow.dart';
import 'terrarium_game.dart';

/// The glow round the pile the rake gathers. It shows as soon as two pieces
/// lie together (`Gathering`), small, and grows with each piece brought onto
/// it ([share], [gulp]: it springs bigger, overshooting, with a bright ring);
/// once the litter's all in one pile (`Litter.pile`, [whole]) it says
/// "sweep me": full size, pixel sparkles twinkling over it, flaring as it
/// forms ([flare]). A soft pool of light breathes under it and a ring
/// ripples out every [every] seconds. Over the ground band, under the
/// light. With Reduce Motion the pool holds still at its size, with no
/// rings or sparkles.
class PileGlow extends Component with HasGameReference<TerrariumGame> {
  PileGlow() : super(priority: Depth.guide - 4);

  /// Where the pile's middle is, or null when there's no pile.
  ui.Offset? at;

  /// Whether it's the whole litter in one pile, ready to sweep.
  bool whole = false;

  /// How much of the litter is in the pile, 0 to 1: it grows with it.
  double share = 0;

  /// How wide the pool is while the pile forms (art pixels from the
  /// middle): [formingReach] with its first two pieces, up toward
  /// [poolReach] as the rest join.
  static const formingReach = (11.0, 15.0);

  /// How wide the pool is now, springing toward its size ([reachNow]).
  double get reach => _reach;
  double _reach = 0, _reachSpeed = 0;

  /// The pool's size springs: [springStiff] pulls it toward its size,
  /// [springDamp] calms it, so it overshoots a little.
  static const springStiff = 260.0, springDamp = 14.0;

  /// A piece joining kicks it out [gulpKick] art pixels a second, and a
  /// bright ring spreads [gulpReach] past it over [gulpFor] seconds.
  static const gulpKick = 70.0, gulpReach = 14.0, gulpFor = 0.4;

  double? _gulpAge;

  /// How wide the pool should be now.
  double get reachNow => whole
      ? poolReach
      : formingReach.$1 + (formingReach.$2 - formingReach.$1) * share;

  /// A piece was just brought onto the pile: it springs bigger with a
  /// bright ring (not with Reduce Motion).
  void gulp() {
    if (game.reduceMotion) return;
    _reachSpeed += gulpKick;
    _gulpAge = 0;
  }

  /// How long since it last flared ([flare]), while it shows.
  double? _flareAge;

  /// Seconds it takes to fade in, and from one ring (and breath) to the
  /// next.
  static const fadeIn = 0.35, every = 1.2;

  /// How wide the pool is (art pixels from the middle) and how bright,
  /// dimmest to brightest over a breath.
  static const poolReach = 18.0, pool = (low: 0.55, high: 0.9);

  /// How much fainter the pool's inside is than its rim.
  static const fillShare = 0.4;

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

  /// The whole pile just formed: the glow flares.
  void flare() => _flareAge = 0;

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
    if (_gulpAge case final g?) _gulpAge = g + dt >= gulpFor ? null : g + dt;
    if (_flareAge case final f?) _flareAge = f + dt >= flareFor ? null : f + dt;
    if (at == null) {
      _age = null;
      _reach = _reachSpeed = 0;
      _flareAge = _gulpAge = null;
      return;
    }
    if (_age == null) _reach = reachNow * 0.4;
    _age = (_age ?? 0) + dt;
    if (game.reduceMotion) {
      _reach = reachNow;
      _reachSpeed = 0;
    } else {
      // A damped spring, stepped finely so a long frame doesn't fling it.
      var left = math.min(dt, 0.1);
      while (left > 0) {
        final h = math.min(left, 1 / 120);
        _reachSpeed +=
            (springStiff * (reachNow - _reach) - springDamp * _reachSpeed) * h;
        _reach += _reachSpeed * h;
        left -= h;
      }
    }
  }

  void _renderBurst(ui.Canvas canvas, ui.Offset mid) {
    final k = _burstAge / burstFor;
    final out = 1 - math.pow(1 - k, 3).toDouble();
    final color = waterGlowColor(game.lighting.glow);
    drawGlowPool(canvas, mid, 10 + 20 * out, 0.9 * (1 - k), Palette.cream3);
    PixelOval.of(6 + burstReach * out)
        .draw(canvas, mid, rim: Palette.cream3.withValues(alpha: 1 - k));
    PixelOval.of(4 + burstReach * 0.6 * out)
        .draw(canvas, mid, rim: color.withValues(alpha: 0.8 * (1 - k)));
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
    final size = _reach / poolReach;
    final a = poolAlpha;
    drawGlowPool(canvas, mid, math.max(1.0, _reach), a, color);
    // The pool in crisp pixels too, so it reads on the bright moss.
    PixelOval.of(math.max(2.0, _reach)).draw(
      canvas,
      mid,
      fill: Palette.cream2.withValues(alpha: a * fillShare),
      rim: Palette.cream3.withValues(alpha: a),
    );
    if (game.reduceMotion) return;
    if (_gulpAge case final g?) {
      final k = g / gulpFor;
      final spread = 1 - math.pow(1 - k, 3).toDouble();
      PixelOval.of(_reach).draw(
        canvas,
        mid,
        fill: Palette.cream3.withValues(alpha: 0.6 * (1 - k)),
      );
      PixelOval.of(_reach + gulpReach * spread)
          .draw(canvas, mid, rim: Palette.cream3.withValues(alpha: 1 - k));
    }
    if (_flareAge case final f?) {
      final k = f / flareFor;
      final spread = 1 - math.pow(1 - k, 3).toDouble();
      PixelOval.of(6 + flareReach * spread)
          .draw(canvas, mid, rim: Palette.cream3.withValues(alpha: 1 - k));
    }
    final k = (t % every) / ringFor;
    if (k < 1) {
      final spread = 1 - math.pow(1 - k, 2).toDouble();
      final r = (ringReach.$1 + (ringReach.$2 - ringReach.$1) * spread) * size;
      PixelOval.of(math.max(_reach, r)).draw(
        canvas,
        mid,
        rim: Palette.cream2.withValues(
          alpha: ringPeak * (whole ? 1 : 0.6) * (1 - k),
        ),
      );
    }
    if (!whole) return;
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
