import 'package:characters/characters.dart';

import 'critters.dart';
import 'egg_warmth.dart';
import 'letters.dart';
import 'stats.dart';

/// A critter being raised, as saved: which kind, the furthest stage it has
/// reached, and its belly. It grows only while fed: [fedFor] counts the
/// time it has spent with something in its belly since it arrived; once
/// that's enough for its next stage it's [readyToGrow], and grows up when
/// it's tapped ([grownUp]). A hungry critter just waits; nothing is ever
/// lost.
///
/// A kind that [CritterType.hatches] arrives as an egg: it isn't fed, and
/// the player warms it with a finger ([EggWarmth]); once it's had
/// [EggWarmth.warmingsToHatch] warmings ([warmed]) it's [readyToHatch],
/// and it [hatched] (hungry), and grows from there.
class Nursling {
  const Nursling(
    this.kind, {
    this.stage = 0,
    this.fedFor = Duration.zero,
    this.fedUntil,
    this.lasts = bellyTime,
    required this.checkedAt,
    this.arrivedAt,
    this.stats = const Stats(),
    this.jumpedAt,
    this.nappedAt,
    this.seekAt,
    this.name,
    this.warmed = 0,
    this.warmedAt,
    this.letter,
  });

  /// The letter tied to it as an egg, unread ([Letters]); null once it's
  /// read (or it came with none).
  final String? letter;

  /// Its letter read: it's off the egg.
  Nursling letterRead() => Nursling(
    kind,
    stage: stage,
    fedFor: fedFor,
    fedUntil: fedUntil,
    lasts: lasts,
    checkedAt: checkedAt,
    arrivedAt: arrivedAt,
    stats: stats,
    jumpedAt: jumpedAt,
    nappedAt: nappedAt,
    seekAt: seekAt,
    name: name,
    warmed: warmed,
    warmedAt: warmedAt,
  );

  /// The warmings it's had as an egg ([EggWarmth]); saved, so a jar
  /// closed mid-way keeps them.
  final int warmed;

  /// When its last warming landed, in garden time (null if none yet): it
  /// rests toasty for [EggWarmth.restFor] from then.
  final DateTime? warmedAt;

  /// One more warming, landed at [now].
  Nursling warmedOnce(DateTime now) => _with(warmed: warmed + 1, warmedAt: now);

  /// How long it has left to rest toasty at [now] before it wants warming
  /// again ([EggWarmth.restFor] from [warmedAt]); none if it's never been
  /// warmed. A clock set backwards never makes it longer than a whole rest.
  Duration warmRestLeft(DateTime now) {
    final at = warmedAt;
    if (at == null) return Duration.zero;
    final rest = Duration(milliseconds: (EggWarmth.restFor * 1000).round());
    final left = rest - now.difference(at);
    if (left <= Duration.zero) return Duration.zero;
    return left > rest ? rest : left;
  }

  /// What the player named it as it hatched (`critter_names.dart`); null
  /// for one not named yet (an egg, or a bug from before names), which
  /// goes by its kind's name.
  final String? name;

  /// The most characters a name may have.
  static const nameMost = 24;

  /// [raw] as a name: trimmed, at most [nameMost] characters; null if
  /// that leaves nothing.
  static String? cleanName(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return null;
    final chars = trimmed.characters;
    return chars.length <= nameMost
        ? trimmed
        : chars.take(nameMost).toString().trim();
  }

  /// Named [name] ([cleanName]); one that's blank keeps the old name.
  Nursling named(String name) => _with(name: cleanName(name) ?? this.name);

  /// Its stats ([Stats]): a new kid's are low, and they only fill.
  final Stats stats;

  /// When it last had a go on the trampoline; null if it never has.
  final DateTime? jumpedAt;

  /// Whether it's had its rest since its last go, at [now]: [rest] long.
  bool rested(DateTime now, Duration rest) =>
      restLeft(now, rest) == Duration.zero;

