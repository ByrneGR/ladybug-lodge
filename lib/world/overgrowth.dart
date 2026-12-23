import 'dart:ui';

import '../content/content.dart';
import 'plants.dart';

/// One piece of a kind's overgrowth: one of its grown plant's own fronds
/// or leaves, browned (`<last>_over_<name>_<k>`), and where the shears saw
/// it off: across the line [from] to [to], in its canvas's pixels.
class OvergrowthPiece {
  const OvergrowthPiece({
    required this.name,
    required this.from,
    required this.to,
  });

  /// From a manifest's piece: its `name` and `cut`, `[x1, y1, x2, y2]`.
  factory OvergrowthPiece.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final cut = [for (final v in json.list('cut')) (v! as num).toDouble()];
    if (cut.length != 4) throw const FormatException('cut: not x1, y1, x2, y2');
    return OvergrowthPiece(
      name: json.string('name'),
      from: Offset(cut[0], cut[1]),
      to: Offset(cut[2], cut[3]),
    );
  }

  final String name;
  final Offset from, to;

  /// The middle of its cut.
  Offset get middle => (from + to) / 2;
}

/// How a kind of plant overgrows, grown (the manifest's `overgrowth`),
/// after v1's: [tidyTime] of garden time after it's grown, or after the
/// start of the day after it was last trimmed all the way (`Plant.tidied`:
/// once a day at most) (give or take [spread], by its plot: [tidyTimeOn]), one to
/// [most] of its [pieces] have dried out ([grownOut]), browning in from
/// the tip over the last [growIn] of that, one after another ([growthOf]).
/// Once [trimmable] (half dried), the shears saw each off ([Overgrowing.trimmed]); it falls
/// to the moss as itself, its look of the [clipping] debris (one per
/// piece, `build_debris.py`), for the rake.
class PlantOvergrowth {
  const PlantOvergrowth({
    required this.tidyTime,
    required this.frames,
    required this.clipping,
    required this.pieces,
  });

  /// From a manifest's `overgrowth`: `tidyMinutes`, `frames`, `clipping`
  /// (a debris kind's id, a look per piece) and `pieces`.
  factory PlantOvergrowth.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final minutes = json.number('tidyMinutes');
    final frames = json.number('frames').round();
    if (minutes <= 0) throw const FormatException('tidyMinutes not over 0');
    if (frames < 1) throw const FormatException('frames under 1');
    return PlantOvergrowth(
      tidyTime: Duration(seconds: (minutes * 60).round()),
      frames: frames,
      clipping: json.string('clipping'),
      pieces: [
        for (final p in json.list('pieces'))
          OvergrowthPiece.fromJson(p! as Map<String, Object?>),
      ],
    );
  }

  /// About how long a grown plant stays tidy.
  final Duration tidyTime;

  /// How many looks each piece dries in over, the last whole.
  final int frames;

  /// The debris kind a sawn-off piece falls as: its look is the piece's
  /// index.
  final String clipping;

  final List<OvergrowthPiece> pieces;

  /// How far one plant's [tidyTimeOn] can be from [tidyTime], as a share
  /// either way, so neighbors trimmed together don't dry out together.
  static const spread = 0.2;

  /// The share of its tidy spell its pieces spend drying in, at its end.
  static const growIn = 0.5;

  /// How far into the drying each later piece starts after the one before.
  static const stagger = 0.2;

  /// The most pieces it dries out at once.
  static const most = 2;

  /// How far dried a piece is once it can be sawn off: plainly brown by
  /// then, so a piece that looks dead is ready. It keeps drying in till
  /// it's cut.
  static const trimFrom = 0.5;

  /// Whether a piece [growth] dried is ready to saw off.
  static bool trimmable(double growth) => growth >= trimFrom;

  /// How long a plant on [plot] stays tidy: [tidyTime], nudged by up to
  /// [spread] by its plot, the same every time.
  Duration tidyTimeOn(String plot) {
    final h = (seedOf(plot) * 2654435761) & 0xffff;
    final nudge = (h / 0xffff * 2 - 1) * spread;
    return tidyTime * (1 + nudge);
  }

  /// A steady number for [text] (a plot's id), the same on every run.
  static int seedOf(String text) {
    var h = 17;
    for (final c in text.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }

  /// Which of [pieces] dry out this time: one to [most] of them, by
  /// index, picked by [seed] (the same seed, the same pieces).
  List<int> grownOut(int seed) {
    final count = pieces.length;
    if (count == 0) return const [];
    var h = seed & 0x7fffffff;
    int next() {
      h = (h * 1103515245 + 12345) & 0x7fffffff;
      return h >> 8;
    }

    next();
    final order = [for (var i = 0; i < count; i++) i];
    for (var i = count - 1; i > 0; i--) {
      final j = next() % (i + 1);
      final swap = order[i];
      order[i] = order[j];
      order[j] = swap;
    }
    final n = 1 + next() % (count < most ? count : most);
    return order.take(n).toList()..sort();
  }

  /// How far dried piece [order] of a drying-out is (0 to 1) when the
  /// drying is [progress] of the way through (0 to 1).
  static double growthOf(int order, double progress) {
    final start = (order * stagger).clamp(0.0, 0.8);
    return ((progress - start) / (1 - start)).clamp(0.0, 1.0);
  }

  /// Which of its [frames] looks a piece [growth] dried in shows (1 to
  /// [frames]).
  int frameOf(double growth) =>
      (growth * frames).ceil().clamp(1, frames).toInt();
}

