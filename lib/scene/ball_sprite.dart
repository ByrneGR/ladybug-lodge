import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/ball.dart';
import 'depth.dart';

/// The ball ([Ball]) on the moss: a little red ball with a cream band that
/// turns as it rolls ([framesOf], by how far it's rolled), and its shadow
/// on the moss under it, shrinking as it hops up. Pixel art on whole coarse
/// pixels in palette colors, sorted by the row it lies on.
class BallSprite extends PositionComponent {
  BallSprite(this.ball);

  final Ball ball;

  /// Its frames, a row a string: `o` outline, `r` red, `R` its shade, `c`
  /// the band, `h` a glint. Each turns the band a little further.
  static const frames = [
    [' oooo ', 'ohrrro', 'occcco', 'orrrRo', 'orrRRo', ' oooo '],
    [' oooo ', 'ohcrro', 'orccro', 'orrcco', 'orrRRo', ' oooo '],
    [' oooo ', 'ohrcro', 'orrcro', 'orrcRo', 'orrcRo', ' oooo '],
    [' oooo ', 'ohrrco', 'orrcco', 'orccRo', 'occRRo', ' oooo '],
  ];

  static const colors = {
    'o': Palette.ink0,
    'r': Palette.shell3,
    'R': Palette.shell1,
    'c': Palette.cream3,
    'h': Palette.cream3,
  };

  static const cols = 6, rows = 6;

  /// Its pixels: coarse ones ([TerrariumArt.coarse]).
  static const double px = TerrariumArt.coarse * 1.0;

  /// How far it rolls a frame of its spin.
  static const spinEvery = 3.0;

  /// Its frame for how far it's [rolled].
  static List<String> frameOf(double rolled) =>
      frames[(rolled / spinEvery).floor() % frames.length];

  @override
  void update(double dt) {
    position = Vector2(
      TerrariumArt.snapCoarse(ball.at.dx - cols * px / 2),
      TerrariumArt.snapCoarse(ball.at.dy - rows * px + px),
    );
    priority = Depth.of(ball.at.dy);
  }

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint()..isAntiAlias = false;
    // Its shadow on the moss, a coarse row under it, narrower as it hops.
    final shrink = (ball.height / 6).floor().clamp(0, 2);
    paint.color = Palette.ink0.withValues(alpha: 0.3);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        (1 + shrink / 2).floor() * px,
        (rows - 1) * px,
        (cols - 2 - shrink) * px,
        px,
      ),
      paint,
    );
    final up = TerrariumArt.snapCoarse(ball.height);
    final frame = frameOf(ball.rolled);
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final color = colors[frame[y][x]];
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(
          ui.Rect.fromLTWH(x * px, (y - 1) * px - up, px, px),
          paint,
        );
      }
    }
  }
}
