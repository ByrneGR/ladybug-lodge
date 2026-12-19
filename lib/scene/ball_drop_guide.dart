import 'dart:ui' as ui;

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/ball.dart';
import '../world/moss_bed.dart';
import 'ball_sprite.dart';
import 'planting_guide.dart';

/// The bought ball as the planting guide places it: it lies loose on the
/// moss, so any plot nothing stands on will do (it hides nothing, and
/// nothing hides it for long: it's always rolling about).
class BallSpot implements Placeable {
  const BallSpot();

  @override
  String get id => 'ball';

  @override
  String get name => 'Ball';

  @override
  double get height => BallSprite.rows * BallSprite.px;

  @override
  ui.Size get size => const ui.Size(
    BallSprite.cols * BallSprite.px,
    BallSprite.rows * BallSprite.px,
  );

  @override
  ui.Offset get foot => ui.Offset(size.width / 2, size.height);

  /// None: [BallDropGuide] draws the ball itself.
  @override
  String get ghostSprite => '';

  /// A soil patch's, so its plots look like planting's.
  @override
  ui.Size get patchSize => const ui.Size(52, 14);

  @override
  ui.Offset get patchFoot => const ui.Offset(26, 6);
}

/// Where the bought ball can be dropped in (`TerrariumGame.startDroppingBall`):
/// every plot nothing stands on, as planting shows them; the [picked] one
/// has the ball hanging [Ball.dropHeight] over it, pale and glowing in
/// and out with the plots, and its shadow on the plot under it, so it's
/// plain where it'll fall. A tap there (or on the ball) lets it go.
class BallDropGuide extends PlantingGuide {
  BallDropGuide() : super(const BallSpot());

  /// How far round the hanging ball a tap still lets it go, art pixels.
  static const tapSlack = 10.0;

  @override
  Map<String, PlotLook> get looks {
    final taken = game.takenPlots;
    return {
      for (final p in game.map.bed.plots)
        p.id: taken.contains(p.id)
            ? PlotLook.taken
            : p.id == picked
            ? PlotLook.picked
            : PlotLook.open,
    };
  }

  /// Where the ball hangs over the plot called [plot], before it's let go.
  @override
  ui.Rect ghostRect(String plot) {
    final f = game.map.bed.footOf(plot);
    const w = BallSprite.cols * BallSprite.px;
    const h = BallSprite.rows * BallSprite.px;
    return ui.Rect.fromLTWH(
      f.dx - w / 2,
      f.dy - h - Ball.dropHeight,
      w,
      h,
    ).inflate(tapSlack);
  }

  @override
  void renderPick(ui.Canvas canvas, String plot) {
    const px = BallSprite.px;
    final f = game.map.bed.footOf(plot);
    final left = TerrariumArt.snapCoarse(f.dx - BallSprite.cols * px / 2);
    final top = TerrariumArt.snapCoarse(
      f.dy - BallSprite.rows * px - Ball.dropHeight,
    );
    final (:opacity, mix: _) = ghost;
    final paint = ui.Paint()..isAntiAlias = false;
    // A faint shadow on the plot where it'll land.
    paint.color = Palette.ink0.withValues(alpha: 0.25);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        left + 2 * px,
        TerrariumArt.snapCoarse(f.dy - px),
        (BallSprite.cols - 4) * px,
        px,
      ),
      paint,
    );
    final frame = BallSprite.frames.first;
    for (var y = 0; y < BallSprite.rows; y++) {
      for (var x = 0; x < BallSprite.cols; x++) {
        final color = BallSprite.colors[frame[y][x]];
        if (color == null) continue;
        paint.color = color.withValues(alpha: opacity);
        canvas.drawRect(
          ui.Rect.fromLTWH(left + x * px, top + y * px, px, px),
          paint,
        );
      }
    }
  }
}
