import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../art/palette.dart';

/// Turns painted images into palette index images for the light shader:
/// each opaque pixel's red is its color's index in [Palette.all] (the light
/// ramps' column), and clear pixels stay clear. Done once as an image loads,
/// so the shader reads a pixel's ramp straight away instead of searching
/// the palette for its color, and the art on disk stays viewable.
abstract final class PaletteIndex {
  static final Map<int, int> _index = {
    for (var i = 0; i < Palette.all.length; i++)
      Palette.all[i].toARGB32() & 0xFFFFFF: i,
  };

  /// [rgba]'s pixels as indices (red), opaque or clear. A color off the
  /// palette takes the nearest palette color (the pipeline checks there
  /// are none). A pixel under half opaque is clear: the art is all opaque
  /// or clear, but sheets stitched on the Mac (Impeller's SDF renderer)
  /// come back with faint slivers along sprites' edges, which taken as
  /// opaque would be drawn as solid dark specks.
  static Uint8List indices(Uint8List rgba) {
    final out = Uint8List(rgba.length);
    for (var i = 0; i < rgba.length; i += 4) {
      if (rgba[i + 3] < 128) continue;
      final rgb = (rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2];
      out[i] = _index[rgb] ?? nearest(rgba[i], rgba[i + 1], rgba[i + 2]);
      out[i + 3] = 255;
    }
    return out;
  }

  /// The palette color nearest r, g, b.
  static int nearest(int r, int g, int b) {
    var best = 0, bestD = 1 << 30;
    for (var i = 0; i < Palette.all.length; i++) {
      final c = Palette.all[i].toARGB32();
      final dr = ((c >> 16) & 0xFF) - r;
      final dg = ((c >> 8) & 0xFF) - g;
      final db = (c & 0xFF) - b;
      final d = dr * dr + dg * dg + db * db;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  /// [image] as a palette index image.
  static Future<ui.Image> of(ui.Image image) async {
    final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
    return fromPixels(indices(rgba), image.width, image.height);
  }

  /// An image from raw RGBA [pixels].
  static Future<ui.Image> fromPixels(Uint8List pixels, int width, int height) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }
}
