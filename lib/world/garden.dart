import 'dart:ui';

import 'litter.dart';
import 'moss_bed.dart';
import 'plants.dart';
import 'sowing.dart';
import 'terrain.dart';
import 'things.dart';

/// The jar's plants as saved, under the save's [section]: each one's kind,
/// plot, planting time, the furthest it has grown, its color, its wet
/// growth (whole seconds), how much of it the player has seen it grow
/// (`seen`, whole seconds), when it was last watered, and, eaten, the
/// bites out of it (`[left, right]`), when they were set and its wet time
/// toward growing the next back (whole seconds); grown, when its nectar
/// was last counted (`nectarAt`) and its wet time toward the next drop
/// (`nectarWet`, whole seconds) and when it was last misted
/// (`mistedAt`); a seed not yet sprouted,
/// its `sowing` steps.
class Garden {
  const Garden(
    this.plants, {
    this.litter = LitterState.none,
    this.things = const [],
    this.ball,
    this.cds = const [],
    this.cd,
    this.terrain = const {},
    this.bounceBest = 0,
  });

  /// The most hits in a row anyone's had on the trampoline (`Bounce.best`):
  /// the jar's high score, saved under `bounceBest`.
  final int bounceBest;

  /// The ground laid on each tile of moss that isn't moss (`TerrainKind`,
  /// `docs/terrain-plan.md`): a terrain's id by its tile's id
  /// (`TerrainTile`), saved under `terrain`.
  final Map<String, String> terrain;

  /// The CDs bought for the boombox (`CdKind`; not the ones that come with
  /// it), saved under `cds`; and the one in it, saved under `cd`.
  final List<String> cds;
  final String? cd;

  /// Where the ball lies on the moss (`Ball`), or null if the jar has none
  /// yet; saved under `ball` as `[x, y]`.
  final Offset? ball;

  final List<Plant> plants;

  /// The things standing on plots (the trampoline), saved under `things`.
  final List<Thing> things;

  /// The debris on the moss and when the next drifts in ([Litter]),
  /// saved under `litter`.
  final LitterState litter;

  /// The save's section for it (`SaveStore`).
  static const section = 'garden';

  /// The middle plot of the center bed.
  static const startingPlot = 'r3c2';

