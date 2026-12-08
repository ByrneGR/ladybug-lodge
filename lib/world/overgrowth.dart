import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'litter.dart';
import 'moss_bed.dart';
import 'plants.dart';

/// A piece a plant shed, as saved: its kind and look, where it lies, and
/// the plot of the plant that shed it.
typedef ShedPiece = ({
  String kind,
  Offset at,
  int look,
  bool flip,
  String shedBy,
});

/// What the jar's plants shed onto the moss as they grow, for the rake: a
/// plant past its first stage drops a bit of debris (its kind's
/// [PlantType.sheds]) overnight on some days ([shedTimes]: at local
/// midnight, seeded by its plot, planting time and the day), so it's the
/// same whenever it's worked out, and once it's raked the moss stays clear
/// till the next day. Time away is caught up when the jar opens, but never
/// past [perPlant] pieces a plant or [most] in the jar: a shedding with no
/// room is skipped, not kept for later, so a long absence never means a
/// mess. Nothing is harmed by it; it waits to be raked. Saved with the
/// garden: how many sheddings each plant has had ([shed], by plot) and the
/// pieces still on the moss ([pieces]).
class Overgrowth {
  const Overgrowth({this.shed = const {}, this.pieces = const []});

  /// None yet.
  static const none = Overgrowth();

  /// The share of days a plant sheds on.
  static const shedChance = 0.5;

  /// The most pieces one plant's sheddings leave on the moss, and the most
  /// in the jar.
  static const perPlant = 1, most = 3;

  /// How far in front of its foot (rows) and to either side (art pixels) a
  /// plant's shed pieces land, so they show in front of it.
  static const frontNear = 10.0, frontFar = 30.0, side = 40.0;

  /// How far apart shed pieces lie at least, and from the moss's sides.
  static const apart = 10.0, margin = 8.0;

  /// How many spots it tries for a piece before giving up on it.
  static const tries = 24;

  /// How many sheddings each plant has had, by its plot.
  final Map<String, int> shed;

  /// The shed pieces still on the moss.
  final List<ShedPiece> pieces;

  bool get isEmpty => shed.isEmpty && pieces.isEmpty;

  /// The times [plant] sheds, first to last, from its planting, while
  /// they're no later than [until]: overnight, with the day's litter (each
  /// local midnight after its planting), on [shedChance] of the days, so
  /// nothing lands later in a day the moss was raked clear. None for a
  /// plant with no planting time.
  static Iterable<DateTime> shedTimes(Plant plant, DateTime until) sync* {
    final from = plant.plantedAt;
    if (from == null) return;
    var day = Litter.dayOf(from);
    while (true) {
      day = DateTime(day.year, day.month, day.day + 1);
      if (day.isAfter(until)) return;
      final r = math.Random(_seed(plant) ^ Litter.seedOf('$day'));
      if (r.nextDouble() < shedChance) yield day;
    }
  }

  /// How many times [plant] has shed by [at].
  static int dueBy(Plant plant, DateTime at) => shedTimes(plant, at).length;

  static int _seed(Plant plant) =>
      Litter.seedOf(plant.plot) ^
      (plant.plantedAt?.millisecondsSinceEpoch ?? 0) & 0x7fffffff;

  /// Where [plant]'s [n]th shed piece lands and how it lies, of its kind
  /// [type]: a spot in front of it on the open moss ([MossEdges],
  /// [margin] in) that's on no plot's patch, under no prop ([blocked]) and
  /// at least [apart] from every piece already there ([lying]); seeded, so
  /// it's the same each time. Null if no spot will do.
  static ShedPiece? place(
    Plant plant,
    PlantType type,
    int n,
    MossBed bed,
    Iterable<Offset> lying, {
    bool Function(Offset)? blocked,
  }) {
    final foot = bed.plotOrNull(plant.plot)?.foot;
    if (foot == null) return null;
    final r = math.Random(_seed(plant) + 7919 * (n + 1));
    final kinds = type.sheds.where(Litter.kinds.contains).toList();
    if (kinds.isEmpty) return null;
    final kind = kinds[r.nextInt(kinds.length)];
    final look = r.nextInt(Litter.looks), flip = r.nextBool();
    for (var i = 0; i < tries; i++) {
      final at = Offset(
        (foot.dx + (r.nextDouble() * 2 - 1) * side).roundToDouble(),
        (foot.dy + frontNear + r.nextDouble() * (frontFar - frontNear))
            .roundToDouble(),
      );
      if (!_onOpenMoss(at)) continue;
      if (bed.plots.any((p) => p.patch.inflate(2).contains(at))) continue;
      if (blocked?.call(at) ?? false) continue;
      if (lying.any((o) => (o - at).distance < apart)) continue;
      return (kind: kind, at: at, look: look, flip: flip, shedBy: plant.plot);
    }
    return null;
  }

