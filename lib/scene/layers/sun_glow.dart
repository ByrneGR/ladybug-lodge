import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// The light in the air: a warm wash from the upper left that breathes
/// slowly, shade toward the room's edges and, at night, a cool wash over the
/// room (not its window's view) and a lamp's warm glow
/// spilling in from the side ([Lighting.lampStrength]).
class SunGlow extends Component with HasGameReference<TerrariumGame> {
  SunGlow() : super(priority: Depth.sunGlow);

  /// Where the warm light comes from, in art pixels.
  static const source = Offset(-20, 48);
  static const reach = 480.0;

  /// Where the shade is lightest (the jar's middle).
  static const shadeCenter = Offset(184, 300);

  static const _white = Color(0xFFFFFFFF);

  double _t = 0;

  @override
  void update(double dt) {
    if (!game.reduceMotion) _t += dt;
  }

  @override
  void render(Canvas canvas) {
    final l = game.lighting;
    final room = TerrariumArt.roomRect;

    if (l.washStrength > 0) {
      canvas
        ..save()
        ..clipRect(TerrariumArt.view, clipOp: ClipOp.difference)
        ..drawRect(
          room,
          Paint()
            ..blendMode = BlendMode.multiply
            ..color = l.washed,
        )
        ..restore();
    }

    final shade = Color.lerp(_white, l.shade, l.shadeStrength)!;
    canvas.drawRect(
      room,
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = Gradient.radial(
          shadeCenter,
          room.height * 0.5,
          [_white, _white, Color.lerp(_white, shade, 0.6)!, shade],
          [0, 0.42, 0.7, 1],
        ),
    );

    final breathe = 1 + 0.06 * math.sin(_t * 2 * math.pi / 9);
    final strength = (l.glowStrength * breathe).clamp(0.0, 1.0);
    canvas.drawRect(
      room,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = Gradient.radial(
          source,
          reach,
          [
            l.glow.withValues(alpha: strength),
            l.glow.withValues(alpha: strength * 0.4),
            l.glow.withValues(alpha: strength * 0.1),
            l.glow.withValues(alpha: 0),
          ],
          [0, 0.35, 0.7, 1],
        ),
    );

    if (l.lampStrength <= 0) return;
    final lamp = (l.lampStrength * breathe).clamp(0.0, 1.0);
    canvas.drawRect(
      room,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = Gradient.radial(
          l.lampAt,
          l.lampReach,
          [
            l.lamp.withValues(alpha: lamp),
            l.lamp.withValues(alpha: lamp * 0.45),
            l.lamp.withValues(alpha: lamp * 0.12),
            l.lamp.withValues(alpha: 0),
          ],
          [0, 0.3, 0.65, 1],
        ),
    );
  }
}
