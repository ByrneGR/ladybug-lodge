import '../content/content.dart';
import 'nursery.dart';
import 'plants.dart';
import 'shelf.dart';
import 'sowing.dart';
import 'stats.dart';
import 'wallet.dart';

/// The first milestones (`docs/milestones-plan.md`,
/// `docs/food-loop-plan.md`): the jar's first steps, shown one at a time,
/// each crossed off once it's done and collected for dewdrops and exp.
/// After v1's starter quests.
///
/// In acts, so there's always something to do while the last thing grows
/// (the order's reasons: `docs/milestones-plan.md`). A home for the egg:
/// Scout's letter, warming the egg once, planting its food, waking the
/// seed, tidying the moss and hatching it (`docs/onboarding-plan.md`).
/// The baby's first days, its food still growing: a game of ball and a
/// full-power throw to fill the wait, the food grown, the bug eating it
/// and a nibbled plant watered so its bites grow back. Room to grow: the
/// level up that opens the middle terrace comes with [grow], so planting
/// up there, a second kind (often the same planting) and moving a plant.
/// Growing up: a catch in the air (a second game, for its Happy), the
/// baby growing up (hours after the first session: `docs/pacing-plan.md`),
/// its first daily misting, then the adolescent's trampoline and a flip on
/// it, a nap in a bed (the adolescent needs Cozy), then a color and a new
/// ground while it grows. Grown: its first flight, a header, a trim, a
/// bullseye into the basket, a dance party,
/// hide and seek, and, last, Happy filled all the way. [feed] and
/// [nectar] are shelved with nectar ([Shelf.nectar]): left out of
/// [inPlay].
enum Milestone {
  letter(dew: 3, exp: 10),
  warm(dew: 5, exp: 10),
  sow(dew: 5, exp: 15),
  water(dew: 5, exp: 10),
  rake(dew: 10, exp: 15),
  hatch(dew: 10, exp: 20),
  play(dew: 5, exp: 10),
  power(dew: 3, exp: 10),
  catchBall(dew: 5, exp: 10),
  paint(dew: 3, exp: 10),
  grow(dew: 10, exp: 20),
  eat(dew: 5, exp: 10),
  regrow(dew: 5, exp: 10),
  terrace(dew: 5, exp: 15),
  variety(dew: 5, exp: 15),
  move(dew: 3, exp: 10),
  growUp(dew: 15, exp: 30),
  mist(dew: 3, exp: 10),
  trampoline(dew: 5, exp: 15),
  flip(dew: 5, exp: 10),
  nap(dew: 10, exp: 15),
  terrain(dew: 3, exp: 10),
  fly(dew: 15, exp: 30),
  header(dew: 5, exp: 10),
  trim(dew: 5, exp: 15),
  bullseye(dew: 10, exp: 15),
  dance(dew: 5, exp: 15),
  seek(dew: 5, exp: 15),
  happy(dew: 10, exp: 20),
  feed(dew: 3, exp: 10),
  nectar(dew: 3, exp: 10);

  const Milestone({required this.dew, required this.exp});

  /// The dewdrops it pays when collected.
  final int dew;

  /// The milestones a player is shown, in order: every one but those
  /// shelved with nectar ([Shelf.nectar]).
  static List<Milestone> get inPlay => [
    for (final m in values)
      if (!Shelf.nectar || !const {feed, nectar}.contains(m)) m,
  ];

  /// The milestones before [trampoline], whose rewards alone (with what
  /// the cheaper seed leaves of a first jar's dew) pay for it.
  static List<Milestone> get beforeTrampoline =>
      inPlay.takeWhile((m) => m != trampoline).toList();

  /// What the milestones before [trampoline] pay in all.
  static int get trampolineBudget =>
      beforeTrampoline.fold(0, (sum, m) => sum + m.dew);

  /// The exp it gives when collected.
  final int exp;

  /// The milestone [earning] crosses off, if any: most are done by
  /// something that pays.
  static Milestone? forEarning(Earning earning) => switch (earning) {
    Earning.hatch => hatch,
    Earning.water => water,
    Earning.feed => feed,
    Earning.sprout => water,
    Earning.grown => grow,
    Earning.raked => rake,
    Earning.critterGrew => growUp,
    Earning.trimmed => trim,
    Earning.misted => mist,
    _ => null,
  };

