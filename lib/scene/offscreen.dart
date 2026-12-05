import 'dart:ui' as ui;

/// Every image the scene renders off screen goes through [image], so the
/// stress test can count them (`docs/spike/baseline.md`): each is a render
/// pass of its own on the GPU, the scene's main cost as the jar fills.
abstract final class Offscreen {
  /// Images rendered since the app started.
  static int count = 0;

  /// [picture] rendered into a [width] × [height] image.
  static ui.Image image(ui.Picture picture, int width, int height) {
    count++;
    return picture.toImageSync(width, height);
  }
}
