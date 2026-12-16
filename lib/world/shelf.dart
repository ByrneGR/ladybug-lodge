/// What's shelved for now (`docs/food-loop-plan.md`): kept in the code and
/// its tests, left out of the game.
abstract final class Shelf {
  /// Nectar, misting and hand-feeding, shelved together: plant kinds have
  /// no [PlantType.nectar] (so nothing is misted, makes nectar or wants
  /// water for it), no stage sips nectar (so babies graze, as grown bugs
  /// do), the Mist and Feed tools and the bank's nectar are hidden, and
  /// their milestones are left out. Tests of them turn it off.
  static bool nectar = true;
}
