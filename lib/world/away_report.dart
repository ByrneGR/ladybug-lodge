import 'dart:math' as math;

/// What a line of the welcome-back summary is about, for its picture.
enum AwayKind {
  grew,
  grownUp,
  ate,
  played,
  napped,
  built,
  litter,
  readyToGrow,
  readyToHatch,
  water,
  trim,
  scout,
}

/// One line of the summary: what it's about and what it says.
class AwayLine {
  const AwayLine(this.kind, this.text, {this.plant});

  final AwayKind kind;
  final String text;

  /// The plant kind it's about (its id), for its picture.
  final String? plant;

  @override
  String toString() => text;
}

/// A short saying for the summary, with who said it.
class Quote {
  const Quote(this.text, this.by);

  final String text;
  final String by;
}

/// What happened in the jar while the player was away, and what's waiting
/// for them now: the welcome-back summary the jar opens with
/// ([TerrariumGame.welcomeBack]), with a [quote] to send them off.
class AwayReport {
  const AwayReport({
    required this.away,
    required this.happened,
    required this.waiting,
    required this.quote,
  });

  /// How long the jar was closed.
  final Duration away;

  /// What happened while it was: growing, nibbling, playing, building.
  final List<AwayLine> happened;

  /// What's waiting for the player: a bug ready to grow up, an egg ready
  /// to hatch, thirsty plants, a trim.
  final List<AwayLine> waiting;

  final Quote quote;

  /// The least time away that's worth a summary.
  static const least = Duration(minutes: 5);

  /// Whether it's worth showing: away a while ([least]), and something to
  /// tell.
  bool get worthShowing =>
      away >= least && (happened.isNotEmpty || waiting.isNotEmpty);

  /// How long the player was away, said plainly: "a few minutes",
  /// "40 minutes", "an hour", "3 hours", "a day", "4 days".
  static String awayLabel(Duration d) {
    if (d.inMinutes < 15) return 'a few minutes';
    if (d.inMinutes < 60) return '${d.inMinutes ~/ 5 * 5} minutes';
    if (d.inHours < 2) return 'an hour';
    if (d.inHours < 24) return '${d.inHours} hours';
    if (d.inDays < 2) return 'a day';
    return '${d.inDays} days';
  }

  /// The card's subtitle: "You were away 3 hours".
  String get awayLine => 'You were away ${awayLabel(away)}';

  /// [count] of [name]: "Fern", "2 ferns".
  static String counted(String name, int count) =>
      count == 1 ? name : '$count ${name.toLowerCase()}s';

  /// Names joined as said: "Dotty", "Dotty and Pip", "Dotty, Pip and Bo".
  static String joined(List<String> names) => switch (names.length) {
    0 => '',
    1 => names.first,
    _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}',
  };

  /// Plants of a kind that grew a stage (not all the way up).
  static AwayLine grew(String id, String name, int count, {String? stage}) =>
      AwayLine(
        AwayKind.grew,
        count == 1
            ? '$name grew${stage == null ? ' a stage' : ' to $stage'}'
            : '${counted(name, count)} grew',
        plant: id,
      );

  /// Plants of a kind that grew all the way up.
  static AwayLine grownUp(String id, String name, int count) => AwayLine(
    AwayKind.grownUp,
    '${counted(name, count)} grew all the way up!',
    plant: id,
  );

  /// Bugs that ate [bites] bites between them.
  static AwayLine ate(List<String> bugs, int bites) => AwayLine(
    AwayKind.ate,
    '${joined(bugs)} had ${bites == 1 ? 'a nibble' : '$bites nibbles'}',
  );

  /// Bugs that played on [thing] and got happier.
  static AwayLine played(List<String> bugs, String thing) => AwayLine(
    AwayKind.played,
    '${joined(bugs)} bounced on the ${thing.toLowerCase()}',
  );

  /// Bugs that napped and got cozier.
  static AwayLine napped(List<String> bugs) =>
      AwayLine(AwayKind.napped, '${joined(bugs)} had a cozy nap');

  /// A thing the ants finished building.
  static AwayLine built(String thing) => AwayLine(
    AwayKind.built,
    'The carpenter ants finished the ${thing.toLowerCase()}',
  );

  static const litter = AwayLine(
    AwayKind.litter,
    'A breeze blew some leaves in',
  );

  /// A bug ready to grow up, waiting for its tap.
  static AwayLine readyToGrow(String bug) =>
      AwayLine(AwayKind.readyToGrow, '$bug is ready to grow up!');

  /// Eggs ready to hatch.
  static AwayLine readyToHatch(int count) => AwayLine(
    AwayKind.readyToHatch,
    count == 1
        ? 'An egg is ready to hatch!'
        : '$count eggs are ready to hatch!',
  );

  /// Scout brought an egg while the jar was closed (`Deliveries`).
  static const scoutCame = AwayLine(
    AwayKind.scout,
    'Scout came by with an egg!',
  );

  /// Scout's note is lying in the jar, unread (`Deliveries.note`).
  static const scoutWrote = AwayLine(
    AwayKind.scout,
    'A letter from Scout is waiting',
  );

  /// Plants that want water: one by name, more by count.
  static AwayLine water(List<({String id, String name})> plants) => AwayLine(
    AwayKind.water,
    plants.length == 1
        ? '${plants.first.name} wants water'
        : '${plants.length} plants want water',
    plant: plants.first.id,
  );

  /// Plants with dried pieces to saw off.
  static AwayLine trim(List<({String id, String name})> plants) => AwayLine(
    AwayKind.trim,
    plants.length == 1
        ? '${plants.first.name} needs a trim'
        : '${plants.length} plants need a trim',
    plant: plants.first.id,
  );

  /// A saying picked by [random].
  static Quote quoteFor(math.Random random) =>
      quotes[random.nextInt(quotes.length)];

  /// The summary's sayings: a few old ones about gardens and small lives,
  /// and some from the jar's own folk.
  static const quotes = [
    Quote('The earth laughs in flowers.', 'Ralph Waldo Emerson'),
    Quote(
      'Adopt the pace of nature: her secret is patience.',
      'Ralph Waldo Emerson',
    ),
    Quote(
      'Heaven is under our feet as well as over our heads.',
      'Henry David Thoreau',
    ),
    Quote('Nature does not hurry, yet everything is accomplished.', 'Lao Tzu'),
    Quote(
      'Look deep into nature, and then you will understand everything '
          'better.',
      'Albert Einstein',
    ),
    Quote('Every small thing grows a little while you sleep.', 'Scout'),
    Quote('Big wings start as tiny wiggles.', 'Scout'),
    Quote('A leaf is a whole world, if you\'re small enough.', 'Scout'),
    Quote('The tiniest lives keep the biggest gardens going.', 'Scout'),
    Quote('Water a little, wait a little, wonder a lot.', 'Scout'),
    Quote('Measure twice, nibble once.', 'Randy'),
    Quote('Good things get built one rung at a time.', 'Randy'),
    Quote('Even a crooked twig holds up something.', 'Chip'),
    Quote('No sprout ever rushed. Not once.', 'Chip'),
    Quote(
      'A ladybug carries her spots wherever she goes, and so do you.',
      'Scout',
    ),
    Quote('Roots before shoots.', 'An old gardener\'s saying'),
    Quote(
      'The caterpillar doesn\'t know it\'s going to fly. It just keeps '
          'eating.',
      'Scout',
    ),
    Quote('Slow and green wins the garden.', 'Chip'),
  ];
}
