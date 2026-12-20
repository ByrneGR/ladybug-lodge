import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The jar dimming round the bed while the view's zoomed in on it
/// (`TerrariumGame.focusShare`): a soft dark vignette, clear over the bed
/// and fading to [shade] at the screen's edges, over everything in the
/// scene (it's soft light, so smooth).
class FocusDim extends Component with HasGameReference<TerrariumGame> {
  FocusDim() : super(priority: Depth.focusDim);

  /// How dark the edges get, zoomed all the way in.
  static const shade = 0.6;

  /// Its color: the palette's darkest ink, so the dim isn't a gray cast.
  static const color = Palette.ink0;

  /// How far the clear middle reaches, and where it's darkest, as shares
  /// of the distance from the bed to the screen's far corner.
  static const clear = 0.16, dark = 0.7;

  @override
  void render(ui.Canvas canvas) {
    final k = game.focusShare, f = game.fit, b = game.bed;
    if (k <= 0 || f == null || b == null) return;
    final v = f.visible;
    final middle = b.topLeft + TerrariumGame.focusMiddle(b.kind);
    final reach = [
      v.topLeft,
      v.topRight,
      v.bottomLeft,
      v.bottomRight,
    ].map((c) => (c - middle).distance).reduce((a, b) => a > b ? a : b);
    canvas.drawRect(
      v,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          middle,
          reach,
          [
            color.withValues(alpha: 0),
            color.withValues(alpha: 0),
            color.withValues(alpha: shade * k),
          ],
          const [0, clear, dark],
        ),
    );
  }
}
