import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'art/palette.dart';

/// Two big leaves closing over the jar like hands over your eyes while a
/// bug hides (hide and seek's count, `HideAndSeek.eyesCovered`): one from
/// each side, crossing in the middle over a dark backdrop, drawn crisp on
/// a coarse grid of whole logical pixels in the `fern` greens. [close] is
/// how far shut they are, 0 (off either side) to 1 (crossed).
class LeafHandsPainter extends CustomPainter {
  LeafHandsPainter(this.close);

  final double close;

  /// How many cells across the screen.
  static const across = 44;

  /// How dark the backdrop gets once they're shut.
  static const backdrop = 0.9;

  /// Each leaf when shut, in shares of the screen: its base, its tip and
  /// its widest half-width (of the screen's width), and how far aside it
  /// slides when open (of the width, outward).
  static const leaves = [
    (base: Offset(-0.15, 1.02), tip: Offset(0.9, 0.04), half: 0.4, side: -1.0),
    (base: Offset(1.15, 0.98), tip: Offset(0.1, -0.02), half: 0.4, side: 1.0),
  ];
  static const slide = 1.1;

  /// Its colors: body, its sunlit half, the midrib and veins, the outline.
  static const shade = Palette.fern1,
      body = Palette.fern2,
      lit = Palette.fern3,
      rib = Palette.fern4,
      outline = Palette.fern0;

  /// What's drawn at [cell] (its middle, in shares of the screen's width
  /// and height) with the leaves [close]d, given the screen's [aspect]
  /// (height over width): a color or null.
  static Color? colorAt(Offset cell, double close, double aspect) {
    Color? top;
    for (final l in leaves) {
      final shift = Offset(l.side * slide * (1 - close), 0);
      final c = _leafAt(cell - shift, l.base, l.tip, l.half, aspect);
      if (c != null) top = c;
    }
    return top;
  }

  /// One leaf's color at [p], or null: a lens from [base] to [tip],
  /// [half] wide at its widest, outlined, lit on one side of its midrib,
  /// with veins sweeping toward its tip.
  static Color? _leafAt(
    Offset p,
    Offset base,
    Offset tip,
    double half,
    double aspect,
  ) {
    // Work in widths, so it's round on a tall screen.
    Offset w(Offset o) => Offset(o.dx, o.dy * aspect);
    final a = w(base), b = w(tip), q = w(p);
    final axis = b - a;
    final length = axis.distance;
    final ux = axis.dx / length, uy = axis.dy / length;
    final d = q - a;
    final u = (d.dx * ux + d.dy * uy) / length;
    final v = -d.dx * uy + d.dy * ux;
    if (u <= 0 || u >= 1) return null;
    final width = half * math.pow(math.sin(math.pi * u), 0.75);
    final edge = width - v.abs();
    if (edge < 0) return null;
    final cell = 1 / across;
    if (edge < cell * 1.1) return outline;
    if (v.abs() < cell * 0.9) return rib;
    // veins: lines from the midrib sweeping out toward the tip
    final t = u * 7 - v.abs() / half * 1.6;
    if ((t - t.floorToDouble()) < 0.11 && v.abs() < width * 0.8) return rib;
    return v < 0 ? lit : (edge < width * 0.25 ? shade : body);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (close <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Palette.wood0.withValues(
          alpha: backdrop * close.clamp(0.0, 1.0),
        ),
    );
    final px = (size.width / across).ceilToDouble();
    final cols = (size.width / px).ceil(), rows = (size.height / px).ceil();
    final aspect = size.height / size.width;
    final byColor = <Color, List<Rect>>{};
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final c = colorAt(
          Offset((x + 0.5) * px / size.width, (y + 0.5) * px / size.height),
          close,
          aspect,
        );
        if (c != null) {
          (byColor[c] ??= []).add(Rect.fromLTWH(x * px, y * px, px, px));
        }
      }
    }
    final paint = Paint()..isAntiAlias = false;
    for (final MapEntry(key: color, value: rects) in byColor.entries) {
      paint.color = color;
      final path = ui.Path();
      for (final r in rects) {
        path.addRect(r);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(LeafHandsPainter old) => old.close != close;
}

/// The leaves over the jar while a bug hides, closing and opening over
/// [time] (at once with Reduce Motion), and [child] (the count) over them
/// once they're mostly shut.
class LeafHands extends StatelessWidget {
  const LeafHands({super.key, required this.covered, required this.child});

  final bool covered;
  final Widget child;

  static const time = Duration(milliseconds: 380);

  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    return IgnorePointer(
      ignoring: !covered,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: covered ? 1 : 0),
        duration: still ? Duration.zero : time,
        curve: covered ? Curves.easeOutBack : Curves.easeIn,
        builder: (context, close, child) => CustomPaint(
          // past 1 as they clap shut, so they slide a little past and back
          painter: LeafHandsPainter(close),
          child: Opacity(
            opacity: ((close - 0.6) / 0.4).clamp(0.0, 1.0),
            child: child,
          ),
        ),
        child: SizedBox.expand(child: child),
      ),
    );
  }
}
