import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/ball.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// Where an aimed throw will land (`TerrariumGame.ballAimSpot`), while a
/// finger holding the ball has pulled back off it: a row of cream dots from the
/// ball's middle ([Ball.middle]) out to a small cream cross on the moss at the spot, each with a
/// dark pixel under it so it shows on any ground. The cross moves out as
/// the throw charges; nothing else moves. On whole coarse pixels, over
/// the ground band, under the light.
class BallAimMarker extends Component with HasGameReference<TerrariumGame> {
  BallAimMarker() : super(priority: Depth.guide - 2);

  /// How far apart the dots are, how far from the ball they start and
  /// short of the spot they end, in art pixels.
  static const every = 8.0, from = 12.0, short = 8.0;

  /// The dots' middles just now, from the ball out (none while it isn't
  /// aimed).
  List<ui.Offset> get dots {
    final ball = game.ball, spot = game.ballAimSpot;
    if (ball == null || spot == null) return const [];
    // Out of the ball's own middle, not the moss under it.
    final way = spot - ball.middle, length = way.distance;
    if (length == 0) return const [];
    final step = way / length;
    return [
      for (var d = from; d <= length - short; d += every)
        ball.middle + step * d,
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    final spot = game.ballAimSpot;
    if (spot == null) return;
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    void cell(double x, double y, ui.Color color) {
      paint.color = color;
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(x),
          TerrariumArt.snapCoarse(y),
          c,
          c,
        ),
        paint,
      );
    }

    final shade = Palette.ink0.withValues(alpha: 0.45);
    for (final d in dots) {
      cell(d.dx, d.dy + c, shade);
      cell(d.dx, d.dy, Palette.cream3);
    }
    // The cross on the spot: its shadow first, a pixel down.
    const arms = [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)];
    for (final (x, y) in arms) {
      cell(spot.dx + x * c, spot.dy + (y + 1) * c, shade);
    }
    for (final (x, y) in arms) {
      cell(spot.dx + x * c, spot.dy + y * c, Palette.cream3);
    }
  }
}
