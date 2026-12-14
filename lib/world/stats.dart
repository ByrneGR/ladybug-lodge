/// One of a bug's stats: rows of blocks on its card that start low (a new
/// kid) and only ever fill. Things in the jar fill them (the trampoline,
/// [happy]), and growing up takes enough of them (`CritterStage.needs`).
enum Stat {
  happy('Happy', 'happier'),
  friends('Friends', 'friendlier'),
  cozy('Cozy', 'cozier');

  const Stat(this.label, this.more);

  /// What the player calls it.
  final String label;

  /// It, a block up: "happier".
  final String more;
}

/// A bug's [Stat]s, each in blocks (fractional: a block partly filled),
/// from [start] to [most]. They only fill.
class Stats {
  const Stats({this.happy = start, this.friends = start, this.cozy = start});

  /// Where a new kid starts: a block in each.
  static const start = 1.0;

  /// How many blocks a row holds.
  static const most = 5;

  final double happy;
  final double friends;
  final double cozy;

  /// [stat]'s blocks, partly filled included.
  double of(Stat stat) => switch (stat) {
    Stat.happy => happy,
    Stat.friends => friends,
    Stat.cozy => cozy,
  };

  /// [stat]'s whole blocks.
  int blocks(Stat stat) => of(stat).floor();

  /// Whether [stat]'s row is full.
  bool full(Stat stat) => of(stat) >= most;

  /// With [amount] blocks more of [stat], never past [most].
  Stats adding(Stat stat, double amount) {
    final to = (of(stat) + amount).clamp(start, most.toDouble());
    return Stats(
      happy: stat == Stat.happy ? to : happy,
      friends: stat == Stat.friends ? to : friends,
      cozy: stat == Stat.cozy ? to : cozy,
    );
  }

  /// Whether it has at least [needs] whole blocks of each.
  bool meets(Map<Stat, int> needs) =>
      needs.entries.every((e) => blocks(e.key) >= e.value);

  /// What's still missing of [needs], in whole blocks: none if [meets].
  Map<Stat, int> missing(Map<Stat, int> needs) => {
    for (final e in needs.entries)
      if (blocks(e.key) < e.value) e.key: e.value - blocks(e.key),
  };

  /// The saved stats; any it can't read start at [start].
  factory Stats.fromJson(Object? json) {
    double read(String key) => switch (json is Map ? json[key] : null) {
      final num n when n.isFinite => n.toDouble().clamp(start, most.toDouble()),
      _ => start,
    };
    return Stats(
      happy: read('happy'),
      friends: read('friends'),
      cozy: read('cozy'),
    );
  }

  Map<String, Object?> toJson() => {
    'happy': happy,
    'friends': friends,
    'cozy': cozy,
  };

  /// Reads a manifest's `needs` (`{"happy": 3}`).
  static Map<Stat, int> needsFromJson(Object? json) {
    if (json == null) return const {};
    if (json is! Map) throw const FormatException('needs must be an object');
    final byName = Stat.values.asNameMap();
    return {
      for (final e in json.entries)
        byName[e.key] ?? (throw FormatException('no stat "${e.key}"')):
            (e.value as num).toInt(),
    };
  }
}
