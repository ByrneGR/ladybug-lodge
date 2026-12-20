/// What's shelved for now (`docs/food-loop-plan.md`): kept in the code and
/// its tests, left out of the game.
abstract final class Shelf {
  /// Nectar and hand-feeding, shelved together: plant kinds have no
  /// [PlantType.nectar] (so nothing makes nectar or wants water for it),
  /// no stage sips nectar (so babies graze, as grown bugs do), the Feed
  /// tool and the bank's nectar are hidden, and their milestones are left
  /// out. Misting stays in play without it: a grown plant is misted for a
  /// dewdrop and a glow. Tests of nectar turn it off.
  static bool nectar = true;
}
