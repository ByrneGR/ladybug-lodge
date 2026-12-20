import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';

/// Confetti raining down over the whole planter, for the raked pile
/// dropped into the balloon's basket (`docs/balloon-basket-plan.md`):
/// [count] pieces let go from above the top of the view one after
/// another over [spread] seconds, each falling at its own pace, fluttering
/// side to side and turning (wide, then edge on), fading out over its last
/// [fadeFor] seconds. Palette colors on whole coarse pixels, unlit, over
/// the ground band. Gone once the last is.
class CelebrationRain extends Component {
  CelebrationRain({int seed = 0, ui.Rect area = TerrariumArt.core})
    : super(priority: Depth.guide + 4) {
    final r = math.Random(seed);
    for (var i = 0; i < count; i++) {
      _pieces.add(
        _Piece(
          x: area.left + r.nextDouble() * area.width,
          y: area.top - 10 - r.nextDouble() * 50,
          fall: fallSlow + r.nextDouble() * (fallFast - fallSlow),
          delay: r.nextDouble() * spread,
          life: lifeLeast + r.nextDouble() * (lifeMost - lifeLeast),
          phase: r.nextDouble() * 2 * math.pi,
          color: colors[i % colors.length],
        ),
      );
    }
  }

  /// How many fall, over how long they're let go, how fast they fall
  /// (art pixels a second) and how long each lasts.
  static const count = 120, spread = 1.1;
  static const fallSlow = 70.0, fallFast = 130.0;
  static const lifeLeast = 3.0, lifeMost = 4.2, fadeFor = 0.6;

  /// How far it flutters either way, and how fast.
  static const flutter = 6.0, flutterRate = 5.0;

  static const colors = [
    Palette.coral1,
    Palette.bark15,
    Palette.cream3,
    Palette.lacquer3,
    Palette.blush1,
    Palette.glow3,
    Palette.dusk2,
  ];

  final _pieces = <_Piece>[];
  double _t = 0;

  /// How many are falling now.
  int get falling => _pieces.where((p) => _alive(p)).length;

  bool _alive(_Piece p) {
    final s = _t - p.delay;
    return s >= 0 && s < p.life;
  }

  @override
  void update(double dt) {
    _t += dt;
    if (_pieces.every((p) => _t - p.delay >= p.life)) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    for (final p in _pieces) {
      final s = _t - p.delay;
      if (s < 0 || s >= p.life) continue;
      final x = p.x + flutter * math.sin(s * flutterRate + p.phase);
      final y = p.y + p.fall * s;
      final wide = math.sin(s * flutterRate * 1.6 + p.phase) >= 0;
      paint.color = p.color.withValues(
        alpha: ((p.life - s) / fadeFor).clamp(0.0, 1.0),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(x),
          TerrariumArt.snapCoarse(y),
          wide ? 2 * c : c,
          wide ? c : 2 * c,
        ),
        paint,
      );
    }
  }
}

class _Piece {
  _Piece({
    required this.x,
    required this.y,
    required this.fall,
    required this.delay,
    required this.life,
    required this.phase,
    required this.color,
  });

  final double x, y, fall, delay, life, phase;
  final ui.Color color;
}
