import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

class DustMote {
  DustMote(this.position, this.drift, this.phase, this.base, this.size);
  Offset position;
  final Offset drift;
  final double phase;

  /// Brightness away from the beams.
  final double base;

  /// 1 or 2 coarse pixels ([TerrariumArt.coarse]).
  final double size;
}

/// Specks of dust drifting through the jar's air, one coarse pixel each, faint
/// in shadow and sparkling as they cross a beam.
class DustMotes extends Component with HasGameReference<TerrariumGame> {
  DustMotes({this.count = 44, int seed = 3})
    : _random = math.Random(seed),
      super(priority: Depth.dust);

  final int count;
  final math.Random _random;

  /// Where dust floats: inside the glass, above the moss.
  static const area = Rect.fromLTRB(12, 140, 340, 670);

  final motes = <DustMote>[];
  double _t = 0;

  @override
  Future<void> onLoad() async {
    for (var i = 0; i < count; i++) {
      motes.add(
        DustMote(
          Offset(
            area.left + _random.nextDouble() * area.width,
            area.top + _random.nextDouble() * area.height,
          ),
          Offset(
            1.2 + _random.nextDouble() * 3.2,
            -1.0 + _random.nextDouble() * 1.8,
          ),
          _random.nextDouble() * 2 * math.pi,
          0.14 + _random.nextDouble() * 0.2,
          _random.nextDouble() < 0.12 ? 2 : 1,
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
        math.sin(_t * 0.5 + m.phase) * 2.8,
        math.cos(_t * 0.37 + m.phase * 1.3) * 1.6,
      );
      var p = m.position + (m.drift + sway) * dt;
      // Wrap around, so the air never empties.
      if (p.dx > area.right) p = Offset(area.left, p.dy);
      if (p.dx < area.left) p = Offset(area.right, p.dy);
      if (p.dy > area.bottom) p = Offset(p.dx, area.top);
      if (p.dy < area.top) p = Offset(p.dx, area.bottom);
      m.position = p;
    }
  }

  /// [m]'s brightness right now, 0 to 1.
  double brightnessOf(DustMote m) {
    final lit = game.beams.intensityAt(m.position);
    final twinkle = 0.8 + 0.2 * math.sin(_t * 1.7 + m.phase * 3);
    return (game.lighting.dustStrength * (m.base + lit * 1.6) * twinkle).clamp(
      0.0,
      1.0,
    );
  }

  @override
  void render(Canvas canvas) {
    final color = game.lighting.dust;
    final paint = Paint()
      ..blendMode = BlendMode.screen
      ..isAntiAlias = false;
    for (final m in motes) {
      final a = brightnessOf(m);
      if (a < 0.02) continue;
      paint.color = color.withValues(alpha: a / m.size);
      // Snap to the coarse pixel grid, so each speck is one crisp coarse
      // pixel (or two across), as before the art went fine.
      const c = TerrariumArt.coarse;
      canvas.drawRect(
        Rect.fromLTWH(
          (m.position.dx / c).floorToDouble() * c,
          (m.position.dy / c).floorToDouble() * c,
          m.size * c,
          m.size * c,
        ),
        paint,
      );
    }
  }
}
