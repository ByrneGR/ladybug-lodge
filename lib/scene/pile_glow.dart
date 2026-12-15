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
/// "sweep me", plainly not just a few pieces together: it turns from cream
/// to gold, bursts as it forms ([flare]: a flash, rings rushing out, sparks
/// flung up and falling), and then a slow sunburst turns behind it
/// ([raysReach]) while sparkles circle it ([orbit]). A soft pool of light
/// breathes under it and a ring ripples out every [every] seconds. Over
/// the ground band, under the light. With Reduce Motion the pool holds
/// still at its size, gold once it's whole, with no rings, rays or
/// sparkles.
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
      ? wholeReach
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

  /// How long the flare as the pile forms lasts, how far its rings
  /// spread, and how many sparks it flings up ([flareSparks], up to
  /// [sparkRise] art pixels a second, falling back at [sparkFall]).
  static const flareFor = 0.9, flareReach = 56.0, flareSparks = 14;
  static const sparkRise = 110.0, sparkFall = 260.0;

  /// The whole pile's pool: wider than a forming one's, and gold.
  static const wholeReach = 22.0;

  /// The sunburst behind the whole pile: [rays] soft rays out to
  /// [raysReach] art pixels, turning [raysTurn] turns a second, fading in
  /// over [raysIn] seconds and breathing with the pool.
  static const rays = 10, raysReach = 46.0, raysTurn = 0.05, raysIn = 0.6;

  /// The sparkles circling the whole pile: how many, how far out (art
  /// pixels across, and squashed flat on the ground by [orbitFlat]) and
  /// how long a lap takes.
  static const orbit = 6, orbitReach = 26.0, orbitFlat = 0.55, orbitLap = 3.2;

  /// Seconds since the pile formed, or null with none.
  double? get age => _age;
  double? _age;

  /// How long the litter has been all in one pile, or null if it isn't.
  double? _wholeAge;

  /// The whole pile just formed: the glow flares, and springs out to its
  /// gold size.
  void flare() {
    _flareAge = 0;
    if (!game.reduceMotion) _reachSpeed += gulpKick * 1.6;
  }

  /// Whether it's flaring now.
  bool get flaring => _flareAge != null;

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
    _wholeAge = whole && at != null ? (_wholeAge ?? 0) + dt : null;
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
    final gold = whole;
    final color = gold
        ? ui.Color.lerp(game.lighting.glow, Palette.glow3, 0.6)!
        : waterGlowColor(game.lighting.glow);
    final size = _reach / poolReach;
    final a = poolAlpha;
    if (gold && !game.reduceMotion) _renderRays(canvas, mid, a);
    drawGlowPool(canvas, mid, math.max(1.0, _reach), a, color);
    // The pool in crisp pixels too, so it reads on the bright moss.
    PixelOval.of(math.max(2.0, _reach)).draw(
      canvas,
      mid,
      fill: (gold ? Palette.glow2 : Palette.cream2).withValues(
        alpha: a * fillShare,
      ),
      rim: (gold ? Palette.glow3 : Palette.cream3).withValues(alpha: a),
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
    if (_flareAge case final f?) _renderFlare(canvas, mid, f);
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
    if (whole) _renderOrbit(canvas, mid, t);
  }

  /// The whole pile's sunburst: soft gold rays turning slowly behind it,
  /// fading in as it forms and breathing with the pool ([alpha]). Soft
  /// light, so it's smooth.
  void _renderRays(ui.Canvas canvas, ui.Offset mid, double alpha) {
    final w = _wholeAge ?? 0;
    final k = math.min(1.0, w / raysIn) * alpha;
    if (k <= 0) return;
    final reach = raysReach * (0.6 + 0.4 * math.min(1.0, w / raysIn));
    final paint = ui.Paint()
      ..blendMode = ui.BlendMode.screen
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3)
      ..shader = ui.Gradient.radial(
        mid,
        reach,
        [
          Palette.cream3.withValues(alpha: 0.55 * k),
          Palette.glow3.withValues(alpha: 0.3 * k),
          Palette.glow3.withValues(alpha: 0),
        ],
        const [0, 0.45, 1],
      );
    final turn = 2 * math.pi * raysTurn * w;
    const half = math.pi / rays * 0.4;
    final path = ui.Path();
    for (var i = 0; i < rays; i++) {
      final ang = turn + 2 * math.pi * i / rays;
      final long = reach * (i.isEven ? 1 : 0.65);
      // Flat on the ground, like the pool.
      ui.Offset tip(double a) =>
          mid + ui.Offset(math.cos(a) * long, math.sin(a) * long * orbitFlat);
      final l = tip(ang - half), r = tip(ang + half);
      path
        ..moveTo(mid.dx, mid.dy)
        ..lineTo(l.dx, l.dy)
        ..lineTo(r.dx, r.dy)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  /// The burst as the whole pile forms, [f] seconds in: a gold flash over
  /// it, a cream ring and a gold one rushing out, and [flareSparks] sparks
  /// flung up and out, falling back, on whole coarse pixels.
  void _renderFlare(ui.Canvas canvas, ui.Offset mid, double f) {
    final k = f / flareFor;
    final spread = 1 - math.pow(1 - k, 3).toDouble();
    final flash = math.max(0.0, 1 - k * 3);
    if (flash > 0) {
      drawGlowPool(canvas, mid, 14 + 16 * spread, flash, Palette.cream3);
      PixelOval.of(
        wholeReach,
      ).draw(canvas, mid, fill: Palette.cream3.withValues(alpha: 0.8 * flash));
    }
    PixelOval.of(8 + flareReach * spread)
        .draw(canvas, mid, rim: Palette.cream3.withValues(alpha: 1 - k));
    PixelOval.of(6 + flareReach * 0.7 * spread)
        .draw(canvas, mid, rim: Palette.glow3.withValues(alpha: 1 - k));
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    for (var i = 0; i < flareSparks; i++) {
      final ang = i / flareSparks * 2 * math.pi + 0.2;
      final speed = sparkRise * (0.6 + 0.4 * ((i * 5) % 7) / 6);
      final p =
          mid +
          ui.Offset(
            math.cos(ang) * speed * 0.6 * f,
            math.sin(ang) * speed * 0.35 * f - speed * f + sparkFall * f * f,
          );
      paint.color = [
        Palette.cream3,
        Palette.glow3,
        Palette.glow2,
      ][i % 3].withValues(alpha: math.min(1.0, (1 - k) * 1.6));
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

  /// The sparkles circling the whole pile, [t] seconds since it showed:
  /// each a coarse pixel on a flat ring round it, twinkling into a little
  /// cross now and then.
  void _renderOrbit(ui.Canvas canvas, ui.Offset mid, double t) {
    final w = _wholeAge ?? 0;
    final grow = math.min(1.0, w / raysIn);
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    for (var i = 0; i < orbit; i++) {
      final ang = 2 * math.pi * (w / orbitLap + i / orbit);
      // A little higher at the back of the ring than the front, bobbing.
      final p =
          mid +
          ui.Offset(
            math.cos(ang) * orbitReach * grow,
            math.sin(ang) * orbitReach * orbitFlat * grow -
                4 -
                2 * math.sin(t * 4 + i),
          );
      final x = TerrariumArt.snapCoarse(p.dx),
          y = TerrariumArt.snapCoarse(p.dy);
      final twinkle = ((t / every + i / orbit) % 1.0) < 0.22;
      paint.color = (i.isEven ? Palette.cream3 : Palette.glow3).withValues(
        alpha: grow,
      );
      canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
      if (!twinkle) continue;
      paint.color = Palette.cream2.withValues(alpha: 0.8 * grow);
      for (final (ox, oy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        canvas.drawRect(ui.Rect.fromLTWH(x + ox * c, y + oy * c, c, c), paint);
      }
    }
  }
}
