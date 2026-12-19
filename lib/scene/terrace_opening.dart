import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/moss_bed.dart';
import 'depth.dart';

/// A terrace opening (`TerrariumGame.openTerrace`): each of its [plots]
/// lights up in turn, left to right, [stagger] apart, as a soil patch's
/// oval in cream with a gold rim swelling out of it and fading, on whole
/// coarse pixels over the ground (`Depth.guide`), so it's plain where
/// there's new room. It goes once the last has faded.
class TerraceOpening extends Component {
  TerraceOpening(List<Plot> plots)
    : plots = [...plots]..sort((a, b) => a.foot.dx.compareTo(b.foot.dx)),
      super(priority: Depth.guide);

  /// The terrace's plots, left to right.
  final List<Plot> plots;

  /// Seconds between one plot lighting and the next.
  static const stagger = 0.12;

  /// Seconds each plot glows for.
  static const life = 1.6;

  /// A plot's soil patch, in art pixels, and its foot within it.
  static const patch = ui.Size(52, 14);
  static const patchFoot = ui.Offset(26, 6);

  /// How far, in coarse pixels, the gold rim swells out as it fades.
  static const swell = 2;

  double _time = 0;

  /// Seconds it lasts in all.
  double get length => stagger * math.max(0, plots.length - 1) + life;

  /// How far through its glow the plot [i] is (0 to 1), or null if it
  /// hasn't started or is done.
  double? shareOf(int i) {
    final t = (_time - stagger * i) / life;
    return t < 0 || t > 1 ? null : t;
  }

  @override
  void update(double dt) {
    _time += dt;
    if (_time > length) removeFromParent();
  }

  /// The coarse pixels inside an oval [w] by [h] coarse pixels, and its
  /// rim just outside them, from its top-left.
  static (List<ui.Offset>, List<ui.Offset>) ovalOf(int w, int h) {
    bool inside(int x, int y) {
      if (x < 0 || y < 0 || x >= w || y >= h) return false;
      final dx = (x + 0.5 - w / 2) / (w / 2), dy = (y + 0.5 - h / 2) / (h / 2);
      return dx * dx + dy * dy <= 1;
    }

    final fill = <ui.Offset>[], rim = <ui.Offset>[];
    for (var y = -1; y <= h; y++) {
      for (var x = -1; x <= w; x++) {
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
    return (fill, rim);
  }

  static const _c = TerrariumArt.coarse;
  static final _w = (patch.width / _c).round(),
      _h = (patch.height / _c).round();
  static final _oval = ovalOf(_w, _h);
  static final _swells = [
    for (var k = 1; k <= swell; k++) ovalOf(_w + 2 * k, _h + 2 * k).$2,
  ];

  @override
  void render(ui.Canvas canvas) {
    final (fill, rim) = _oval;
    final paint = ui.Paint()..isAntiAlias = false;
    void dots(ui.Offset at, List<ui.Offset> pixels, ui.Color color) {
      paint.color = color;
      const c = _c * 1.0;
      for (final p in pixels) {
        canvas.drawRect(
          ui.Rect.fromLTWH(at.dx + p.dx * c, at.dy + p.dy * c, c, c),
          paint,
        );
      }
    }

    for (final (i, plot) in plots.indexed) {
      final t = shareOf(i);
      if (t == null) continue;
      final f = plot.foot - patchFoot;
      final at = ui.Offset(
        TerrariumArt.snapCoarse(f.dx),
        TerrariumArt.snapCoarse(f.dy),
      );
      // Up fast, down slow.
      final glow = t < 0.15 ? t / 0.15 : 1 - (t - 0.15) / 0.85;
      dots(at, fill, Palette.cream2.withValues(alpha: 0.5 * glow));
      dots(at, rim, Palette.cream3.withValues(alpha: glow));
      // The gold rim swelling out a coarse pixel at a time.
      final k = (t * (swell + 1)).floor().clamp(0, swell);
      if (k > 0) {
        final out = ui.Offset(-_c * k * 1.0, -_c * k * 1.0);
        dots(at + out, _swells[k - 1], Palette.glow3.withValues(alpha: glow));
      }
    }
  }
}
