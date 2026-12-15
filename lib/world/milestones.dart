import '../content/content.dart';
import 'nursery.dart';
import 'plants.dart';
import 'wallet.dart';

/// The first milestones (`docs/milestones-plan.md`): the jar's first
/// steps, shown one at a time, each crossed off once it's done and
/// collected for dewdrops and exp. After v1's starter quests.
enum Milestone {
  hatch(dew: 5, exp: 10),
  water(dew: 3, exp: 10),
  feed(dew: 3, exp: 10),
  sow(dew: 5, exp: 15),
  sprout(dew: 5, exp: 10),
  grow(dew: 10, exp: 20),
  mist(dew: 3, exp: 10),
  nectar(dew: 3, exp: 10),
  rake(dew: 5, exp: 15),
  trampoline(dew: 5, exp: 15),
  growUp(dew: 15, exp: 30),
  paint(dew: 3, exp: 10),
  trim(dew: 5, exp: 15);

  const Milestone({required this.dew, required this.exp});

  /// The dewdrops it pays when collected.
  final int dew;

  /// The exp it gives when collected.
  final int exp;

  /// The milestone [earning] crosses off, if any: most are done by
  /// something that pays.
  static Milestone? forEarning(Earning earning) => switch (earning) {
    Earning.hatch => hatch,
    Earning.water => water,
    Earning.feed => feed,
    Earning.sprout => sprout,
    Earning.grown => grow,
    Earning.raked => rake,
    Earning.critterGrew => growUp,
    Earning.trimmed => trim,
    Earning.misted => mist,
    _ => null,
  };

  /// The milestones already true of a jar as it opens, so a save from
  /// before them (or one closed mid-way) has them crossed off: its
  /// [plants], [nursery] and whether a thing's [built].
  static Set<Milestone> trueIn({
    required ContentRegistry content,
    required List<Plant> plants,
    required Nursery? nursery,
    required bool built,
  }) {
    final grownPlants = plants.where(
      (p) => p.stage >= content.plant(p.type).stages.length - 1,
    );
    final sprouted = plants.where((p) => p.sowing == null).length;
    final bugs = nursery?.critters ?? const <Nursling>[];
    bool past(Nursling n, int stage) {
      final kind = content.critter(n.kind);
      return n.stage > kind.firstAfterEgg + stage - 1;
    }

    return {
      if (bugs.any((n) => past(n, 0))) hatch,
      if (plants.length > 1) sow,
      if (sprouted > 1) sprout,
      if (grownPlants.isNotEmpty) grow,
      if (plants.any((p) => p.mistedAt != null)) mist,
      if (built) trampoline,
      if (bugs.any((n) => past(n, 1))) growUp,
      if (plants.any((p) => p.color != 0)) paint,
    };
  }

  /// What to do, naming the first bug ([bug]) once it has a name.
  String titleFor(String? bug) => switch (this) {
    hatch => 'Hatch your egg',
    water => 'Water your fern',
    feed => 'Feed ${bug ?? 'your bug'} nectar',
    sow => 'Plant a seed',
    sprout => 'Wake the seed',
    grow => 'Grow a plant all the way up',
    mist => 'Mist a grown plant',
    nectar => 'Pick nectar',
    rake => 'Sweep up the leaves',
    trampoline => 'Get a trampoline',
    growUp => 'Help ${bug ?? 'your bug'} grow up',
    paint => 'Paint a plant',
    trim => 'Give a plant a trim',
  };

  /// How to do it, in a few words.
  String hintFor(String? bug) => switch (this) {
    hatch => 'Hold a finger on it to warm it',
    water => 'Tap Water, then the fern',
    feed => 'Tap Feed, then ${bug ?? 'your bug'}',
    sow => 'Tap Plant and pick one',
    sprout => 'Water it to sprout it',
    grow => "Water it each time it's dry",
    mist => 'Tap Mist, then sweep over it',
    nectar => 'Tap the gold drop over a grown plant',
    rake => 'Rake them into a pile, then sweep',
    trampoline => "It's free · Tap your dewdrops for the shop",
    growUp => 'Fed and happy, then tap it',
    paint => 'Tap Paint, then a plant',
    trim => 'Saw across its dotted line',
  };
}

