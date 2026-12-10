import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../depth.dart';
import '../terrarium_game.dart';

class DustMote {
  DustMote(
    this.position,
    this.drift,
    this.phase,
    this.base, {
    this.near = false,
    this.glintEvery = 8,
  });

  Offset position;
  final Offset drift;
  final double phase;

  /// Brightness away from the shafts: hardly any.
  final double base;

  /// A soft, out-of-focus mote close to the eye ([DustMotes.nearCount]),
  /// rather than a one-pixel speck.
  final bool near;

  /// About how many seconds between its glints, as it turns in the light.
  final double glintEvery;
}

/// Dust in the planter's air, as in a sunlit room: specks a pixel each,
/// hardly there in the shade and lit up as they drift through a shaft
/// (`LightBeams.shaftAt`), now and then glinting as one turns in the light.
/// They drift lazily, rising a little in the warm air. A few soft,
/// out-of-focus motes float nearer the eye, bigger and slower. A gust
/// through the window sweeps them along as it passes.
class DustMotes extends Component with HasGameReference<TerrariumGame> {
  DustMotes({this.count = 160, this.nearCount = 9, int seed = 3})
    : _random = math.Random(seed),
      super(priority: Depth.dust);

  final int count;
  final int nearCount;
  final math.Random _random;

  /// Where dust floats: inside the planter, above the moss.
  static const area = Rect.fromLTRB(12, 130, 340, 670);

  /// How long a glint lasts, seconds.
  static const glintFor = 0.18;

  final motes = <DustMote>[];
  double _t = 0;

  @override
  Future<void> onLoad() async {
    Offset anywhere() => Offset(
      area.left + _random.nextDouble() * area.width,
      area.top + _random.nextDouble() * area.height,
    );
    for (var i = 0; i < count; i++) {
      motes.add(
        DustMote(
          anywhere(),
          // Lazy: a few pixels a second, mostly sideways and a little up.
          Offset(
            -0.6 + _random.nextDouble() * 2.2,
            -1.2 + _random.nextDouble() * 1.4,
          ),
          _random.nextDouble() * 2 * math.pi,
          0.05 + _random.nextDouble() * 0.08,
          glintEvery: 5 + _random.nextDouble() * 10,
        ),
      );
    }
    for (var i = 0; i < nearCount; i++) {
      motes.add(
        DustMote(
          anywhere(),
          Offset(
            -0.3 + _random.nextDouble() * 0.9,
            -0.6 + _random.nextDouble() * 0.6,
          ),
          _random.nextDouble() * 2 * math.pi,
          0.0,
          near: true,
        ),
      );
    }
  }

  @override
  void update(double dt) {
    if (game.reduceMotion) return;
    _t += dt;
    for (final m in motes) {
      final sway = Offset(
        math.sin(_t * 0.4 + m.phase) * 1.6,
        math.cos(_t * 0.29 + m.phase * 1.3) * 1.1,
      );
      // A gust through the window pushes it along (`Breeze.push`).
      final gust = game.isLoaded ? game.breeze.push(m.position) : Offset.zero;
      var p = m.position + (m.drift + sway + gust) * dt;
      // Wrap around, so the air never empties.
      if (p.dx > area.right) p = Offset(area.left, p.dy);
      if (p.dx < area.left) p = Offset(area.right, p.dy);
      if (p.dy > area.bottom) p = Offset(p.dx, area.top);
      if (p.dy < area.top) p = Offset(p.dx, area.bottom);
      m.position = p;
    }
  }

  /// Whether [m] is glinting right now (only specks, and only shown in the
  /// light).
  bool glinting(DustMote m) {
    if (m.near) return false;
    final cycle = (_t + m.phase * m.glintEvery) % m.glintEvery;
    return cycle < glintFor;
  }

  /// [m]'s brightness right now, 0 to 1.
  double brightnessOf(DustMote m) {
    final lit = game.beams.shaftAt(m.position);
    final twinkle = 0.75 + 0.25 * math.sin(_t * 1.3 + m.phase * 3);
    final glint = glinting(m) ? 1.0 + 1.5 * lit : 1.0;
    final a = m.near
        ? 0.07 + lit * 0.35
        : (m.base + lit * 1.4) * twinkle * glint;
    return (game.lighting.dustStrength * a).clamp(0.0, 1.0);
  }

  @override
  void render(Canvas canvas) {
    final color = game.lighting.dust;
    final speck = Paint()
      ..blendMode = BlendMode.screen
      ..isAntiAlias = false;
    final soft = Paint()
      ..blendMode = BlendMode.screen
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
    for (final m in motes) {
      final a = brightnessOf(m);
      if (a < 0.02) continue;
      if (m.near) {
        // Out of focus: soft, and drawn where it is.
        soft.color = color.withValues(alpha: a);
        canvas.drawCircle(m.position, 2.5, soft);
        continue;
      }
      speck.color = color.withValues(alpha: a);
      // Snapped to the pixel grid: one crisp pixel, and a glint's cross.
      final x = m.position.dx.floorToDouble();
      final y = m.position.dy.floorToDouble();
      canvas.drawRect(Rect.fromLTWH(x, y, 1, 1), speck);
      if (glinting(m) && a > 0.3) {
        speck.color = color.withValues(alpha: a * 0.45);
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          canvas.drawRect(Rect.fromLTWH(x + dx, y + dy, 1, 1), speck);
        }
      }
    }
  }
}
