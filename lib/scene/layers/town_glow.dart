import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// A soft glow around each lit window in the town, flickering gently like
/// lamplight. Faint at sunset; the town lights up at night.
class TownGlow extends Component with HasGameReference<TerrariumGame> {
  TownGlow({int seed = 11}) : super(priority: Depth.townGlow) {
    final random = math.Random(seed);
    _flicker = [
      for (final _ in TerrariumArt.townWindows)
        (
          random.nextDouble() * 2 * math.pi,
          0.4 + random.nextDouble() * 0.9,
          1.3 + random.nextDouble() * 1.7,
        ),
    ];
  }

  static const radius = 4.0;

  late final List<(double, double, double)> _flicker;
  double _t = 0;

  @override
  void update(double dt) {
    if (!game.reduceMotion) _t += dt;
  }

  @override
  void render(Canvas canvas) {
    final strength = game.lighting.townGlowStrength;
    if (strength <= 0) return;
    final paint = Paint()..blendMode = BlendMode.screen;
    for (var i = 0; i < TerrariumArt.townWindows.length; i++) {
      final at = TerrariumArt.townWindows[i];
      final (phase, slow, fast) = _flicker[i];
      final flicker =
          0.78 +
          0.14 * math.sin(_t * slow + phase) +
          0.08 * math.sin(_t * fast * 2.3 + phase * 2);
      final color = Palette.glow3.withValues(
        alpha: (0.55 * strength * flicker).clamp(0.0, 1.0),
      );
      paint.shader = Gradient.radial(at, radius, [
        color,
        color.withValues(alpha: 0),
      ]);
      canvas.drawCircle(at, radius, paint);
    }
  }
}