/// The caretaker level, filled by exp: level 1 at none, then each level
/// takes [firstGap] more than the last did, plus [gapStep] (20, 50, 90,
/// 140, ...).
abstract final class Caretaker {
  static const firstGap = 20;
  static const gapStep = 10;

  /// The total exp to reach [level].
  static int expFor(int level) {
    var exp = 0;
    var gap = firstGap;
    for (var l = 1; l < level; l++) {
      exp += gap;
      gap += gapStep;
    }
    return exp;
  }

  /// The level [exp] reaches.
  static int levelOf(int exp) {
    var level = 1;
    while (expFor(level + 1) <= exp) {
      level++;
    }
    return level;
  }

  /// How far [exp] is from its level to the next, 0 to 1.
  static double shareOf(int exp) {
    final level = levelOf(exp);
    final from = expFor(level);
    return (exp - from) / (expFor(level + 1) - from);
  }
}

/// The milestones as saved in the save's `milestones` section: which are
/// [done] (crossed off), which [claimed] (collected), and the [exp]
/// collected in all.
class Milestones {
  const Milestones({
    this.done = const {},
    this.claimed = const {},
    this.exp = 0,
  });

  static const section = 'milestones';

  /// A new player's: nothing done.
  static const fresh = Milestones();

  final Set<Milestone> done;
  final Set<Milestone> claimed;
  final int exp;

  /// The caretaker level its [exp] reaches.
  int get level => Caretaker.levelOf(exp);

  /// The milestone on show: the first not yet collected, or null once
  /// they all are.
  Milestone? get current =>
      Milestone.values.where((m) => !claimed.contains(m)).firstOrNull;

  /// Whether the one on show is crossed off, ready to collect.
  bool get ready => current != null && done.contains(current);

  /// How many are collected.
  int get step => claimed.length;

  /// With [m] crossed off; itself if it already was.
  Milestones did(Milestone m) => done.contains(m)
      ? this
      : Milestones(done: {...done, m}, claimed: claimed, exp: exp);

  /// With every one of [ms] crossed off.
  Milestones didAll(Iterable<Milestone> ms) =>
      ms.fold(this, (s, m) => s.did(m));

  /// Collects the one on show if it's crossed off: the milestones after,
  /// and what it paid. Null if there's nothing to collect.
  ({Milestones milestones, Milestone milestone})? collect() {
    final m = current;
    if (m == null || !done.contains(m)) return null;
    return (
      milestones: Milestones(
        done: done,
        claimed: {...claimed, m},
        exp: exp + m.exp,
      ),
      milestone: m,
    );
  }

  /// The saved milestones; an id it doesn't know is dropped, and a section
  /// it can't read is [fresh]. Never throws.
  factory Milestones.fromJson(Map<String, Object?> json) {
    Set<Milestone> read(Object? raw) => raw is List
        ? {
            for (final m in Milestone.values)
              if (raw.contains(m.name)) m,
          }
        : {};
    final claimed = read(json['claimed']);
    return Milestones(
      // A collected one was done.
      done: {...read(json['done']), ...claimed},
      claimed: claimed,
      exp: switch (json['exp']) {
        final num e when e.isFinite && e >= 0 => e.floor(),
        _ => 0,
      },
    );
  }

  Map<String, Object?> toJson() => {
    'done': [
      for (final m in Milestone.values)
        if (done.contains(m)) m.name,
    ],
    'claimed': [
      for (final m in Milestone.values)
        if (claimed.contains(m)) m.name,
    ],
    'exp': exp,
  };

  @override
  bool operator ==(Object other) =>
      other is Milestones &&
      other.exp == exp &&
      other.done.length == done.length &&
      other.done.containsAll(done) &&
      other.claimed.length == claimed.length &&
      other.claimed.containsAll(claimed);

  @override
  int get hashCode => Object.hash(
    exp,
    Object.hashAllUnordered(done),
    Object.hashAllUnordered(claimed),
  );
}