  /// The milestones already true of a jar as it opens (one closed mid-way):
  /// its [plants], [nursery], whether a thing's [built], and which plots
  /// are up past the front terrace ([upperPlots]) and whether any patch has
  /// a ground laid other than moss ([terrained]).
  static Set<Milestone> trueIn({
    required ContentRegistry content,
    required List<Plant> plants,
    required Nursery? nursery,
    required bool built,
    Set<String> upperPlots = const {},
    bool terrained = false,
  }) {
    final grownPlants = plants.where(
      (p) => p.stage >= content.plant(p.type).stages.length - 1,
    );
    final sprouted = plants.where((p) => p.sowing == null).length;
    final sown = plants.where(
      (p) => p.sowing == null || p.sowing! >= Sowing.total,
    );
    final kinds = {for (final p in sown) p.type};
    final bugs = nursery?.critters ?? const <Nursling>[];
    bool past(Nursling n, int stage) {
      final kind = content.critter(n.kind);
      return n.stage > kind.firstAfterEgg + stage - 1;
    }

    return {
      if (bugs.any((n) => n.letter == null)) letter,
      if (bugs.any((n) => n.warmed > 0 || past(n, 0))) warm,
      if (bugs.any((n) => past(n, 0))) hatch,
      if (sown.isNotEmpty) sow,
      if (sprouted > 0) water,
      if (grownPlants.isNotEmpty) grow,
      if (kinds.length >= 2) variety,
      if (bugs.any((n) => n.nappedAt != null)) nap,
      if (bugs.any((n) => n.seekAt != null)) seek,
      if (bugs.any((n) => past(n, 0) && n.fedUntil != null)) eat,
      if (plants.any((p) => p.mistedAt != null)) mist,
      if (built) trampoline,
      if (bugs.any((n) => past(n, 1))) growUp,
      if (bugs.any((n) => past(n, 2))) fly,
      if (bugs.any((n) => past(n, 0) && n.stats.full(Stat.happy))) happy,
      if (sown.any((p) => upperPlots.contains(p.plot))) terrace,
      if (plants.any((p) => p.color != 0)) paint,
      if (terrained) terrain,
    };
  }

  /// Whether it's a bug growing up a stage: a quest only once the bug's
  /// ready (or [short] of a stat), and out of the way while it grows
  /// (`QuestQueue.showing`).
  bool get isGrowing => this == growUp || this == fly;

  /// What to do, naming the first bug ([bug]) once it has a name and the
  /// egg's [food] (a plant's name). With [short], the stat a bug needs more
  /// of before it can grow up, it's to fill that.
  String titleFor(String? bug, {String food = 'food', Stat? short}) =>
      switch (this) {
        _ when short != null => 'Make ${bug ?? 'your bug'} ${short.more}',
        letter => "Read Scout's letter",
        sow => 'Plant ${food.toLowerCase()} for your egg',
        water => 'Wake the seed',
        rake => 'Tidy up the moss',
        trampoline => 'Get a trampoline',
        warm => 'Warm your egg',
        hatch => 'Hatch your egg',
        play => 'Play ball with ${bug ?? 'your bug'}',
        grow => 'Grow a plant all the way up',
        eat => 'Watch ${bug ?? 'your bug'} eat',
        regrow => 'Water a nibbled plant',
        variety => 'Plant a new kind',
        move => 'Move a plant',
        power => 'Throw a full-power ball',
        catchBall => 'Catch the ball in the air',
        flip => 'Flip on the trampoline',
        nap => 'Tuck ${bug ?? 'your bug'} in',
        seek => 'Find ${bug ?? 'your bug'} three times',
        feed => 'Feed ${bug ?? 'your bug'} nectar',
        mist => 'Mist a grown plant',
        nectar => 'Pick nectar',
        growUp => "${bug ?? 'Your bug'}'s ready to grow up!",
        paint => "Change a plant's color",
        terrain => 'Change the ground',
        trim => 'Give a plant a trim',
        terrace => 'Plant on the middle terrace',
        fly => 'Help ${bug ?? 'your bug'} take flight',
        header => 'Get a header',
        bullseye => 'Fling leaves into the basket',
        dance => 'Throw a dance party',
        happy => 'Make ${bug ?? 'your bug'} as happy as can be',
      };