  /// A first jar: bare moss, so everything that grows in it is something
  /// the player planted (`docs/onboarding-plan.md`).
  static const starting = Garden([]);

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
    return Garden(
      plants,
      litter: switch (json['litter']) {
        final Map m => LitterState.fromJson(m),
        // Saved before litter drifted in: what the plants had shed stays.
        _ => switch (json['overgrowth']) {
          final Map m => LitterState(
            pieces: LitterState.piecesFrom(m['debris']),
          ),
          _ => LitterState.none,
        },
      },
      things: switch (json['things']) {
        final List list => [for (final t in list) ?Thing.fromJson(t)],
        _ => const [],
      },
      ball: switch (json['ball']) {
        [final num x, final num y] when x.isFinite && y.isFinite => Offset(
          x.toDouble(),
          y.toDouble(),
        ),
        _ => null,
      },
      cds: switch (json['cds']) {
        final List list => [
          for (final c in list)
            if (c is String) c,
        ],
        _ => const [],
      },
      cd: switch (json['cd']) {
        final String c => c,
        _ => null,
      },
      terrain: switch (json['terrain']) {
        final Map m => {
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String && value is String) key: value,
        },
        _ => const {},
      },
      bounceBest: switch (json['bounceBest']) {
        final int n when n > 0 => n,
        _ => 0,
      },
    );
  }

  static Plant? _plantFrom(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'], plot = json['plot'] ?? '';
    final stage = json['stage'] ?? 0, growth = json['growth'] ?? 0;
    final color = json['color'] ?? 0;
    if (kind is! String || plot is! String) return null;
    if (stage is! int || stage < 0) return null;
    if (growth is! int || growth < 0) return null;
    // A color it can't read is the first: the plant still grows.
    final hue = color is int && color >= 0 ? color : 0;
    final (plantedOk, plantedAt) = _time(json['plantedAt']);
    final (wateredOk, wateredAt) = _time(json['wateredAt']);
    if (!plantedOk || !wateredOk) return null;
    // Bites it can't read are none: it's whole, and still grows.
    final (bitesAtOk, bitesAt) = _time(json['bitesAt']);
    final bites = switch (json['bites']) {
      [final int l, final int r] when l >= 0 && r >= 0 && bitesAtOk => Bitten(
        l,
        r,
      ),
      _ => Bitten.none,
    };
    final regrowth = json['regrowth'], seen = json['seen'];
    // Overgrowth it can't read is worked out again: it's tidy from when
    // it grew up, nothing sawn off.
    final (_, tidyAt) = _time(json['tidyAt']);
    // Nectar it can't read counts from when it grew up.
    final (nectarOk, nectarAt) = _time(json['nectarAt']);
    final nectarWet = json['nectarWet'];
    // A misting it can't read is none: it wants misting again.
    final (mistOk, mistedAt) = _time(json['mistedAt']);
    final snipped = switch (json['snipped']) {
      final List list => {
        for (final i in list)
          if (i is int && i >= 0) i,
      },
      _ => const <int>{},
    };
    return Plant(
      kind,
      plot: plot,
      stage: stage,
      plantedAt: plantedAt,
      color: hue,
      growth: Duration(seconds: growth),
      wateredAt: wateredAt,
      bites: bites,
      bitesAt: bites.total == 0 ? null : bitesAt,
      regrowth: bites.total > 0 && regrowth is int && regrowth >= 0
          ? Duration(seconds: regrowth)
          : Duration.zero,
      sowing: Sowing.read(json['sowing']),
      // Growth it can't read as seen is from the start of its stage.
      seen: seen is int && seen >= 0 ? Duration(seconds: seen) : null,
      tidyAt: tidyAt,
      snipped: snipped,
      nectarAt: nectarOk ? nectarAt : null,
      nectarWet:
          nectarOk && nectarAt != null && nectarWet is int && nectarWet >= 0
          ? Duration(seconds: nectarWet)
          : Duration.zero,
      mistedAt: mistOk ? mistedAt : null,
    );
  }

  /// A saved time: whether it could be read, and the time (null if none).
  static (bool, DateTime?) _time(Object? json) => switch (json) {
    null => (true, null),
    final String s => switch (DateTime.tryParse(s)) {
      final t? => (true, t),
      null => (false, null),
    },
    _ => (false, null),
  };

  Map<String, Object?> toJson() => {
    if (!litter.isEmpty) 'litter': litter.toJson(),
    if (things.isNotEmpty) 'things': [for (final t in things) t.toJson()],
    if (ball case final b?) 'ball': [b.dx, b.dy],
    if (cds.isNotEmpty) 'cds': cds,
    'cd': ?cd,
    if (terrain.isNotEmpty) 'terrain': terrain,
    if (bounceBest > 0) 'bounceBest': bounceBest,
    'plants': [
      for (final p in plants)
        {
          'kind': p.type,
          'plot': p.plot,
          if (p.plantedAt case final t?)
            'plantedAt': t.toUtc().toIso8601String(),
          'stage': p.stage,
          if (p.color != 0) 'color': p.color,
          'growth': p.growth.inSeconds,
          if (p.seen case final s?) 'seen': s.inSeconds,
          'sowing': ?p.sowing,
          if (p.wateredAt case final t?)
            'wateredAt': t.toUtc().toIso8601String(),
          if (p.bites.total > 0) ...{
            'bites': [p.bites.left, p.bites.right],
            if (p.bitesAt case final t?) 'bitesAt': t.toUtc().toIso8601String(),
            if (p.regrowth > Duration.zero) 'regrowth': p.regrowth.inSeconds,
          },
          if (p.tidyAt case final t?) 'tidyAt': t.toUtc().toIso8601String(),
          if (p.snipped.isNotEmpty) 'snipped': (p.snipped.toList()..sort()),
          if (p.nectarAt case final t?) ...{
            'nectarAt': t.toUtc().toIso8601String(),
            if (p.nectarWet > Duration.zero) 'nectarWet': p.nectarWet.inSeconds,
          },
          if (p.mistedAt case final t?) 'mistedAt': t.toUtc().toIso8601String(),
        },
    ],
  };

  /// The plants that fit on [bed], in order: a kind [kindOf] doesn't know
  /// is dropped, a stage past its kind's last is its last, a color its
  /// kind doesn't come in is its first, its wet growth is at least what
  /// its stage took (a plant saved before watering keeps what it grew,
  /// from there), its bites (and the pieces of its overgrowth sawn off)
  /// are within its kind's (none for a kind that
  /// isn't eaten), and a plant
  /// whose plot is taken (or too low for it) moves to the nearest open one
  /// ([MossBed.nearestSpot]; [MossBed.findSpot] if its plot is gone), or
  /// is dropped if there's no room.
  /// Things come after the plants: one of a kind [thingOf] doesn't know,
  /// on a plot that's gone, or on one a plant or another thing took, is
  /// dropped (things don't move), but for one that takes two plots (the
  /// waterfall): it moves to the nearest two open ones, if there are any.
  /// Ground laid on a tile that's gone, or of a terrain [terrainOf]
  /// doesn't know (or the base), is dropped.
  Garden settled(
    MossBed bed,
    PlantType? Function(String id) kindOf, {
    ThingKind? Function(String id)? thingOf,
    bool Function(String id)? terrainOf,
  }) {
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
      final stage = p.stage.clamp(0, type.stages.length - 1);
      final floor = type.growthTo(stage);
      final pieces = type.overgrowth?.pieces.length ?? 0;
      out.add(
        p
            .withSnipped({
              for (final i in p.snipped)
                if (i < pieces) i,
            })
            .copyWith(
              plot: plot,
              stage: stage,
              color: type.colorIndex(p.color),
              growth: p.growth < floor ? floor : p.growth,
              bites: switch (type.bites) {
                final b? => p.bites.clamp(b.perSide),
                null => Bitten.none,
              },
            ),
      );
    }
    final settled = <Thing?>[];
    for (final t in things) {
      final kind = thingOf?.call(t.kind);
      final known = thingOf == null || kind != null;
      final fits =
          known &&
          bed.plotOrNull(t.plot) != null &&
          (kind != null && kind.againstWall
              ? bed.canPlace(kind, t.plot, taken)
              : !taken.contains(t.plot));
      settled.add(fits ? t : null);
      if (!fits) continue;
      taken.addAll(kind == null ? [t.plot] : bed.plotsFor(kind, t.plot));
    }
    // What takes two plots and lost one settles once the rest have theirs.
    for (final (i, t) in things.indexed) {
      final kind = thingOf?.call(t.kind);
      if (settled[i] != null || kind == null || !kind.againstWall) continue;
      final had = bed.plotOrNull(t.plot);
      if (had == null) continue;
      final spot = bed.nearestSpot(kind, had.foot, taken);
      if (spot == null) continue;
      taken.addAll(bed.plotsFor(kind, spot));
      settled[i] = t.on(spot);
    }
    return Garden(
      out,
      litter: litter,
      things: [...settled.nonNulls],
      ball: ball,
      cds: cds,
      cd: cd,
      bounceBest: bounceBest,
      terrain: {
        for (final MapEntry(:key, :value) in terrain.entries)
          if (TerrainTile.known(key) && (terrainOf?.call(value) ?? true))
            key: value,
      },
    );
  }
}
