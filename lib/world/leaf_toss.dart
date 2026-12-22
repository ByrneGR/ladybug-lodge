/// The leaf toss's levels (`docs/rope-basket-plan.md`): each bullseye into
/// the rope basket clears one, and the next one's basket is a size
/// smaller, down to the smallest, where it stays while the levels go on
/// counting. A miss never costs one.
abstract final class LeafToss {
  /// The basket at each level from the first: its width in coarse pixels,
  /// and how near the pile must come to be drawn in and drop in, of
  /// `PileBundle`'s reaches. Big and easy first, then plainly smaller each
  /// time; the reach shrinks slower than the basket, so a well-timed fling
  /// can always land.
  static const levels = [
    (width: 15, reach: 1.5),
    (width: 11, reach: 1.1),
    (width: 8, reach: 0.9),
    (width: 5, reach: 0.7),
  ];

  static ({int width, double reach}) _at(int level) =>
      levels[(level - 1).clamp(0, levels.length - 1)];

  /// The level being played with [cleared] of them cleared.
  static int levelOf(int cleared) => cleared + 1;

  /// How wide the basket is at [level], and how near the pile must come.
  static int widthAt(int level) => _at(level).width;
  static double reachAt(int level) => _at(level).reach;

  /// Whether the basket's smaller at the level after [level].
  static bool shrinksAfter(int level) => widthAt(level + 1) < widthAt(level);

  /// What the banner says as [level] is cleared.
  static String clearedNote(int level) => 'Leaf toss level $level cleared!';
}
