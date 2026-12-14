import 'dart:math' as math;
import 'dart:ui';

/// A line the shears saw across: piece [piece] of the plant on [plot]'s
/// overgrowth, from [from] to [to] in art pixels.
typedef CutLine = ({String plot, int piece, Offset from, Offset to});

/// What a move of the finger did with the shears ([Saw.move]): the lines
/// it sawed through ([cuts], in the order it reached them) and how many
/// strokes it gave lines it didn't finish ([strokes]).
typedef SawStep = ({List<CutLine> cuts, int strokes});

/// The shears, after v1's: a finger sawing back and forth across a cut
/// line saws it through. Each line the finger passes within [reach] of
/// takes a stroke as it first reaches it and again each time it turns
/// back, whichever way the line runs; [strokesToCut] strokes cut it. A
/// line left [rest] seconds starts over. In art pixels and seconds.
class Saw {
  /// How close a move must pass to a line, in art pixels (about 12 points
  /// at the game's usual scale).
  static const reach = 12.0;

  /// How many strokes back and forth saw a line through.
  static const strokesToCut = 4;

  /// How long a half-sawn line waits for the next stroke.
  static const rest = 1.0;

  /// The least move that says which way the finger is going.
  static const leastMove = 1.0;

  /// How short a line may be drawn and sawn: shorter ones are stretched
  /// about their middle ([stretched]).
  static const leastLength = 12.0;

  final _sawn = <(String, int), ({int strokes, Offset way, double at})>{};

  /// How far [line] is sawn through, 0 to 1.
  double progress(CutLine line) =>
      (_sawn[(line.plot, line.piece)]?.strokes ?? 0) / strokesToCut;

  /// When [line] last took a stroke (for its piece's shake), or null.
  double? strokedAt(CutLine line) => _sawn[(line.plot, line.piece)]?.at;

  /// Which way [line]'s last stroke went (-1 or 1), for its shake.
  int sideOf(CutLine line) {
    final way = _sawn[(line.plot, line.piece)]?.way;
    if (way == null) return 0;
    return (way.dx.abs() >= way.dy.abs() ? way.dx : way.dy) < 0 ? -1 : 1;
  }

  /// Forgets every line not in [lines] (cut, or tidied).
  void keepOnly(Iterable<CutLine> lines) {
    final keys = {for (final l in lines) (l.plot, l.piece)};
    _sawn.removeWhere((k, _) => !keys.contains(k));
  }

  /// Saws along a move from [from] to [to] at [now] across [lines].
  SawStep move(Offset from, Offset to, double now, Iterable<CutLine> lines) {
    final move = to - from;
    if (move.distance < leastMove) return (cuts: const [], strokes: 0);
    final way = move / move.distance;
    final hits = [
      for (final l in lines.map(stretched))
        if (segmentDistance(from, to, l.from, l.to) <= reach)
          (((l.from + l.to) / 2 - from).distanceSquared, l),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final cuts = <CutLine>[];
    var strokes = 0;
    for (final (_, line) in hits) {
      final key = (line.plot, line.piece);
      final saw = _sawn[key];
      final fresh = saw == null || now - saw.at > rest;
      // Still going the same way: the same stroke.
      if (!fresh && saw.way.dx * way.dx + saw.way.dy * way.dy > 0) continue;
      final so = (fresh ? 0 : saw.strokes) + 1;
      if (so >= strokesToCut) {
        _sawn.remove(key);
        cuts.add(line);
        continue;
      }
      strokes++;
      _sawn[key] = (strokes: so, way: way, at: now);
    }
    return (cuts: cuts, strokes: strokes);
  }

  /// [line], at least [leastLength] long, about its middle.
  static CutLine stretched(CutLine line) {
    final half = (line.to - line.from) / 2;
    final length = half.distance * 2;
    if (length >= leastLength || length == 0) return line;
    final mid = (line.from + line.to) / 2;
    final k = leastLength / length;
    return (
      plot: line.plot,
      piece: line.piece,
      from: mid - half * k,
      to: mid + half * k,
    );
  }

  /// Whether [point] is near enough a line of [lines] to be sawing it.
  static bool near(Offset point, Iterable<CutLine> lines) => lines
      .map(stretched)
      .any((l) => segmentDistance(point, point, l.from, l.to) <= reach * 1.5);

  /// The shortest distance between the segments [a1]–[a2] and [b1]–[b2].
  static double segmentDistance(Offset a1, Offset a2, Offset b1, Offset b2) {
    double cross(Offset o, Offset p, Offset q) =>
        (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);
    final d1 = cross(b1, b2, a1), d2 = cross(b1, b2, a2);
    final d3 = cross(a1, a2, b1), d4 = cross(a1, a2, b2);
    if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
        ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
      return 0;
    }
    double toSegment(Offset p, Offset s1, Offset s2) {
      final along = s2 - s1;
      final length = along.distanceSquared;
      if (length == 0) return (p - s1).distance;
      final t =
          (((p.dx - s1.dx) * along.dx + (p.dy - s1.dy) * along.dy) / length)
              .clamp(0.0, 1.0);
      return (p - (s1 + along * t)).distance;
    }

    return [
      toSegment(a1, b1, b2),
      toSegment(a2, b1, b2),
      toSegment(b1, a1, a2),
      toSegment(b2, a1, a2),
    ].reduce(math.min);
  }
}