  static bool _onOpenMoss(Offset at) =>
      MossEdges.contains(at) &&
      at.dx - MossEdges.leftAt(at.dy) >= margin &&
      MossEdges.rightAt(at.dy) - at.dx >= margin &&
      at.dy - MossEdges.back >= margin &&
      MossEdges.front - at.dy >= margin;

  /// Catches [plants] up to [now] on [lying] (the pieces on the moss, shed
  /// or not): each plant's sheddings since its count ([shed]; a plant with
  /// none counted starts at what's due now, so nothing it "shed" before
  /// overgrowth existed lands at once), each landing a piece if there's
  /// room ([perPlant], [most], a spot: [place]) and it's past its first
  /// stage. Returns the new counts and the new pieces.
  static ({Map<String, int> shed, List<ShedPiece> landed}) catchUp({
    required Map<String, int> shed,
    required List<Plant> plants,
    required PlantType? Function(String) kindOf,
    required MossBed bed,
    required List<Debris> lying,
    required DateTime now,
    bool Function(Offset)? blocked,
  }) {
    final counts = <String, int>{};
    final landed = <ShedPiece>[];
    final spots = [for (final d in lying) d.at];
    var total = lying.where((d) => d.shedBy != null).length;
    for (final plant in plants) {
      final type = kindOf(plant.type);
      final due = dueBy(plant, now);
      final had = shed[plant.plot];
      counts[plant.plot] = due;
      if (type == null || had == null || due <= had) continue;
      var mine = lying.where((d) => d.shedBy == plant.plot).length;
      for (var n = had; n < due; n++) {
        if (plant.stage < 1 || mine >= perPlant || total >= most) continue;
        final piece = place(plant, type, n, bed, spots, blocked: blocked);
        if (piece == null) continue;
        landed.add(piece);
        spots.add(piece.at);
        mine++;
        total++;
      }
    }
    return (shed: counts, landed: landed);
  }

  /// From the save (the garden's `overgrowth`). Anything it can't read is
  /// left out; never throws.
  static Overgrowth fromJson(Object? json) {
    if (json is! Map) return none;
    final shed = <String, int>{};
    if (json['shed'] case final Map m) {
      for (final MapEntry(:key, :value) in m.entries) {
        if (key is String && value is int && value >= 0) shed[key] = value;
      }
    }
    final pieces = <ShedPiece>[];
    if (json['debris'] case final List list) {
      for (final p in list) {
        if (p is! Map) continue;
        final (kind, x, y, by) = (p['kind'], p['x'], p['y'], p['by']);
        final look = p['look'] ?? 0, flip = p['flip'] ?? false;
        if (kind is! String || by is! String) continue;
        if (x is! num || y is! num || look is! int || flip is! bool) continue;
        if (look < 0) continue;
        pieces.add((
          kind: kind,
          at: Offset(x.toDouble(), y.toDouble()),
          look: look,
          flip: flip,
          shedBy: by,
        ));
      }
    }
    return Overgrowth(shed: shed, pieces: pieces);
  }

  Map<String, Object?> toJson() => {
    'shed': shed,
    'debris': [
      for (final p in pieces)
        {
          'kind': p.kind,
          'x': p.at.dx.round(),
          'y': p.at.dy.round(),
          if (p.look != 0) 'look': p.look,
          if (p.flip) 'flip': true,
          'by': p.shedBy,
        },
    ],
  };
}
