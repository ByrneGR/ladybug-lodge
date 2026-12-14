import 'dart:ui' as ui;

import '../art/terrarium_art.dart';
import 'seed_glow.dart';

/// A glowing oval lying flat on the ground, drawn as crisp coarse pixels
/// (as the planting guide's are) rather than a soft blur, so it reads on
/// the bright moss: the pixels inside it, and the rim of pixels just
/// outside them. [radius] is its half-width in art pixels; it's
/// [glowFlat] as deep.
class PixelOval {
  PixelOval._(this.fill, this.rim);

  /// The coarse pixels inside it and round its rim, from its middle, in
  /// coarse pixels.
  final List<ui.Offset> fill, rim;

  static final _made = <int, PixelOval>{};

  /// The oval [radius] art pixels wide each way (to the nearest coarse
  /// pixel), made once.
  factory PixelOval.of(double radius) {
    const c = TerrariumArt.coarse;
    final r = (radius / c).round().clamp(1, 64);
    return _made.putIfAbsent(r, () {
      final ry = r * glowFlat;
      bool inside(int x, int y) {
        final dx = (x + 0.5) / r, dy = (y + 0.5) / ry;
        return dx * dx + dy * dy <= 1;
      }

      final fill = <ui.Offset>[], rim = <ui.Offset>[];
      final h = ry.ceil() + 1;
      for (var y = -h - 1; y <= h; y++) {
        for (var x = -r - 1; x <= r; x++) {
          if (inside(x, y)) {
            fill.add(ui.Offset(x.toDouble(), y.toDouble()));
          } else if (inside(x - 1, y) ||
              inside(x + 1, y) ||
              inside(x, y - 1) ||
              inside(x, y + 1)) {
            rim.add(ui.Offset(x.toDouble(), y.toDouble()));
          }
        }
      }
      return PixelOval._(fill, rim);
    });
  }

  /// Draws it at [center] (snapped to the coarse grid): its inside in
  /// [fill] and its rim in [rim], either left out if null.
  void draw(
    ui.Canvas canvas,
    ui.Offset center, {
    ui.Color? fill,
    ui.Color? rim,
  }) {
    const c = TerrariumArt.coarse * 1.0;
    final x0 = TerrariumArt.snapCoarse(center.dx);
    final y0 = TerrariumArt.snapCoarse(center.dy);
    final paint = ui.Paint()..isAntiAlias = false;
    for (final (pixels, color) in [(this.fill, fill), (this.rim, rim)]) {
      if (color == null || color.a <= 0) continue;
      paint.color = color;
      for (final p in pixels) {
        canvas.drawRect(
          ui.Rect.fromLTWH(x0 + p.dx * c, y0 + p.dy * c, c, c),
          paint,
        );
      }
    }
  }
}