  /// How to do it, in a few words.
  String hintFor(String? bug, {String food = 'food', Stat? short}) =>
      switch (this) {
        _ when short != null => switch (short) {
          Stat.happy => 'Play ball together',
          Stat.cozy => 'Tuck it in for a nap',
          Stat.friends => 'Play hide and seek',
        },
        letter => 'Tap the letter on your egg',
        sow => 'Tap Shop and pick ${food.toLowerCase()}',
        water => 'Tap Water, then the seed',
        rake => 'Rake the leaves into a pile, then fling it',
        trampoline => 'Open the shop, then pick it under Items',
        warm => 'Hold a finger on the egg',
        hatch => 'Keep it warm till it hatches',
        play => 'Get a ball in the shop, then throw it',
        grow => "Water it each time it's dry",
        eat => 'Grown plants feed hungry bugs',
        regrow => 'Water a plant with bites out of it',
        variety => "Tap Shop and pick one you haven't planted",
        move => 'Tap Move, then drag a plant',
        power => 'Pull the ball back till its ring is full',
        catchBall => 'Hold the ball as it flies back',
        flip => 'Tap it, then Bounce',
        nap => 'Get a bed, then tap it',
        seek => 'Play hide and seek',
        feed => 'Tap Feed, then ${bug ?? 'your bug'}',
        mist => 'Tap Mist, then spray a plant all over',
        nectar => 'Tap the gold drop over a grown plant',
        growUp => 'Tap it while it glows',
        paint => 'Tap Paint, then a plant',
        terrain => 'Tap Terrain, then the moss',
        trim => 'Saw across its dotted line',
        terrace => 'Tap Shop and pick a spot up the steps',
        fly => 'Tap it while it glows',
        header => 'Throw hard and high',
        bullseye => 'Pile the leaves past the line, then fling',
        dance => 'Get the boombox, then tap it',
        happy => 'Fill its Happy all the way',
      };

