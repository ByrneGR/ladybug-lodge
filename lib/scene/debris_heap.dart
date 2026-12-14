import 'dart:math' as math;
import 'dart:ui' as ui;

/// How the debris on the moss heaps up where pieces lie on each other:
/// each piece rests on the pieces under it, so gathering them piles up a
/// little mound rather than a flat smear.
///
/// The pieces are given bottom first ([DebrisHeap.of]): the game keeps them
/// in the order they came to rest, so what the rake pulls onto a heap lands
/// on top of it. A piece is [step] art pixels higher than a piece it lies
/// squarely on, less as it lies further off it (none at [reach] away, an
/// oval, as wide as a piece and half as deep), and it rests on whichever
/// piece under it holds it highest. Never more than [most] high.
class DebrisHeap {
  const DebrisHeap._(this.lifts, this.rows);

  /// How much higher a piece lying squarely on another is, in art pixels.
  static const step = 3.0;

  /// How far apart two pieces still touch, across and in depth, in art
  /// pixels: about a piece's width, and half that front to back.
  static const reach = (across: 10.0, deep: 5.0);

  /// The highest a heap gets, in art pixels.
  static const most = 9.0;

  /// How high each piece lies (whole art pixels, 0 on the moss), by id.
  final Map<int, double> lifts;

  /// The row each piece sorts by, by id: its own, or just in front of the
  /// pieces it lies on, so it draws over them even lying a little behind.
  final Map<int, double> rows;

  /// How much [a] lies over [b]: 1 squarely, 0 at [reach] or further.
  static double overlap(ui.Offset a, ui.Offset b) {
    final dx = (a.dx - b.dx) / reach.across;
    final dy = (a.dy - b.dy) / reach.deep;
    return math.max(0.0, 1 - math.sqrt(dx * dx + dy * dy));
  }

  /// The heap [pieces] make, given bottom first (each an id and where it
  /// lies).
  static DebrisHeap of(List<(int, ui.Offset)> pieces) {
    final lifts = <int, double>{}, rows = <int, double>{};
    final exact = <double>[];
    for (final (i, (id, at)) in pieces.indexed) {
      var lift = 0.0, row = at.dy;
      for (var j = 0; j < i; j++) {
        final (under, where) = pieces[j];
        final k = overlap(at, where);
        if (k <= 0) continue;
        lift = math.max(lift, exact[j] + step * k);
        row = math.max(row, rows[under]! + 1 / 16);
      }
      lift = math.min(lift, most);
      exact.add(lift);
      lifts[id] = lift.roundToDouble();
      rows[id] = row;
    }
    return DebrisHeap._(lifts, rows);
  }
}
