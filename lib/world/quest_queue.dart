import 'long_wait.dart';
import 'milestones.dart';
import 'stats.dart';

/// A thing the jar has (the trampoline, the ball), for its quests: the
/// milestones done with it ([quests], in the order they come up: a
/// thing's from its manifest, `ThingKind.quests`; the ball's,
/// `Ball.quests`) and whether they could be done with it now ([usable]:
/// it's built, and there's a bug to call over to it).
typedef ItemQuests = ({List<Milestone> quests, bool usable});

/// How the quest on show shows now ([QuestQueue.showing]): the bug it's
/// about ([bug], null for the first), the stat that bug is [short] of, how
/// long it waits on time if that's a [LongWait] ([wait]: the caught-up pill
/// shows instead), and whether it [rests]: nothing shows, as it can't be
/// done yet and the jar's tools say what's to do.
typedef QuestShowing = ({String? bug, Stat? short, Duration? wait, bool rests});

/// The quests of the things the jar has. Getting a thing queues its
/// quests, and they come up ahead of their turn when they make sense:
/// while the next in order can only move on with time, one that can be
/// done meanwhile shows in its place.
abstract final class QuestQueue {
  /// [m] as it is, to be done now.
  static const QuestShowing asItIs = (
    bug: null,
    short: null,
    wait: null,
    rests: false,
  );

  /// How [m], the quest on show, shows as of [w]. One about a bug growing
  /// up ([Milestone.isGrowing]) shows only once the bug's ready, or as the
  /// stat it's short of; while it grows it makes way for the caught-up
  /// pill, or for nothing if the jar wants the player or it's nearly there.
  /// The trim does the same until a plant has a piece to trim
  /// ([JarWaits.toTrim]).
  static QuestShowing showing(Milestone m, JarWaits w) {
    final wait = LongWait.of(m, w);
    if (m == Milestone.trim && !w.toTrim) {
      return (bug: null, short: null, wait: wait, rests: wait == null);
    }
    if (!m.isGrowing) {
      return (bug: null, short: null, wait: wait, rests: false);
    }
    final ready = m == Milestone.fly ? w.readyToFly : w.readyToGrowUp;
    if (ready != null) {
      return (bug: ready.bug, short: null, wait: null, rests: false);
    }
    if (w.short case final s?) {
      return (bug: s.bug, short: s.stat, wait: null, rests: false);
    }
    return (bug: null, short: null, wait: wait, rests: wait == null);
  }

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
  /// or null to show that one: a thing's, or one of [open] (those the jar
  /// says can be done now). One that's up and done stays till it's
  /// collected.
  static Milestone? aside(
    Milestones m,
    JarWaits waits,
    Iterable<ItemQuests> items, {
    Iterable<Milestone> open = const [],
  }) {
    final up = m.aside;
    if (up != null && m.done.contains(up)) return up;
    final next = m.next;
    if (next == null || m.done.contains(next)) return null;
    final now = showing(next, waits);
    if (now.wait == null && !now.rests) return null;
    return [
      ...of(m, items),
      ...open.where(
        (q) => Milestone.inPlay.contains(q) && !m.claimed.contains(q),
      ),
    ].where((q) => q != next).firstOrNull;
  }
}
