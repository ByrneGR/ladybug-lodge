import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';

/// A little icon drawn in code, row by row, and what color each letter is
/// (`.` clear).
typedef PixelGlyphArt = ({List<String> pixels, Map<String, Color> colors});

/// A [PixelGlyphArt] drawn crisp, about [height] logical pixels tall: each
/// of its pixels a whole number of physical ones. The bug card's icons.
class PixelGlyph extends StatelessWidget {
  const PixelGlyph(
    this.art, {
    required this.height,
    this.faded = false,
    super.key,
  });
  final PixelGlyphArt art;
  final double height;

  /// Drawn faint (a stage not reached yet).
  final bool faded;

  /// Happy: a smiling face.
  static const PixelGlyphArt smile = (
    pixels: [
      '..ooooo..',
      '.oyyyyyo.',
      'oyyoyoyyo',
      'oyyoyoyyo',
      'oyyyyyyyo',
      'oyoyyyoyo',
      'oyyoooyyo',
      '.oyyyyyo.',
      '..ooooo..',
    ],
    colors: {'o': Palette.wood1, 'y': Palette.glow3},
  );

  /// Friends: a heart.
  static const PixelGlyphArt heart = (
    pixels: [
      '.oo...oo.',
      'orro.orro',
      'orwrorrro',
      'orrrrrrro',
      'orrrrrrro',
      '.orrrrro.',
      '..orrro..',
      '...oro...',
      '....o....',
    ],
    colors: {'o': Palette.wood1, 'r': Palette.rose8, 'w': Palette.cream3},
  );

  /// Cozy: a sleepy moon.
  static const PixelGlyphArt moon = (
    pixels: [
      '...ooo...',
      '..omo....',
      '.ommo....',
      'ommmo....',
      'ommmo...o',
      'ommmmoomo',
      '.ommmmmo.',
      '..ommmo..',
      '...ooo...',
    ],
    colors: {'o': Palette.wood1, 'm': Palette.dusk2},
  );

  /// Its belly: a leaf.
  static const PixelGlyphArt leaf = (
    pixels: [
      '.....oooo',
      '...oolggo',
      '..olggvgo',
      '.olggvggo',
      '.olgvggo.',
      '.ogvggo..',
      '.ovggo...',
      'ovooo....',
      'o........',
    ],
    colors: {
      'o': Palette.wood1,
      'g': Palette.fern3,
      'l': Palette.fern4,
      'v': Palette.fern1,
    },
  );

  /// Its meals, growing it up: a sprout.
  static const PixelGlyphArt sprout = (
    pixels: [
      '.oo...oo.',
      'olgo.olgo',
      'oggooggo.',
      '.ogogoo..',
      '..oogo...',
      '...ogo...',
      '..oogoo..',
      '.odddddo.',
      '..ooooo..',
    ],
    colors: {
      'o': Palette.wood1,
      'g': Palette.fern3,
      'l': Palette.fern4,
      'd': Palette.dirt2,
    },
  );

  /// A stage it's reached.
  static const PixelGlyphArt star = (
    pixels: [
      '....o....',
      '...oyo...',
      '...oyo...',
      'oooyyyooo',
      'oyyyyyyyo',
      '.oyyyyyo.',
      '.oyyyyyo.',
      'oyyoooyyo',
      'ooo...ooo',
    ],
    colors: {'o': Palette.wood1, 'y': Palette.glow3},
  );

  /// Dreaming, by its portrait.
  static const PixelGlyphArt zed = (
    pixels: ['zzzz', '..z.', '.z..', 'zzzz'],
    colors: {'z': Palette.cream3},
  );

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final rows = art.pixels.length;
    final pixel = math.max(1, (height / rows * ratio).round()) / ratio;
    return Opacity(
      opacity: faded ? 0.25 : 1,
      child: CustomPaint(
        size: Size(art.pixels.first.length * pixel, rows * pixel),
        painter: _GlyphPainter(art, pixel),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.art, this.pixel);
  final PixelGlyphArt art;
  final double pixel;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    for (final (y, row) in art.pixels.indexed) {
      for (var x = 0; x < row.length; x++) {
        final color = art.colors[row[x]];
        if (color == null) continue;
        canvas.drawRect(
          Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel),
          paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.art != art || old.pixel != pixel;
}