/// A grown plant's overgrowth: when it was last tidy, what's dried out
/// and what's left to saw off.
extension Overgrowing on Plant {
  /// When it was last tidy: trimmed all the way ([tidyAt]), or when it
  /// grew up ([grownAt]). Null while it isn't grown.
  DateTime? tidySince(PlantType type) => tidyAt ?? grownAt(type);

  /// What picks the pieces it dries out ([PlantOvergrowth.grownOut]): its
  /// plot and when it was last tidy, so each drying-out differs.
  int _seed(DateTime since) =>
      PlantOvergrowth.seedOf(plot) * 31 + since.millisecondsSinceEpoch ~/ 1000;

  /// Its pieces drying or dried out at [now], by index into its kind's
  /// [PlantOvergrowth.pieces], and how far each is (above 0, up to 1,
  /// whole). Those already sawn off ([snipped]) are left out. None while
  /// it's a seed, isn't grown, has a bite out of it or doesn't overgrow:
  /// a nibbled plant's drying shows only once it has grown back whole.
  Map<int, double> overgrowthAt(PlantType type, DateTime now) {
    final over = type.overgrowth;
    if (over == null || isSeed) return const {};
    if (stageAt(type, now) < type.stages.length - 1) return const {};
    if (bittenAt(type, now).total > 0) return const {};
    final since = tidySince(type);
    if (since == null || !now.isAfter(since)) return const {};
    final spell = over.tidyTimeOn(plot);
    final drying = spell * PlantOvergrowth.growIn;
    final left = spell - now.difference(since);
    if (left >= drying) return const {};
    final progress = drying <= Duration.zero || left <= Duration.zero
        ? 1.0
        : 1 - left.inMicroseconds / drying.inMicroseconds;
    return {
      for (final (order, piece) in over.grownOut(_seed(since)).indexed)
        if (!snipped.contains(piece))
          if (PlantOvergrowth.growthOf(order, progress) case final g when g > 0)
            piece: g,
    };
  }

  /// Its dried pieces at [now] ready to saw off
  /// ([PlantOvergrowth.trimmable]), by index.
  List<int> toTrim(PlantType type, DateTime now) => [
    for (final MapEntry(key: piece, value: g) in overgrowthAt(
      type,
      now,
    ).entries)
      if (PlantOvergrowth.trimmable(g)) piece,
  ]..sort();

  /// Whether it has dried pieces to saw off at [now].
  bool overgrown(PlantType type, DateTime now) => toTrim(type, now).isNotEmpty;

  /// How long until its next drying-out is dried through at [now] (zero
  /// if it is; its pieces can be sawn off a little before: [toTrim]),
  /// or null if it isn't grown, has a bite out of it or doesn't overgrow.
  Duration? overgrowsIn(PlantType type, DateTime now) {
    final over = type.overgrowth;
    if (over == null || isSeed) return null;
    if (stageAt(type, now) < type.stages.length - 1) return null;
    if (bittenAt(type, now).total > 0) return null;
    final since = tidySince(type);
    if (since == null) return null;
    final left = over.tidyTimeOn(plot) - now.difference(since);
    return left > Duration.zero ? left : Duration.zero;
  }

  /// It with piece [piece] sawn off at [now] (it must be ready:
  /// [toTrim]). Once the last of this drying-out is off, it's tidy again
  /// from the start of the next day (`Plant.tidied`).
  Plant trimmed(PlantType type, int piece, DateTime now) {
    final left = toTrim(type, now);
    assert(left.contains(piece));
    final rest = overgrowthAt(type, now).keys.where((p) => p != piece);
    if (rest.isEmpty) return tidied(now);
    return withSnipped({...snipped, piece}, tidyAt: tidySince(type));
  }
}
