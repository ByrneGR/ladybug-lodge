import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'critters.dart';

/// Which pixels of a sprite's frame are painted: one byte a pixel, 1 where
/// it's opaque.
class PixelMask {
  PixelMask(this.width, this.height, this.bits)
    : assert(bits.length == width * height);

  /// The opaque pixels of [cell] of an image [rowWidth] wide, from its
  /// RGBA bytes.
  factory PixelMask.fromRgba(Uint8List rgba, int rowWidth, Rect cell) {
    final w = cell.width.round(), h = cell.height.round();
    final l = cell.left.round(), t = cell.top.round();
    final bits = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (rgba[((t + y) * rowWidth + l + x) * 4 + 3] > 127) {
          bits[y * w + x] = 1;
        }
      }
    }
    return PixelMask(w, h, bits);
  }

  /// The pixels of [bounds] (whole pixels, sampled at their middles) for
  /// which [inside] holds: a wall's outline, say.
  factory PixelMask.where(Rect bounds, bool Function(Offset p) inside) {
    final w = bounds.width.ceil(), h = bounds.height.ceil();
    final bits = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (inside(Offset(bounds.left + x + 0.5, bounds.top + y + 0.5))) {
          bits[y * w + x] = 1;
        }
      }
    }
    return PixelMask(w, h, bits);
  }

  final int width, height;
  final Uint8List bits;

  bool at(int x, int y) =>
      x >= 0 && y >= 0 && x < width && y < height && bits[y * width + x] != 0;

  /// It flipped left to right.
  PixelMask mirrored() {
    final out = Uint8List(bits.length);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        out[y * width + x] = bits[y * width + width - 1 - x];
      }
    }
    return PixelMask(width, height, out);
  }

  /// How many pixels are painted.
  int get count => bits.fold(0, (a, b) => a + b);
}

/// Something drawn in the jar that may cover a hiding bug: its painted
/// pixels with their top-left at [topLeft] (art pixels), drawn after
/// anything sorting before [row] (the row its foot is on). [owner] is what
/// it is (a plant's or a thing's sprite; null for a wall).
class Cover {
  const Cover(this.mask, this.topLeft, this.row, {this.owner});

  final PixelMask mask;
  final Offset topLeft;
  final double row;
  final Object? owner;
}

/// A place to hide: the bug's feet there, facing [facing], with [covered]
/// of its pixels hidden, mostly by [behind] (the [Cover.owner] that hides
/// the most of it).
class HidingSpot {
  const HidingSpot({
    required this.foot,
    required this.facing,
    required this.covered,
    this.behind,
  });

  final Offset foot;
  final Facing facing;
  final double covered;
  final Object? behind;

  @override
  String toString() =>
      'HidingSpot($foot, ${facing.name}, ${(covered * 100).round()}%)';
}

/// Where a bug can hide in the jar as it is now (the plan:
/// `docs/hide-and-seek-plan.md`): just behind what's standing on the moss,
/// as much of it covered as a round wants, counted on the real pixels.
abstract final class HidingSpots {
  /// Where a bug may stand round something with its foot at [foot]: a few
  /// rows behind it, straight behind and to either side, so some spots
  /// hide it whole and some leave it peeking out.
  static List<Offset> around(Offset foot) => [
    for (final dy in behindBy)
      for (final dx in across) foot + Offset(dx, -dy),
  ];

  /// How many rows behind a foot, and how far to either side, [around]
  /// looks.
  static const behindBy = [4.0, 8.0];
  static const across = [0.0, -14.0, 14.0, -26.0, 26.0, -36.0, 36.0];

  /// The share of [bug] (a frame with its feet at [anchor] on it) standing
  /// with its feet at [foot] that [covers] sorting after [row] hide, and
  /// the [Cover.owner] hiding the most of it.
  static ({double share, Object? behind}) coverage(
    PixelMask bug,
    Offset anchor,
    Offset foot,
    double row,
    List<Cover> covers,
  ) {
    final left = (foot.dx - anchor.dx).round();
    final top = (foot.dy - anchor.dy).round();
    final front = [
      for (final c in covers)
        if (c.row > row &&
            c.topLeft.dx < left + bug.width &&
            c.topLeft.dx + c.mask.width > left &&
            c.topLeft.dy < top + bug.height &&
            c.topLeft.dy + c.mask.height > top)
          c,
    ];
    var total = 0, hidden = 0;
    final by = List<int>.filled(front.length, 0);
    for (var y = 0; y < bug.height; y++) {
      for (var x = 0; x < bug.width; x++) {
        if (!bug.at(x, y)) continue;
        total++;
        var covered = false;
        for (var i = 0; i < front.length; i++) {
          final c = front[i];
          if (c.mask.at(
            left + x - c.topLeft.dx.round(),
            top + y - c.topLeft.dy.round(),
          )) {
            by[i]++;
            covered = true;
          }
        }
        if (covered) hidden++;
      }
    }
    if (total == 0) return (share: 0, behind: null);
    var most = -1;
    for (var i = 0; i < front.length; i++) {
      if (most < 0 || by[i] > by[most]) most = i;
    }
    return (
      share: hidden / total,
      behind: most < 0 || by[most] == 0 ? null : front[most].owner,
    );
  }

  /// A spot for the round whose coverage should be within [band] (low,
  /// high shares), among [candidates]: each scored with [score], picked at
  /// random with those nearer the band's middle likelier. With none in the
  /// band, the one nearest it that still covers at least [least]; with
  /// none of those, null.
  static HidingSpot? pick(
    Iterable<HidingSpot> candidates,
    (double, double) band,
    math.Random random, {
    double least = leastCovered,
  }) {
    final (lo, hi) = band;
    final all = [
      for (final c in candidates)
        if (c.covered >= least) c,
    ];
    if (all.isEmpty) return null;
    final inBand = [
      for (final c in all)
        if (c.covered >= lo && c.covered <= hi) c,
    ];
    if (inBand.isEmpty) {
      double off(HidingSpot s) =>
          s.covered < lo ? lo - s.covered : s.covered - hi;
      return all.reduce((a, b) => off(a) <= off(b) ? a : b);
    }
    final middle = (lo + hi) / 2, half = math.max((hi - lo) / 2, 1e-6);
    final weights = [
      for (final c in inBand) 1.5 - ((c.covered - middle).abs() / half),
    ];
    var r = random.nextDouble() * weights.fold(0.0, (a, b) => a + b);
    for (var i = 0; i < inBand.length; i++) {
      r -= weights[i];
      if (r <= 0) return inBand[i];
    }
    return inBand.last;
  }

  /// Below this share it isn't hiding at all.
  static const leastCovered = 0.5;
}
