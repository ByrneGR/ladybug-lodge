import 'milestones.dart';
import 'stats.dart';

/// What the jar is waiting on, as of now ([TerrariumGame.waits]), in real
/// time (the garden's time over the play rate): how long until each thing
/// a milestone can wait on happens by itself, or null if it isn't coming
/// (or isn't up to time: something the player has to do first).
class JarWaits {
  const JarWaits({
    this.busy = false,
    this.readyToGrowUp,
    this.readyToFly,
    this.short,
    this.untilGrowUp,
    this.untilGrown,
    this.untilTrim,
    this.toTrim = false,
    this.untilHungry,
    this.untilThirsty,
    this.untilDrift,
  });

  /// Something in the jar wants the player now (a plant to water, litter
  /// to rake, a piece to trim, a plant to mist, an egg, a seed half sown,
  /// a bug ready to grow up or with nothing to eat).
  final bool busy;

  /// The bug ready to grow up a stage, glowing for its tap (its name, null
  /// until it has one); null if none is.
  final ({String? bug})? readyToGrowUp;

  /// The same, for one ready to grow all the way up.
  final ({String? bug})? readyToFly;

  /// A bug short of a stat its next stage needs, and which: up to the
  /// player, not to time.
  final ({String? bug, Stat stat})? short;

  /// Until a bug is ready to grow up a stage; null if none will by itself
  /// (one is short of a stat its stage needs, say).
  final Duration? untilGrowUp;

  /// Until a bug grows all the way up.
  final Duration? untilGrown;

  /// Until a grown plant has a dried piece to trim.
  final Duration? untilTrim;

  /// Whether a plant has a dried piece to trim now.
  final bool toTrim;

  /// Until a bug that grazes is hungry again, with something to eat.
  final Duration? untilHungry;

  /// Until a plant still growing (or nibbled) wants water again.
  final Duration? untilThirsty;

  /// Until the next drift of leaves blows in, the moss bare.
  final Duration? untilDrift;

  static const none = JarWaits();
}

/// A long wait (`docs/pacing-plan.md`): the milestone on show can only
/// move on with time, at least [least] of it, and nothing in the jar needs
/// the player now. Its pill says to check back later, and that the jar
/// keeps going while they're away.
abstract final class LongWait {
  /// How long a wait has to be to be one.
  static const least = Duration(minutes: 5);

  /// How long until [m] can move on by itself, as of [w], if that's a
  /// long wait; otherwise null (the player can do something now, or the
  /// wait is short, under [least], or [m] doesn't wait on time).
  static Duration? of(Milestone m, JarWaits w, {Duration least = least}) {
    if (w.busy) return null;
    final wait = switch (m) {
      Milestone.growUp => w.untilGrowUp,
      Milestone.fly => w.untilGrown,
      Milestone.trim => w.untilTrim,
      Milestone.eat => w.untilHungry,
      Milestone.grow ||
      Milestone.regrow => _soonest(w.untilThirsty, w.untilHungry),
      Milestone.bullseye => w.untilDrift,
      _ => null,
    };
    return wait != null && wait >= least ? wait : null;
  }

  static Duration? _soonest(Duration? a, Duration? b) =>
      a == null ? b : (b == null || a < b ? a : b);

  /// How long a wait can be and still be over "in a little while".
  static const soon = Duration(minutes: 45);

  /// How long a wait can be and still come back "later today"; longer is
  /// "tomorrow". Never an hour count: the jar's in no hurry.
  static const today = Duration(hours: 8);

  /// When to come back, without a clock: "in a little while", "later
  /// today" or "tomorrow".
  static String later(Duration d) => d < soon
      ? 'in a little while'
      : d < today
      ? 'later today'
      : 'tomorrow';

  /// The pill's title while it's a long wait, in place of the quest's.
  static const title = 'All caught up for now';

  /// The pill's line under it.
  static const hint = 'Your jar keeps growing while you\'re away';

  /// What the jar's busy with, gently, for the card: [bug] is the first
  /// bug's name.
  static String whatsGoingOn(Milestone m, String? bug) {
    final who = bug ?? 'Your bug';
    return switch (m) {
      Milestone.growUp || Milestone.fly => '$who is busy growing up.',
      Milestone.eat => '$who is full and happy.',
      Milestone.trim => 'Your plants are settling in.',
      Milestone.bullseye => 'The breeze will bring more leaves by and by.',
      _ => 'Your plants and bugs are busy growing.',
    };
  }

  /// The card's lines: what the jar's busy with, that it keeps going
  /// while the player's away, and to come back [later].
  static List<String> lines(Milestone m, Duration d, String? bug) => [
    whatsGoingOn(m, bug),
    'Plants and bugs take their time, and they keep growing while '
        'you\'re away.',
    'Stay and play if you like, or check back ${later(d)} to see '
        'what\'s changed.',
  ];
}
