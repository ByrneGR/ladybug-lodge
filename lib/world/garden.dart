import 'moss_bed.dart';
import 'plants.dart';

/// The jar's plants as saved, under the save's [section]: each one's kind,
/// square, planting time and the furthest it has grown.
class Garden {
  const Garden(this.plants);

  final List<Plant> plants;

  /// The save's section for it (`SaveStore`).
  static const section = 'garden';

  /// Where the first mushroom goes: the middle hill, under the window.
  static const startingCell = (level: 'centerBack', column: 1);

  /// A first jar: one mushroom planted [now], so a new player sees it grow
  /// within the first couple of hours.
  factory Garden.starting(DateTime now) =>
      Garden([Plant('mushroom', cell: startingCell, plantedAt: now)]);

  /// The saved garden, or null if there's none or it can't be read (a
  /// first jar then starts as [Garden.starting]). A plant that can't be
  /// read is skipped; if every one is, the garden can't be read. An empty
  /// list is an empty garden. Never throws.
  static Garden? fromJson(Map<String, Object?> json) {
    final list = json['plants'];
    if (list is! List) return null;
    final plants = [for (final p in list) ?_plantFrom(p)];
    if (plants.isEmpty && list.isNotEmpty) return null;
    return Garden(plants);
  }

  static Plant? _plantFrom(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'], level = json['level'], column = json['column'];
    final planted = json['plantedAt'], stage = json['stage'] ?? 0;
    if (kind is! String || level is! String || column is! int) return null;
    if (stage is! int || stage < 0) return null;
    final DateTime? plantedAt;
    if (planted == null) {
      plantedAt = null;
    } else if (planted is String) {
      plantedAt = DateTime.tryParse(planted);
      if (plantedAt == null) return null;
    } else {
      return null;
    }
    return Plant(
      kind,
      cell: (level: level, column: column),
      stage: stage,
      plantedAt: plantedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'plants': [
      for (final p in plants)
        {
          'kind': p.type,
          'level': p.cell.level,
          'column': p.cell.column,
          if (p.plantedAt case final t?)
            'plantedAt': t.toUtc().toIso8601String(),
          'stage': p.stage,
        },
    ],
  };

  /// The plants that fit on [bed], in order: a kind [kindOf] doesn't know
  /// is dropped, a stage past its kind's last is its last, and a plant
  /// whose square is gone (or taken) moves to the nearest open spot
  /// ([MossBed.nearestSpot]; [MossBed.findSpot] if its level is gone), or
  /// is dropped if there's no room.
  Garden settled(MossBed bed, PlantType? Function(String id) kindOf) {
    final taken = <PlotCell>{};
    final out = <Plant>[];
    for (final p in plants) {
      final type = kindOf(p.type);
      if (type == null) continue;
      var cell = p.cell;
      if (!bed.canPlace(type, cell, taken)) {
        final hasLevel = bed.levels.any((l) => l.id == cell.level);
        final spot = hasLevel
            ? bed.nearestSpot(type, bed.footOf(type, cell), taken)
            : bed.findSpot(type, taken);
        if (spot == null) continue;
        cell = spot;
      }
      taken.addAll(MossBed.cellsOf(type, cell));
      out.add(
        p.copyWith(cell: cell, stage: p.stage.clamp(0, type.stages.length - 1)),
      );
    }
    return Garden(out);
  }
}
