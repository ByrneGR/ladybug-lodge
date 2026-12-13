import 'critters.dart';

/// A critter being raised, as saved: which kind, the furthest stage it has
/// reached, and its belly. It grows only while fed: [fedFor] counts the
/// time it has spent with something in its belly since it arrived, and
/// its stage is that much growing ([stageIn]). A hungry critter just
/// waits; nothing is ever lost.
///
/// A kind that [CritterType.hatches] arrives as an egg: it isn't fed, and
/// once it's waited its egg's `growTime` since [arrivedAt] it's
/// [readyToHatch]; tapped then, it [hatched] (hungry), and grows from
/// there.
class Nursling {
  const Nursling(
    this.kind, {
    this.stage = 0,
    this.fedFor = Duration.zero,
    this.fedUntil,
    required this.checkedAt,
    this.arrivedAt,
  });

  /// Its kind's id ([CritterType.id]).
  final String kind;

  /// The furthest of its kind's stages it has reached (an index).
  final int stage;

  /// How long it has had something in its belly since it arrived.
  final Duration fedFor;

  /// When its belly empties; null if it has never been fed.
  final DateTime? fedUntil;

  /// When [fedFor] was last brought up to date ([checked]).
  final DateTime checkedAt;

  /// When it arrived in the jar; null for one saved before eggs did
  /// (`Nursery.settled` counts it as grown).
  final DateTime? arrivedAt;

  /// Whether it's still an egg of [type].
  bool isEggIn(CritterType type) => type.hatches && stage == 0;

  /// Whether it's an egg of [type] that has waited long enough to hatch
  /// at [now].
  bool readyToHatch(CritterType type, DateTime now) {
    if (!isEggIn(type)) return false;
    final since = arrivedAt ?? checkedAt;
    return now.difference(since) >= type.stages.first.growTime!;
  }

  /// Hatched at [now]: at the stage after its egg, hungry, growing from
  /// here.
  Nursling hatched(DateTime now) =>
      Nursling(kind, stage: 1, checkedAt: now, arrivedAt: arrivedAt ?? now);

  /// How long one feeding of nectar lasts.
  static const bellyTime = Duration(hours: 8);

  /// How full its belly has to be for it not to want more.
  static const fullShare = 0.75;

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

  /// Fed nectar at [now]: brought up to date, then its belly is full.
  Nursling fed(DateTime now) =>
      checked(now)._with(fedUntil: now.add(bellyTime));

  /// How full its belly is at [now], from 0 (empty) to 1 (just fed).
  double belly(DateTime now) {
    final until = fedUntil;
    if (until == null || !until.isAfter(now)) return 0;
    final left = until.difference(now).inMicroseconds;
    return (left / bellyTime.inMicroseconds).clamp(0.0, 1.0);
  }

  /// Whether its belly is empty at [now] (so it isn't growing).
  bool hungry(DateTime now) => belly(now) == 0;

  /// Whether it's too full for more at [now].
  bool full(DateTime now) => belly(now) >= fullShare;

  /// The stage of [type] it's at: as far as its fed time has grown it
  /// ([CritterType.stageAt]), never below the furthest it reached. An egg
  /// stays an egg until it [hatched].
  int stageIn(CritterType type) {
    if (isEggIn(type)) return 0;
    final grown = type.stageAt(fedFor);
    final last = type.stages.length - 1;
    return (grown > stage ? grown : stage).clamp(0, last);
  }

  /// How much longer it has to be fed to grow into its next stage of
  /// [type]; null if it's an egg or grown.
  Duration? toGrowIn(CritterType type) {
    final at = stageIn(type);
    if (isEggIn(type) || at >= type.stages.length - 1) return null;
    var need = Duration.zero;
    for (var i = type.firstAfterEgg; i <= at; i++) {
      need += type.stages[i].growTime!;
    }
    final left = need - fedFor;
    return left.isNegative ? Duration.zero : left;
  }

  /// With its [stage] set to the one it has grown to in [type].
  Nursling grownIn(CritterType type) => _with(stage: stageIn(type));

  Nursling _with({
    int? stage,
    Duration? fedFor,
    DateTime? fedUntil,
    DateTime? checkedAt,
  }) => Nursling(
    kind,
    stage: stage ?? this.stage,
    fedFor: fedFor ?? this.fedFor,
    fedUntil: fedUntil ?? this.fedUntil,
    checkedAt: checkedAt ?? this.checkedAt,
    arrivedAt: arrivedAt,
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
    return Nursling(
      kind,
      stage: stage,
      fedFor: Duration(milliseconds: (fedFor * 1000).round()),
      fedUntil: fedUntil,
      checkedAt: checked,
      arrivedAt: arrivedAt,
    );
  }

  static DateTime? _time(Object? json) =>
      json is String ? DateTime.tryParse(json) : null;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'stage': stage,
    'fedFor': fedFor.inMilliseconds / 1000,
    if (fedUntil case final t?) 'fedUntil': t.toUtc().toIso8601String(),
    'checkedAt': checkedAt.toUtc().toIso8601String(),
    if (arrivedAt case final t?) 'arrivedAt': t.toUtc().toIso8601String(),
  };
}

/// The critters being raised in the jar, as saved under the save's
/// [section].
class Nursery {
  const Nursery(this.critters);

  final List<Nursling> critters;

  /// The save's section for it (`SaveStore`).
  static const section = 'nursery';

  /// A first jar: one ladybug's egg, just arrived, so the first thing to
  /// do is hatch it, then feed it and watch it grow up.
  factory Nursery.starting(DateTime now) =>
      Nursery([Nursling('ladybug', checkedAt: now, arrivedAt: now)]);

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
          checkedAt: c.checkedAt,
          arrivedAt: c.arrivedAt,
        ),
  ]);
}