  /// How to do it, step by step: what the card's help shows when it's
  /// tapped before it's done.
  List<String> stepsFor(String? bug, {String food = 'food', Stat? short}) {
    final who = bug ?? 'your bug';
    final plant = food.toLowerCase();
    if (short != null) {
      return [
        '$who needs to be ${short.more} before it can grow up.',
        switch (short) {
          Stat.happy =>
            'Play ball with it, or steer it on the trampoline as it bounces.',
          Stat.cozy =>
            'Get a bed in the shop, under Items. When $who is sleepy, pull '
                'the covers back, then tuck it in.',
          Stat.friends =>
            'Play hide and seek, or throw a dance party with the boombox.',
        },
        "Tap $who to see how it's doing.",
      ];
    }
    return switch (this) {
      letter => [
        'Scout left a letter tied to your egg.',
        'Tap the letter to read it.',
      ],
      sow => [
        'Your egg will hatch hungry, and it loves $plant.',
        'Tap Shop, the market stall on the tool bar, and pick $plant.',
        'Tap a glowing spot on the moss, then tap it again to plant there.',
        'Tap the spot to dig the hole, then tap the seed bag to drop '
            'the seed in. It pats itself down.',
      ],
      water => [
        'Tap Water to pick up the can.',
        'Tap the glowing seed to water it, and watch it sprout.',
      ],
      rake => [
        "Wait for a breeze to blow some leaves in. It won't be long.",
        'Tap Rake, then drag across the moss to pull the leaves along.',
        'Bring every leaf together into one pile. It glows gold once '
            "they're all in.",
        'Then drag through the pile to fling it away. Fling it up and '
            'it sails out the window.',
      ],
      trampoline => [
        'Tap Shop (or the dewdrops up top) to open the shop.',
        'Pick the trampoline under Items.',
        'Tap a spot, then tap it again to set it there.',
        'The carpenter ants come up the ladder and build it.',
      ],
      warm => [
        'When the egg glows and hops about, it wants warming.',
        'Hold a finger on the egg until its ring fills all the way.',
      ],
      hatch => [
        'Hold a finger on the egg until its ring fills all the way.',
        'Let it rest a moment while it says it\'s toasty, then warm it '
            'again.',
        'Three warmings and it hatches. Then give your baby a name.',
      ],
      play => [
        'Tap Shop (or the dewdrops up top) to open the shop, and buy '
            'the ball under Items.',
        'Touch the ball and pull back, away from where you want it to '
            'go. The farther you pull, the farther it flies. Let go to '
            'throw it.',
        '$who runs over and kicks it back. Catch it before it stops '
            'rolling and throw it again.',
        'Three returns make $who happier.',
      ],
      grow => [
        'A plant grows only while its soil is wet.',
        'Each time a plant is dry, tap Water, then the plant. Tap a '
            'plant to see how far it has to go.',
        'Keep watering until it grows all the way up.',
      ],
      eat => [
        'Bugs grow by eating. Each kind loves its own plants.',
        'Once a plant $who eats is grown, a hungry $who walks over '
            'for a bite by itself.',
      ],
      regrow => [
        'A plant with bites out of it wants water.',
        'Tap Water, then the plant. Its bites grow back while its soil '
            'is wet.',
      ],
      variety => [
        'Bugs like more than one plant, and a jar holds only two of a '
            'kind.',
        "Tap Shop and pick a kind you haven't planted yet.",
        'Plant it, then water it to wake the seed.',
      ],
      move => [
        'Tap Move, the four arrows on the tool bar.',
        'Drag a plant to a glowing spot and let go to plant it there.',
      ],
      power => [
        'Touch the ball and pull back. Its ring fills as you pull.',
        'Pull till the ring is full and flashing, then let go. '
            'It flies its farthest.',
      ],
      catchBall => [
        'Throw the ball, and $who knocks it back.',
        'While it flies back, hold a finger on it to catch it before it '
            'lands.',
      ],
      flip => [
        'Tap the trampoline, then Bounce. $who comes right over.',
        'As $who comes down, press the button on its side to nudge it back to '
            'the middle. Three in a row and it flips.',
      ],
      nap => [
        'Tap Shop (or the dewdrops up top) to open the shop, and get '
            'a bed under Items.',
        'Set it on a spot. The carpenter ants build it.',
        'Tap the bed, then Nap time. $who comes over, sleepy.',
        'Swipe down on the bed to pull the covers back.',
        'Once $who lies down, swipe up to tuck it in.',
      ],
      seek => [
        'Grow a few plants for $who to hide behind.',
        'Once the garden is tended, $who covers its eyes and asks to play. '
            'Tap it, or tap Play on its card.',
        'Find it behind the plants, three rounds in a row.',
      ],
      feed => [
        'Tap Feed. Hungry babies glow.',
        'Tap $who to give it a sip of nectar.',
      ],
      mist => [
        'Grow a plant all the way up first.',
        'Tap Mist, then spray all round a grown plant till its glow turns blue.',
        if (Shelf.nectar)
          'It glows with dew, and pays a dewdrop once a day.'
        else
          'Misted plants make nectar.',
      ],
      nectar => [
        'A grown, misted plant with wet soil makes a drop of nectar.',
        'When a gold drop bobs over it, tap the drop to pick it.',
      ],
      growUp => [
        '${bug ?? 'Your bug'} has eaten well and is ready to grow.',
        'Tap it while it glows, then Grow on its card.',
      ],
      paint => [
        'Tap Paint to get the brush out.',
        'Tap a plant to try its next color. Keep tapping to find a '
            'favorite.',
      ],
      terrain => [
        'Tap Terrain, the round swatch on the tool bar.',
        'Tap a patch of moss to turn it to sand, then pebbles, then moss '
            'again.',
      ],
      trim => [
        'Now and then a grown plant dries out a frond or leaf. It '
            'glows pink.',
        'Tap the shears, then saw back and forth across the dotted '
            'line until it drops.',
      ],
      terrace => [
        'Each new caretaker level opens more of the planter.',
        'Tap Shop and pick a plant.',
        'Tap a glowing spot on the middle terrace, up the steps, then tap '
            'it again to plant there.',
      ],
      fly => [
        '${bug ?? 'Your bug'} is ready to grow all the way up.',
        'Tap it while it glows, then Grow on its card.',
        'Then watch it take its first flight.',
      ],
      header => [
        'Pull the ball back till its ring is nearly full.',
        'Let go. The harder the throw, the likelier $who heads it '
            'back.',
      ],
      bullseye => [
        'Tap Rake and pull all the leaves into one pile.',
        'Pull the pile past the dashed line on the front terrace. It '
            'glows gold, and a basket is lowered outside the window.',
        'Fling the pile up, out the window, right into the basket.',
        "Missed? More leaves blow in soon. Try again.",
      ],
      dance => [
        'Tap Shop (or the dewdrops up top) to open the shop, and get the '
            'boombox under Items.',
        'Pick a spot. The carpenter ants carry it in.',
        'Tap the boombox and pick a CD. $who comes over to dance.',
        'Dancing a whole song makes $who friendlier.',
      ],
      happy => [
        "$who's card shows its Happy as a row of blocks.",
        'Each go on the trampoline and each game of ball fills a block, '
            'once $who has rested since the last.',
        'Fill all five.',
      ],
    };
  }
}

