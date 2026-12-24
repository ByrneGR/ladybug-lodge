/// The planter's three terraces open one at a time as the caretaker
/// levels up (`docs/terrace-unlock-plan.md`): the front from the start,
/// then the middle and then the back. Only planting and placing things is
/// held to it; bugs roam every terrace, and what's already on a closed one
/// stays and grows. A plot's terrace is `Plot.terrace`, from the map.
abstract final class Terraces {
  /// The caretaker level each terrace opens at, front to back.
  static const opensAt = [1, 3, 4];

  /// What the player calls each, front to back.
  static const names = ['front', 'middle', 'back'];

  /// How many there are.
  static int get count => opensAt.length;

  /// How many terraces, counting from the front, are open at [level].
  static int openAt(int level) => opensAt.where((l) => level >= l).length;

  /// The next terrace to open after [level], or null once all are.
  static int? nextAfter(int level) {
    final open = openAt(level);
    return open < count ? open : null;
  }

  /// Why a plot on [terrace] can't be planted yet, for the player.
  static String lockedNote(int terrace) =>
      'Opens at Caretaker level ${opensAt[terrace]}';

  /// What the shop says when only a closed terrace has room.
  static String moreRoomAt(int terrace) =>
      'More room at Lv ${opensAt[terrace]}';

  /// What it says as [terrace] opens.
  static String openedNote(int terrace) =>
      'The ${names[terrace]} terrace is open!';

  /// What the level card says is coming at [terrace]'s level.
  static String comingNote(int terrace) =>
      'Level ${opensAt[terrace]} opens the ${names[terrace]} terrace';

  /// What [terrace] is called on the level up card.
  static String gainTitle(int terrace) => 'The ${names[terrace]} terrace';

  /// What a terrace opening with [plots] plots gives, on the level up
  /// card.
  static String gainDetail(int plots) =>
      plots == 1 ? '1 more spot to plant' : '$plots more spots to plant';
}
