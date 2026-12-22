import 'package:flutter/widgets.dart';

import '../art/palette.dart';
import '../scene/press_hint.dart';
import '../scene/warm_ring.dart' show RingPixels;

/// A demo's guiding finger: a computer's pointing hand ([pixels], in the
/// hints' hand's colors, [PressHint.colors]), pointing up from below, so
/// what it pulls shows above it. Its tip is on [tip];
/// off the glass it hangs a little lower, and touching it ([press] 1) a
/// ring glows round its tip. Drawn crisp, each of its pixels [cell]
/// logical pixels.
class DemoFingerPainter extends CustomPainter {
  const DemoFingerPainter({
    required this.tip,
    required this.press,
    required this.cell,
    required this.devicePixelRatio,
  });

  final Offset tip;
  final double press;
  final double cell;
  final double devicePixelRatio;

  /// The hand, a row a string, as [PressHint.pixels]: the index finger
  /// up at the left, the others curled in steps beside it and the thumb
  /// out low on the other side, so it reads as a cursor pointing.
  static const pixels = [
    '.....oo..........',
    '....onNo.........',
    '....onno.........',
    '....occo.........',
    '....occo.........',
    '....occo.........',
    '....occooo.......',
    '....occoccooo....',
    '....occoccoccoo..',
    '.oo.occoccoccoco.',
    'occoocccccccccco.',
    'occcocccccccccko.',
    '.occcccccccccCko.',
    '..occccccccccCko.',
    '..occcccccccCCko.',
    '...occcccccCCko..',
    '...occcccccCCko..',
    '....occccccCko...',
    '....oooooooooo...',
    '....orrrrrrrRo...',
    '....oRRRRRRRRo...',
    '....oooooooooo...',
  ];

  /// The column of its fingertip, in its top row.
  static const tipColumn = 5;

  /// How far below the glass's touch it hangs, and its ring's reach, in
  /// its own pixels.
  static const hover = 4, ring = 6;

  double _snap(double v) =>
      (v * devicePixelRatio).roundToDouble() / devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final at = Offset(_snap(tip.dx), _snap(tip.dy));
    final paint = Paint()..isAntiAlias = false;
    void dot(double x, double y, Color color) => canvas.drawRect(
      Rect.fromLTWH(at.dx + x * cell, at.dy + y * cell, cell, cell),
      paint..color = color,
    );
    if (press > 0) {
      for (final b in RingPixels.of(ring, ring, 1).band) {
        dot(b.at.dx, b.at.dy, Palette.cream3.withValues(alpha: 0.9 * press));
      }
    }
    final drop = (hover * (1 - press)).roundToDouble();
    for (final (y, row) in pixels.indexed) {
      for (var x = 0; x < row.length; x++) {
        final color = PressHint.colors[row[x]];
        if (color == null) continue;
        dot((x - tipColumn).toDouble(), y + drop, color);
      }
    }
  }

  @override
  bool shouldRepaint(DemoFingerPainter old) =>
      old.tip != tip || old.press != press || old.cell != cell;
}