/// The caretaker level, filled by exp: level 1 at none, then each level
/// takes [firstGap] more than the last did, plus [gapStep] (40, 105, 195,
/// 310, ...).
abstract final class Caretaker {
  static const firstGap = 40;
  static const gapStep = 25;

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
    this.aside,
  });

  static const section = 'milestones';

  /// A new player's: nothing done.
  static const fresh = Milestones();

  final Set<Milestone> done;
  final Set<Milestone> claimed;
  final int exp;

  /// A quest that can be done now, up ahead of its turn while [next]
  /// waits on time (`QuestQueue`); null for none. Not saved: it's worked
  /// out as the jar runs.
  final Milestone? aside;

  /// The caretaker level its [exp] reaches.
  int get level => Caretaker.levelOf(exp);

  /// The milestone on show: the one up ahead of its turn ([aside]), else
  /// the [next] in order; null once they're all collected.
  Milestone? get current => aside ?? next;

  /// The first in order not yet collected, or null once they all are.
  Milestone? get next =>
      Milestone.inPlay.where((m) => !claimed.contains(m)).firstOrNull;

  /// Whether [m] has come up: it's on show, or was crossed off or
  /// collected (every one has, once none is left to show).
  bool reached(Milestone m) {
    final on = next;
    return on == null ||
        on.index >= m.index ||
        m == aside ||
        done.contains(m) ||
        claimed.contains(m);
  }

  /// Whether the one on show is crossed off, ready to collect.
  bool get ready => current != null && done.contains(current);

  /// How many are collected.
  int get step => claimed.length;

  /// With [m] crossed off; itself if it already was.
  Milestones did(Milestone m) => done.contains(m)
      ? this
      : Milestones(
          done: {...done, m},
          claimed: claimed,
          exp: exp,
          aside: aside,
        );

  /// With [m] up ahead of its turn, or none (null).
  Milestones withAside(Milestone? m) =>
      Milestones(done: done, claimed: claimed, exp: exp, aside: m);

  /// With [n] more exp, from play rather than a milestone (a bullseye
  /// into the basket).
  Milestones gained(int n) =>
      Milestones(done: done, claimed: claimed, exp: exp + n, aside: aside);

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
      other.aside == aside &&
      other.done.length == done.length &&
      other.done.containsAll(done) &&
      other.claimed.length == claimed.length &&
      other.claimed.containsAll(claimed);

  @override
  int get hashCode => Object.hash(
    exp,
    aside,
    Object.hashAllUnordered(done),
    Object.hashAllUnordered(claimed),
  );
}
