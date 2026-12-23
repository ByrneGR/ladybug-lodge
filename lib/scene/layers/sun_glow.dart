import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../lighting.dart';
import '../terrarium_game.dart';

/// The light in the air: a warm wash from the upper left that breathes
/// slowly, shade toward the room's edges and, at night, the room's two
/// colored bulbs (`RoomBulbs`) over the room, not its window's view.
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

    final bulbs = l.bulbStrength > 0;
    if (bulbs) {
      canvas
        ..save()
        ..clipRect(TerrariumArt.view, clipOp: ClipOp.difference)
        ..drawRect(
          room,
          Paint()
            ..blendMode = BlendMode.multiply
            ..shader = Gradient.linear(
              Lighting.bulbAt,
              Lighting.bulb2At,
              [l.wash, l.wash2],
              [0.15, 0.85],
            ),
        )
        // The bulbs' hue over the painting's own light and dark: a colored
        // light multiplied onto green only muddies it.
        ..drawRect(
          room,
          Paint()
            ..blendMode = BlendMode.color
            ..shader = Gradient.linear(
              Lighting.bulbAt,
              Lighting.bulb2At,
              [
                l.bulb.withValues(alpha: l.bulbHue),
                l.bulb2.withValues(alpha: l.bulbHue),
              ],
              [0.15, 0.85],
            ),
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

    if (!bulbs) return;
    // Bulbs hold steady: no breathing.
    canvas
      ..save()
      ..clipRect(TerrariumArt.view, clipOp: ClipOp.difference);
    for (final (at, color) in [
      (Lighting.bulbAt, l.bulb),
      (Lighting.bulb2At, l.bulb2),
    ]) {
      final a = l.bulbStrength;
      canvas.drawRect(
        room,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = Gradient.radial(
            at,
            Lighting.bulbReach,
            [
              color.withValues(alpha: a),
              color.withValues(alpha: a * 0.6),
              color.withValues(alpha: a * 0.2),
              color.withValues(alpha: 0),
            ],
            [0, 0.3, 0.65, 1],
          ),
      );
    }
    canvas.restore();
  }
}