  /// How long until it's [rested], at [now].
  Duration restLeft(DateTime now, Duration rest) {
    final last = jumpedAt;
    if (last == null) return Duration.zero;
    final left = last.add(rest).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Had a go at [now] that filled [amount] blocks of [stat].
  Nursling jumped(DateTime now, Stat stat, {double amount = 1}) =>
      _with(stats: stats.adding(stat, amount), jumpedAt: now);

  /// While the jar was closed from [since] to [now], with a thing that
  /// fills [stat] in it and [rest] between goes, it kept having goes by
  /// itself: half of them count ([awayShare]), and at most [awayPerDay] a
  /// day (or part of one). Its last go is then [now], so nothing counts twice.
  Nursling playedAway(DateTime since, DateTime now, Stat stat, Duration rest) {
    final amount = _awayAmount(since, now, rest, jumpedAt);
    if (amount == null) return this;
    return _with(stats: stats.adding(stat, amount), jumpedAt: now);
  }

  /// The blocks goes fill while the jar was closed from [since] to [now],
  /// [rest] apart, the last at [last] ([playedAway], [nappedAway]); null
  /// if there was no time for one.
  static double? _awayAmount(
    DateTime since,
    DateTime now,
    Duration rest,
    DateTime? last,
  ) {
    if (!now.isAfter(since) || rest <= Duration.zero) return null;
    final from = last != null && last.isAfter(since) ? last : since;
    final away = now.difference(from);
    if (away < rest) return null;
    final goes = away.inMicroseconds ~/ rest.inMicroseconds;
    // A block for each day away or part of one.
    final days = (away.inMicroseconds / Duration.microsecondsPerDay).ceil();
    final cap = awayPerDay * days;
    return (goes * awayShare).clamp(0.0, cap);
  }

  /// When it last napped (fell asleep in a bed, or dozed off beside one);
  /// null if it never has.
  final DateTime? nappedAt;

  /// How long until it's had its rest since its last nap, at [now]:
  /// [rest] long.
  Duration napRestLeft(DateTime now, Duration rest) {
    final last = nappedAt;
    if (last == null) return Duration.zero;
    final left = last.add(rest).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Whether it's had its rest since its last nap, at [now].
  bool napRested(DateTime now, Duration rest) =>
      napRestLeft(now, rest) == Duration.zero;

  /// Napped at [now], filling [amount] blocks of [stat] (a bed's): a whole
  /// one tucked in, [dozeShare] dozing off beside it.
  Nursling napped(DateTime now, Stat stat, {double amount = 1}) =>
      _with(stats: stats.adding(stat, amount), nappedAt: now);

  /// The share of a block a nap beside the bed fills, not tucked in.
  static const dozeShare = 0.5;

  /// While the jar was closed, with a bed in it, it kept napping by
  /// itself, as [playedAway] counts goes.
  Nursling nappedAway(DateTime since, DateTime now, Stat stat, Duration rest) {
    final amount = _awayAmount(since, now, rest, nappedAt);
    if (amount == null) return this;
    return _with(stats: stats.adding(stat, amount), nappedAt: now);
  }

  /// The share of goes counted while the jar was closed.
  static const awayShare = 0.5;

  /// When it last finished a game of hide and seek that filled a block
  /// ([sought]); null if it never has.
  final DateTime? seekAt;

  /// How long until it's had its rest since its last game of hide and
  /// seek, [rest] long, at [now].
  Duration seekRestLeft(DateTime now, Duration rest) {
    final last = seekAt;
    if (last == null) return Duration.zero;
    final left = last.add(rest).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Whether it's had its rest since its last game of hide and seek.
  bool seekRested(DateTime now, Duration rest) =>
      seekRestLeft(now, rest) == Duration.zero;

  /// Found every round of a game at [now], filling [amount] blocks of
  /// [stat].
  Nursling sought(DateTime now, Stat stat, {double amount = 1}) =>
      _with(stats: stats.adding(stat, amount), seekAt: now);

  /// The most blocks goes fill a day while the jar is closed.
  static const awayPerDay = 1.0;

  /// Its kind's id ([CritterType.id]).
  final String kind;

  /// The furthest of its kind's stages it has reached (an index).
  final int stage;

  /// How long it has had something in its belly since it arrived.
  final Duration fedFor;

  /// When its belly empties; null if it has never been fed.
  final DateTime? fedUntil;

  /// How long its last feeding fills it for ([fed]): its stage's
  /// [CritterStage.sipTime] for a baby.
  final Duration lasts;

  /// When [fedFor] was last brought up to date ([checked]).
  final DateTime checkedAt;

  /// When it arrived in the jar; null for one saved before eggs did
  /// (`Nursery.settled` counts it as grown).
  final DateTime? arrivedAt;

  /// Whether it's still an egg of [type].
  bool isEggIn(CritterType type) => type.hatches && stage == 0;

  /// Whether it's an egg of [type] that's been warmed enough to hatch.
  bool readyToHatch(CritterType type) =>
      isEggIn(type) && warmed >= EggWarmth.warmingsToHatch;

  /// Hatched at [now]: at the stage after its egg, hungry, growing from
  /// here.
  Nursling hatched(DateTime now) => Nursling(
    kind,
    stage: 1,
    checkedAt: now,
    arrivedAt: arrivedAt ?? now,
    name: name,
  );

  /// How long a feeding lasts when it isn't given its stage's sip.
  static const bellyTime = Duration(hours: 8);

  /// Brought up to [now]: the time it was fed since [checkedAt] is added to
  /// [fedFor]. A clock set backwards adds nothing (it never shrinks); it
  /// just counts from [now] on.
  Nursling checked(DateTime now) {
    final until = fedUntil;
    var add = Duration.zero;
    if (until != null && now.isAfter(checkedAt)) {
      final end = now.isBefore(until) ? now : until;
      if (end.isAfter(checkedAt)) add = end.difference(checkedAt);
    }
    return _with(fedFor: fedFor + add, checkedAt: now);
  }

  /// Fed nectar at [now]: brought up to date, then its belly is full for
  /// [lasts] (a baby's [CritterStage.sipTime]).
  Nursling fed(DateTime now, {Duration lasts = bellyTime}) =>
      checked(now)._with(fedUntil: now.add(lasts), lasts: lasts);

  /// How long a bite of a plant fills a grown bug ([ate]): an hour, so a
  /// bug or two soon eat what one plant grows back and a bigger garden
  /// feeds more of them.
  static const biteFill = Duration(hours: 1);

  /// Grazed a bite of a plant at [at] (`Grazing`): brought up to date,
  /// then its belly is full for [lasts] (its stage's
  /// [CritterStage.mealTime]; a grown bug's [biteFill]). [at] may be in
  /// the past (a bite while the jar was closed); it never counts fed time
  /// twice.
  Nursling ate(DateTime at, {Duration lasts = biteFill}) {
    final now = at.isAfter(checkedAt) ? at : checkedAt;
    return checked(now)._with(fedUntil: at.add(lasts), lasts: lasts);
  }

  /// How full its belly is at [now], from 0 (empty) to 1 (just fed).
  double belly(DateTime now) {
    final until = fedUntil;
    if (until == null || !until.isAfter(now)) return 0;
    final left = until.difference(now).inMicroseconds;
    return (left / lasts.inMicroseconds).clamp(0.0, 1.0);
  }

  /// Whether its belly is empty at [now] (so it isn't growing).
  bool hungry(DateTime now) => belly(now) == 0;

  /// Whether it's too full for more at [now]: it takes a sip only once
  /// the last has run out, so each stage takes its [CritterStage.sips].
  bool full(DateTime now) => !hungry(now);

  /// How far through its stage's sips it is at [now]: how many are done
  /// and how far the one it's on has gone (0 to 1, from its fed time), as
  /// the card's slots show them. Null for an egg or a stage that doesn't
  /// sip.
  (int, double)? sipsIn(CritterType type, DateTime now) {
    if (isEggIn(type)) return null;
    final at = stageIn(type);
    final sip = type.stages[at].sipTime;
    if (sip == null || sip == Duration.zero) return null;
    final start = type.startOf(at);
    final into = (checked(now).fedFor - start).inMicroseconds;
    if (into <= 0) return (0, 0.0);
    final done = into ~/ sip.inMicroseconds;
    final sips = type.stages[at].sips;
    if (done >= sips) return (sips, 0.0);
    return (done, (into - done * sip.inMicroseconds) / sip.inMicroseconds);
  }

  /// The stage of [type] it's at: the furthest it has grown up to
  /// ([grownUp]). An egg stays an egg until it [hatched].
  int stageIn(CritterType type) {
    if (isEggIn(type)) return 0;
    return stage.clamp(0, type.stages.length - 1);
  }

  /// Whether it's ready to grow into its next stage of [type]: fed long
  /// enough ([CritterType.stageAt]) with its stage's stats met. It waits,
  /// glowing, until it's tapped ([grownUp]), as v1's bugs did.
  bool readyToGrow(CritterType type) {
    if (isEggIn(type)) return false;
    final at = stageIn(type);
    if (at >= type.stages.length - 1) return false;
    return type.stageAt(fedFor) > at && stats.meets(type.stages[at].needs);
  }

  /// Grown up into its next stage of [type], if it's [readyToGrow]; one
  /// stage at a time. Each stage earns its own growth: fed time past what
  /// its last stage took (fed on while it waited on its stats, the last
  /// meal's leftover) doesn't carry over, so it starts the new stage from
  /// its start ([CritterType.startOf]), and hungry, its belly emptied as of
  /// [checkedAt], to eat that stage's meals (the grown one is fed by the
  /// game as it arrives). Bring it up to date ([checked]) first.
  Nursling grownUp(CritterType type) {
    if (!readyToGrow(type)) return this;
    final next = stageIn(type) + 1;
    final start = type.startOf(next);
    return _with(
      stage: next,
      fedFor: fedFor > start ? start : fedFor,
      fedUntil: fedUntil == null ? null : checkedAt,
    );
  }

  /// The stats it still needs to grow out of the stage it's at in [type]:
  /// none if it has them (or it's grown).
  Map<Stat, int> needsIn(CritterType type) {
    final at = stageIn(type);
    if (at >= type.stages.length - 1) return const {};
    return stats.missing(type.stages[at].needs);
  }

  /// How much longer it has to be fed to grow into its next stage of
  /// [type]; null if it's an egg or grown.
  Duration? toGrowIn(CritterType type) {
    final at = stageIn(type);
    if (isEggIn(type) || at >= type.stages.length - 1) return null;
    final left = type.startOf(at + 1) - fedFor;
    return left.isNegative ? Duration.zero : left;
  }

  Nursling _with({
    int? stage,
    Duration? fedFor,
    DateTime? fedUntil,
    Duration? lasts,
    DateTime? checkedAt,
    Stats? stats,
    DateTime? jumpedAt,
    DateTime? nappedAt,
    DateTime? seekAt,
    String? name,
    int? warmed,
    DateTime? warmedAt,
  }) => Nursling(
    kind,
    stage: stage ?? this.stage,
    fedFor: fedFor ?? this.fedFor,
    fedUntil: fedUntil ?? this.fedUntil,
    lasts: lasts ?? this.lasts,
    checkedAt: checkedAt ?? this.checkedAt,
    arrivedAt: arrivedAt,
    stats: stats ?? this.stats,
    jumpedAt: jumpedAt ?? this.jumpedAt,
    nappedAt: nappedAt ?? this.nappedAt,
    seekAt: seekAt ?? this.seekAt,
    name: name ?? this.name,
    warmed: warmed ?? this.warmed,
    warmedAt: warmedAt ?? this.warmedAt,
    letter: letter,
  );

  static Nursling? _fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'], stage = json['stage'] ?? 0;
    final fedFor = json['fedFor'] ?? 0;
    if (kind is! String || stage is! int || stage < 0) return null;
    if (fedFor is! num || fedFor < 0) return null;
    final checked = _time(json['checkedAt']);
    if (checked == null) return null;
    final until = json['fedUntil'];
    final fedUntil = until == null ? null : _time(until);
    if (until != null && fedUntil == null) return null;
    final arrived = json['arrivedAt'];
    final arrivedAt = arrived == null ? null : _time(arrived);
    if (arrived != null && arrivedAt == null) return null;
    final lasts = json['lasts'];
    return Nursling(
      kind,
      stage: stage,
      fedFor: Duration(milliseconds: (fedFor * 1000).round()),
      fedUntil: fedUntil,
      lasts: lasts is num && lasts > 0
          ? Duration(milliseconds: (lasts * 1000).round())
          : bellyTime,
      checkedAt: checked,
      arrivedAt: arrivedAt,
      // A bug saved before stats starts a new kid's; a last go it can't
      // read is none.
      stats: Stats.fromJson(json['stats']),
      jumpedAt: _time(json['jumpedAt']),
      nappedAt: _time(json['nappedAt']),
      seekAt: _time(json['seekAt']),
      // A name it can't read is none: it goes by its kind's.
      name: switch (json['name']) {
        final String n => cleanName(n),
        _ => null,
      },
      // Warmings it can't read are none.
      warmed: switch (json['warmed']) {
        final int w when w > 0 => w,
        _ => 0,
      },
      // A time it can't read is none: it wants warming now.
      warmedAt: switch (json['warmedAt']) {
        final String t => DateTime.tryParse(t),
        _ => null,
      },
      letter: switch (json['letter']) {
        final String l => l,
        _ => null,
      },
    );
  }

  static DateTime? _time(Object? json) =>
      json is String ? DateTime.tryParse(json) : null;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'stage': stage,
    'fedFor': fedFor.inMilliseconds / 1000,
    if (fedUntil case final t?) 'fedUntil': t.toUtc().toIso8601String(),
    if (lasts != bellyTime) 'lasts': lasts.inMilliseconds / 1000,
    'checkedAt': checkedAt.toUtc().toIso8601String(),
    if (arrivedAt case final t?) 'arrivedAt': t.toUtc().toIso8601String(),
    'stats': stats.toJson(),
    if (jumpedAt case final t?) 'jumpedAt': t.toUtc().toIso8601String(),
    if (nappedAt case final t?) 'nappedAt': t.toUtc().toIso8601String(),
    if (seekAt case final t?) 'seekAt': t.toUtc().toIso8601String(),
    'name': ?name,
    if (warmed > 0) 'warmed': warmed,
    if (warmedAt case final t?) 'warmedAt': t.toUtc().toIso8601String(),
    'letter': ?letter,
  };
}

/// The critters being raised in the jar, as saved under the save's
/// [section].
class Nursery {
  const Nursery(this.critters);

