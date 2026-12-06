import 'moss_bed.dart';
import 'plants.dart';

/// The jar's plants as saved, under the save's [section]: each one's kind,
/// plot, planting time, the furthest it has grown and its color.
class Garden {
  const Garden(this.plants);

  final List<Plant> plants;

  /// The save's section for it (`SaveStore`).
  static const section = 'garden';

  /// Where the first mushroom goes: the middle of the center bed.
  static const startingPlot = 'bed2';

  /// A first jar: one mushroom planted [now], so a new player sees it grow
  /// within the first couple of hours.
  factory Garden.starting(DateTime now) =>
      Garden([Plant('mushroom', plot: startingPlot, plantedAt: now)]);

  /// The saved garden, or null if there's none or it can't be read (a
  /// first jar then starts as [Garden.starting]). A plant that can't be
  /// read is skipped; if every one is, the garden can't be read. An empty
  /// list is an empty garden. A plant saved before plots (by its square's
  /// `level` and `column`) keeps its kind and growth but no plot, so
  /// [settled] finds it one. Never throws.
  static Garden? fromJson(Map<String, Object?> json) {
    final list = json['plants'];
    if (list is! List) return null;
    final plants = [for (final p in list) ?_plantFrom(p)];
    if (plants.isEmpty && list.isNotEmpty) return null;
    return Garden(plants);
  }

  static Plant? _plantFrom(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'], plot = json['plot'] ?? '';
    final planted = json['plantedAt'], stage = json['stage'] ?? 0;
    final color = json['color'] ?? 0;
    if (kind is! String || plot is! String) return null;
    if (stage is! int || stage < 0) return null;
    // A color it can't read is the first: the plant still grows.
    final hue = color is int && color >= 0 ? color : 0;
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
      plot: plot,
      stage: stage,
      plantedAt: plantedAt,
      color: hue,
    );
  }

  Map<String, Object?> toJson() => {
    'plants': [
      for (final p in plants)
        {
          'kind': p.type,
          'plot': p.plot,
          if (p.plantedAt case final t?)
            'plantedAt': t.toUtc().toIso8601String(),
          'stage': p.stage,
          if (p.color != 0) 'color': p.color,
        },
    ],
  };

  /// The plants that fit on [bed], in order: a kind [kindOf] doesn't know
  /// is dropped, a stage past its kind's last is its last, a color its
  /// kind doesn't come in is its first, and a plant
  /// whose plot is taken (or too low for it) moves to the nearest open one
  /// ([MossBed.nearestSpot]; [MossBed.findSpot] if its plot is gone), or
  /// is dropped if there's no room.
  Garden settled(MossBed bed, PlantType? Function(String id) kindOf) {
    final taken = <String>{};
    final out = <Plant>[];
    for (final p in plants) {
      final type = kindOf(p.type);
      if (type == null) continue;
      var plot = p.plot;
      if (!bed.canPlace(type, plot, taken)) {
        final spot = switch (bed.plotOrNull(plot)) {
          final had? => bed.nearestSpot(type, had.foot, taken),
          null => bed.findSpot(type, taken),
        };
        if (spot == null) continue;
        plot = spot;
      }
      taken.add(plot);
      out.add(
        p.copyWith(
          plot: plot,
          stage: p.stage.clamp(0, type.stages.length - 1),
          color: type.colorIndex(p.color),
        ),
      );
    }
    return Garden(out);
  }
}
