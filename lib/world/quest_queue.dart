import 'long_wait.dart';
import 'milestones.dart';

/// A thing the jar has (the trampoline, the ball), for its quests: the
/// milestones done with it ([quests], in the order they come up: a
/// thing's from its manifest, `ThingKind.quests`; the ball's,
/// `Ball.quests`) and whether they could be done with it now ([usable]:
/// it's built, and a bug would have a go on it).
typedef ItemQuests = ({List<Milestone> quests, bool usable});

/// The quests of the things the jar has. Getting a thing queues its
/// quests, and they come up ahead of their turn when they make sense:
/// while the next in order can only move on with time, one that can be
/// done meanwhile shows in its place.
abstract final class QuestQueue {
  /// How long the next in order has to wait on time for a thing's quest to
  /// show in its place: less than a [LongWait], as there's something to do.
  static const least = Duration(minutes: 5);

  /// The quests [items] queue that aren't collected yet, those done first
  /// (their reward's waiting), then in the order the things were got; only
  /// those that can be done now, or are done.
  static List<Milestone> of(Milestones m, Iterable<ItemQuests> items) {
    final open = <Milestone>{
      for (final item in items)
        for (final q in item.quests)
          if (Milestone.inPlay.contains(q) &&
              !m.claimed.contains(q) &&
              (item.usable || m.done.contains(q)))
            q,
    };
    return [
      ...open.where(m.done.contains),
      ...open.where((q) => !m.done.contains(q)),
    ];
  }

  /// The quest to show in place of the next in order ([Milestones.next]),
  /// or null to show that one. One that's up and done stays till it's
  /// collected.
  static Milestone? aside(
    Milestones m,
    JarWaits waits,
    Iterable<ItemQuests> items,
  ) {
    final up = m.aside;
    if (up != null && m.done.contains(up)) return up;
    final next = m.next;
    if (next == null || m.done.contains(next)) return null;
    if (LongWait.of(next, waits, least: least) == null) return null;
    return of(m, items).where((q) => q != next).firstOrNull;
  }
}