  final List<Nursling> critters;

  /// The save's section for it (`SaveStore`).
  static const section = 'nursery';

  /// A first jar: one ladybug's egg, just arrived with Scout's letter
  /// ([Letters.scout]), so the first thing to do is read it, then hatch
  /// the egg and grow its food.
  factory Nursery.starting(DateTime now) => Nursery([
    Nursling('ladybug', checkedAt: now, arrivedAt: now, letter: Letters.scout),
  ]);

  /// The saved nursery, or null if there's none or it can't be read (a
  /// first jar then starts as [Nursery.starting]). A critter that can't be
  /// read is skipped; if every one is, the nursery can't be read. An empty
  /// list is an empty nursery. Never throws.
  static Nursery? fromJson(Map<String, Object?> json) {
    final list = json['critters'];
    if (list is! List) return null;
    final critters = [for (final c in list) ?Nursling._fromJson(c)];
    if (critters.isEmpty && list.isNotEmpty) return null;
    return Nursery(critters);
  }

  Map<String, Object?> toJson() => {
    'critters': [for (final c in critters) c.toJson()],
  };

  /// The critters whose kind [kindOf] knows, each at a stage it has. One
  /// saved before eggs (no `arrivedAt`) of a kind that now [hatches] is
  /// grown: back then the ladybug had no other stage.
  Nursery settled(CritterType? Function(String id) kindOf) => Nursery([
    for (final c in critters)
      if (kindOf(c.kind) case final type?)
        Nursling(
          c.kind,
          stage: c.arrivedAt == null && type.hatches
              ? type.stages.length - 1
              : c.stage.clamp(0, type.stages.length - 1),
          fedFor: c.fedFor,
          fedUntil: c.fedUntil,
          lasts: c.lasts,
          checkedAt: c.checkedAt,
          arrivedAt: c.arrivedAt,
          stats: c.stats,
          jumpedAt: c.jumpedAt,
          nappedAt: c.nappedAt,
          seekAt: c.seekAt,
          name: c.name,
          warmed: c.warmed,
          warmedAt: c.warmedAt,
          letter: c.letter,
        ),
  ]);
}
