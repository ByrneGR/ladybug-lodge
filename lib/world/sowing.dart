/// Where a seed's sowing has got to: digging its hole, dropping it in,
/// patting the soil back over it, then waiting for water.
enum SowPhase {
  /// The hole is being dug ([Sowing.digs] taps).
  dig,

  /// The hole is dug: the seed goes in (one tap).
  sow,

  /// The seed is in: the soil is pushed back and patted down ([Sowing.pats]
  /// taps).
  pat,

  /// Patted down: it sprouts at its first watering.
  water,
}

/// The rules of sowing a seed, in steps: each tap on its plot is one.
/// A plant's `sowing` is how many it's done (0 to [total]), or null once
/// it has sprouted.
abstract final class Sowing {
  /// Taps to dig the hole.
  static const digs = 3;

  /// Taps to pat the soil back down over the seed.
  static const pats = 1;

  /// Every step from bare moss to patted down.
  static const total = digs + 1 + pats;

  /// The taps it takes: each dig and the seed. The pats play by
  /// themselves once the seed is in (`TerrariumGame.sowAutoPat`).
  static const taps = digs + 1;

  /// The phase [steps] done is in.
  static SowPhase phaseOf(int steps) {
    if (steps < digs) return SowPhase.dig;
    if (steps == digs) return SowPhase.sow;
    if (steps < total) return SowPhase.pat;
    return SowPhase.water;
  }

  /// How deep the hole is after [steps], 0 (none) to 1 (dug), shallower
  /// again as the soil is patted back in.
  static double holeDepth(int steps) {
    if (steps <= digs) return steps / digs;
    final patted = (steps - digs - 1).clamp(0, pats);
    return 1 - patted / pats;
  }

  /// How big the mound of dug soil beside the hole is, 0 to 1: it grows as
  /// the hole is dug and goes back in as it's patted.
  static double moundSize(int steps) => holeDepth(steps);

  /// Whether the seed lies in the hole (dropped, not yet covered).
  static bool seedShows(int steps) => steps == digs + 1;

  /// A saved step count as it can be used: null (sprouted) for anything
  /// that isn't a count from 0 to [total].
  static int? read(Object? json) =>
      json is int && json >= 0 && json <= total ? json : null;
}
