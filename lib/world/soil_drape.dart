import 'dart:ui' show Offset, Rect;

/// How a soil patch lies on the ground it's dug into, so it reads as earth
/// in the moss rather than a stamped oval laid on top:
///
/// - Its edge is ragged: about [raggedShare] of its edge pixels are left
///   out, as if the moss grew over them.
/// - Where the ground under its near edge faces the viewer (the slope of a
///   hill's front, read from the art's normal map), the dirt follows it:
///   its near half sinks a row lower (the foot's row drawn twice), and a
///   few crumbs tumble a row or two downhill.
///
/// The pattern comes from [seed] (the planting's square), so it stays the
/// same between visits. [pieces] are parts of the patch's cell and where
/// each is drawn, in the patch's own pixels; the patch draws them from its
/// lit cell, so they stay lit and on the palette.
class SoilDrape {
  const SoilDrape(this.pieces);

  /// The patch as drawn, unchanged: one piece of [width] by [height].
  factory SoilDrape.plain(int width, int height) {
    final all = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    return SoilDrape([(all, all)]);
  }

  /// The drape of a patch [width] by [height] whose pixels are [opaque]
  /// (row by row), its foot on row [footRow], on ground that faces the
  /// viewer by [facing] under each of its pixels (-1 facing up to 1 facing
  /// out; may be asked just past its edge). [step] is how many of its
  /// pixels it sinks, and crumbs fall, at a time: a coarse pixel
  /// (`TerrariumArt.coarse`), as the patch was drawn.
  factory SoilDrape.of({
    required int width,
    required int height,
    required List<bool> opaque,
    required int footRow,
    required double Function(int x, int y) facing,
    required int seed,
    int step = 1,
  }) {
    bool at(int x, int y) =>
        x >= 0 && y >= 0 && x < width && y < height && opaque[y * width + x];
    final keep = List<bool>.of(opaque);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!at(x, y)) continue;
        final edge =
            !at(x - 1, y) || !at(x + 1, y) || !at(x, y - 1) || !at(x, y + 1);
        if (edge && _chance(seed, x, y, 0) < raggedShare) {
          keep[y * width + x] = false;
        }
      }
    }
    final pieces = <(Rect, Rect)>[];
    void piece(int x, int fromY, int rows, int toY) {
      if (rows <= 0) return;
      pieces.add((
        Rect.fromLTWH(x.toDouble(), fromY.toDouble(), 1, rows.toDouble()),
        Rect.fromLTWH(x.toDouble(), toY.toDouble(), 1, rows.toDouble()),
      ));
    }

    for (var x = 0; x < width; x++) {
      int? rim;
      for (var y = height - 1; y >= 0 && rim == null; y--) {
        if (keep[y * width + x]) rim = y;
      }
      if (rim == null) continue;
      final slope = facing(x, rim + 1);
      final sinks = slope > slopeFrom && rim > footRow;
      // Runs of kept pixels, the rows below the foot a row lower if it
      // sinks, the foot's row drawn again to close the gap.
      var y = 0;
      while (y < height) {
        if (!keep[y * width + x]) {
          y++;
          continue;
        }
        var end = y;
        while (end < height && keep[end * width + x]) {
          end++;
        }
        if (!sinks || end <= footRow + 1) {
          piece(x, y, end - y, y);
        } else if (y > footRow) {
          piece(x, y, end - y, y + step);
        } else {
          piece(x, y, footRow + 1 - y, y);
          for (var k = 1; k < step; k++) {
            piece(x, footRow, 1, footRow + k);
          }
          piece(x, footRow, end - footRow, footRow + step);
        }
        y = end;
      }
      if (slope <= slopeFrom) continue;
      // Crumbs tumbling downhill: one just under the edge, and on a steep
      // slope another a row further, with a gap.
      final bottom = rim + (sinks ? step : 0);
      final tries = slope > steepFrom ? 2 : 1;
      for (var k = 1; k <= tries; k++) {
        // As many crumbs to a step of edge whatever the step.
        if (_chance(seed, x, k, 1) >= crumbShare / step) continue;
        final from = rim - (_chance(seed, x, k, 2) < 0.5 ? 0 : 1);
        if (from < 0 || !keep[from * width + x]) continue;
        piece(x, from, 1, bottom + (k == 1 ? 1 : 3) * step);
      }
    }
    return SoilDrape(pieces);
  }

  /// The share of its edge pixels left out.
  static const raggedShare = 0.3;

  /// How much the ground has to face the viewer for the dirt to sink and
  /// crumbs to fall, and for a second crumb.
  static const slopeFrom = 0.2, steepFrom = 0.35;

  /// The chance of each crumb.
  static const crumbShare = 0.4;

  final List<(Rect from, Rect to)> pieces;

  /// The pixels it draws, in the patch's own pixels.
  Iterable<Offset> get drawn sync* {
    for (final (_, to) in pieces) {
      for (var y = to.top; y < to.bottom; y++) {
        for (var x = to.left; x < to.right; x++) {
          yield Offset(x, y);
        }
      }
    }
  }

  /// A seed for a planting on the plot called [plot]: the same every visit.
  static int seedOf(String plot) {
    var h = 0x811c9dc5;
    for (final c in plot.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h;
  }

  /// A number in 0..1 for ([x], [y], [salt]) under [seed], the same each
  /// time.
  static double _chance(int seed, int x, int y, int salt) {
    var h = (seed ^ (x * 0x27d4eb2d) ^ (y * 0x165667b1) ^ (salt * 0x9e3779b1));
    h &= 0xffffffff;
    h = ((h ^ (h >> 15)) * 0x2c1b3c6d) & 0xffffffff;
    h = ((h ^ (h >> 12)) * 0x297a2d39) & 0xffffffff;
    h ^= h >> 15;
    return (h & 0xffffff) / 0x1000000;
  }
}
