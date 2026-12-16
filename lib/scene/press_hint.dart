import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/palette.dart';

/// A finger pressing on an egg that wants warming, to show a new player
/// to hold it (`TerrariumGame.showsPressHint`: an egg's first warming,
/// before any bug in the jar has been warmed or hatched). Drawn by its
/// [WarmRing] at fine pixels: a hand seen from its back, pointing down,
/// the index finger straight with a pink nail, the other fingers curled
/// into two knuckles, the thumb tucked along it, a coral cuff ([pixels]).
/// It hovers, presses its tip onto the shell, holds ([pressAt], which
/// brightens the ring's faint track) and lifts, every [cycle] seconds.
/// With Reduce Motion it rests pressed down.
abstract final class PressHint {
  /// The hand, a row a string: `o` its outline, `c` its lit skin, `C` a
  /// step down, `k` its shade, `K` the knuckles' creases, `n` the nail,
  /// `N` its shine, `r` the cuff, `R` its shade, `.` clear. The tip is the
  /// bottom row's middle ([tip]).
  static const pixels = [
    '....oooooooooo....',
    '....oNNNNNNNNo....',
    '....orrrrrrrRo....',
    '....oRRRRRRRRo....',
    '...oooooooooooo...',
    '..oCcccccccccCko..',
    '.oCcccccccccccCko.',
    '.oCccccccccccCCko.',
    '.oCcccccccccCCCko.',
    '.ocCcocccoKKKKKko.',
    '.okCcocccocccCCko.',
    '..oCkocccoKKKKko..',
    '...okocccoccCko...',
    '....oocCcoooooo...',
    '.....ocCco........',
    '.....ocCco........',
    '.....ocCco........',
    '.....onNno........',
    '.....onnno........',
    '......ooo.........',
  ];

  static const colors = {
    'o': Palette.ink0,
    'c': Palette.cream3,
    'C': Palette.cream2,
    'k': Palette.cream1,
    'K': Palette.cream0,
    'n': Palette.blush1,
    'N': Palette.blush2,
    'r': Palette.coral1,
    'R': Palette.coral0,
  };

  /// Its fingertip: the column and row (from its top-left) that touches
  /// the shell.
  static const tip = (7, 19);

  /// Seconds a press takes: hovering, coming down, holding, lifting.
  static const cycle = 2.4;
  static const downAt = 0.5, downFor = 0.25, holdFor = 1.0, upFor = 0.3;

  /// How far above the shell its tip hovers, in art pixels.
  static const hover = 5.0;

  /// How far down it is at [t] seconds into its cycles, 0 (hovering) to 1
  /// (pressed on the shell); 1 with Reduce Motion ([calm]).
  static double pressAt(double t, {bool calm = false}) {
    if (calm) return 1;
    final k = t % cycle;
    if (k < downAt) return 0;
    if (k < downAt + downFor) return _ease((k - downAt) / downFor);
    if (k < downAt + downFor + holdFor) return 1;
    final up = k - downAt - downFor - holdFor;
    if (up < upFor) return 1 - _ease(up / upFor);
    return 0;
  }

  static double _ease(double k) => k * k * (3 - 2 * k);

  /// Draws it with its tip [press] of the way from [hover] above [shell]
  /// down onto it, on whole art pixels.
  static void render(ui.Canvas canvas, ui.Offset shell, double press) {
    final lift = (hover * (1 - press)).roundToDouble();
    final left = shell.dx.roundToDouble() - tip.$1;
    final top = shell.dy.roundToDouble() - lift - tip.$2;
    final paint = ui.Paint()..isAntiAlias = false;
    for (var y = 0; y < pixels.length; y++) {
      final row = pixels[y];
      for (var x = 0; x < row.length; x++) {
        final color = colors[row[x]];
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(ui.Rect.fromLTWH(left + x, top + y, 1, 1), paint);
      }
    }
  }

  /// The hint's ring: how bright its faint track is at [t], breathing
  /// softly, and brighter as the finger presses ([press]); steady with
  /// Reduce Motion ([calm]).
  static double trackAlpha(double t, double press, {bool calm = false}) {
    final breath = calm ? 0.5 : 0.5 + 0.5 * math.sin(t * math.pi * 2 / 2.0);
    return 0.55 + 0.2 * breath + 0.25 * press;
  }
}
