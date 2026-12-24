import 'dart:math' as math;
import 'dart:ui';

import '../content/content.dart';
import 'build_story.dart';
import 'build_visit.dart';
import 'headlamp.dart';
import 'headlamp_spots.dart';
import 'milestones.dart';
import 'moss_bed.dart';
import 'plants.dart';
import 'stats.dart';

/// A kind of thing for the jar: not a plant or a bug, just something that
/// stands on a plot (the trampoline, the bed). Read from its manifest in
/// `assets/content/things/`: its canvas ([size], [foot] where it stands on
/// its plot), its [shadow], its [frames] side by side on its sheet, where
/// a bug's feet land on it if it bounces ([bounce]), the stat it fills
/// ([fills]), how long a bug rests between goes ([rest]) and how long the
/// carpenter ants take to build it ([buildTime]), through its
/// [buildFrames], and what they do building it ([story]).
class ThingKind implements Placeable, WallBound {
  const ThingKind({
    required this.id,
    required this.name,
    required this.size,
    required this.foot,
    required this.shadow,
    required this.frames,
    this.bounce,
    required this.fills,
    required this.rest,
    this.buildTime = Duration.zero,
    this.delivered = false,
    this.price,
    this.story,
    this.nap,
    this.music,
    this.againstWall = false,
    this.playable = true,
    this.pool,
    this.quests = const [],
  });

  factory ThingKind.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final fills = Stat.values.asNameMap()[json.string('fills')];
    if (fills == null) throw FormatException('no stat "${map['fills']}"');
    final frames = [for (final f in json.list('frames')) f! as String];
    if (frames.isEmpty || frames.first != 'rest') {
      throw FormatException('frames must start with rest: $frames');
    }
    return ThingKind(
      id: json.string('id'),
      name: json.string('name'),
      size: json.size('size'),
      foot: json.offset('foot'),
      shadow: FootShadow.fromJson(json.object('shadow').map),
      frames: frames,
      bounce: map['bounce'] == null ? null : json.offset('bounce'),
      fills: fills,
      rest: Duration(seconds: (json.number('restMinutes') * 60).round()),
      buildTime: Duration(
        seconds: (json.number('buildMinutes', 0) * 60).round(),
      ),
      delivered: map['delivered'] == true,
      price: switch (map['price']) {
        final num p => p.round(),
        _ => null,
      },
      story: switch (map['story']) {
        final Map<String, Object?> s => BuildStory.fromJson(s),
        _ => null,
      },
      nap: switch (map['nap']) {
        final Map<String, Object?> n => BedNap.fromJson(n),
        _ => null,
      },
      music: switch (map['music']) {
        final Map<String, Object?> m => (notes: Json(m).offset('notes')),
        _ => null,
      },
      againstWall: map['againstWall'] == true,
      playable: map['playable'] != false,
      pool: switch (map['pool']) {
        final Map<String, Object?> p => (
          middle: Json(p).offset('middle'),
          half: Json(p).size('half'),
        ),
        _ => null,
      },
      quests: [
        if (map['quests'] case final List<Object?> ids)
          for (final id in ids)
            Milestone.values.asNameMap()[id] ??
                (throw FormatException('no quest "$id"')),
      ],
    );
  }

  /// The quests done with it (its manifest's `quests`), in the order they
  /// come up: getting one queues them (`QuestQueue`).
  final List<Milestone> quests;

  /// Whether it stands only against a terrace wall (the waterfall: its
  /// manifest's `againstWall`), on two plots side by side right under one
  /// (`Plot.wallNext`; `Thing.plot` is the left one), once the terrace
  /// above is open too.
  @override
  final bool againstWall;

  /// Whether bugs play on or in it, so a bug needing the stat it [fills]
  /// wants one (its manifest's `playable`; the waterfall's false till bugs
  /// play in it, `docs/waterfall-plan.md`).
  final bool playable;

  /// Its pool, if it has water bugs keep out of (the waterfall): the
  /// pool's [middle] and half its width and depth, on its canvas. Once it's
  /// flowing, no bug walks to a path node in it (`TerrariumMap.closing`).
  final ({Offset middle, Size half})? pool;

  /// Its frames of running water (`flow0`, ...), looped once it's built
  /// at [flowRate] a second ([flows]); `rest` holds still with Reduce
  /// Motion.
  List<String> get flowFrames => [
    for (final f in frames)
      if (f.startsWith('flow')) f,
  ];

  /// Whether it has running water ([flowFrames]).
  bool get flows => frames.any((f) => f.startsWith('flow'));

  /// How many [flowFrames] it shows a second.
  static const flowRate = 8.0;

  /// The box round its [pool] and its front rim, with its foot at [site]; none if it
  /// has no pool. The carpenter ants go round it leaving.
  Rect? waterAt(Offset site) => switch (pool) {
    final p? => Rect.fromLTRB(
      p.middle.dx - p.half.width - 2,
      p.middle.dy - p.half.height,
      p.middle.dx + p.half.width + 2,
      // Out past the pebbles round its front.
      size.height + 4,
    ).shift(site - foot),
    _ => null,
  };

  /// Whether [at] (on its canvas) is in its [pool], [margin] art pixels
  /// out past its edge.
  bool inPool(Offset at, {double margin = 0}) {
    final p = pool;
    if (p == null) return false;
    final dx = (at.dx - p.middle.dx) / (p.half.width + margin);
    final dy = (at.dy - p.middle.dy) / (p.half.height + margin);
    return dx * dx + dy * dy <= 1;
  }

  /// How it plays music, if it's a boombox (where its notes float up
  /// from, on its canvas); null if it doesn't.
  final ({Offset notes})? music;

  /// Whether it plays CDs ([music]).
  bool get isBoombox => music != null;

  /// How bugs nap in it, if it's a bed ([BedNap]); null if it isn't.
  final BedNap? nap;

  /// Whether bugs nap in it ([nap]).
  bool get isBed => nap != null;

  /// What the carpenter ants do while they build it, beat by beat (its
  /// manifest's `story`, written by `art/pipeline/build_story.py`); none,
  /// they just work their `work` loops at it.
  final BuildStory? story;

  @override
  final String id;

  @override
  final String name;

  @override
  final Size size;

  @override
  final Offset foot;

  /// The shadow it casts on the ground round its foot.
  final FootShadow shadow;

  /// Its frames' names, in its sheet's order, starting with `rest`.
  final List<String> frames;

  /// Where a bug's feet land on it, on its canvas, if it's one bugs
  /// bounce on (the trampoline); null if not (the bed).
  final Offset? bounce;

  /// Whether bugs bounce on it ([bounce]).
  bool get bounces => bounce != null;

  /// How far above its foot a bug's feet land on it, in art pixels (0 if
  /// it doesn't [bounces]).
  double get bounceHeight => bounce == null ? 0 : foot.dy - bounce!.dy;

  /// The stat it fills (a go on the trampoline, a nap in the bed).
  final Stat fills;

  /// How long a bug waits between goes on it.
  final Duration rest;

  /// How long the carpenter ants take to build it, in the garden's time
  /// (its manifest's `buildMinutes`; none, it's ready at once).
  final Duration buildTime;

  /// Whether the carpenter ants bring it in ready-made, as movers, rather
  /// than building it (its manifest's `delivered`: a light thing, the
  /// boombox): placed, it's ready at once, and they carry it in to its
  /// plot, set it down and scamper off (`MoveIn`).
  final bool delivered;

  /// Its frames while it's being built, first to last (`build0`, ...):
  /// its makings in a pile, then more and more of it.
  List<String> get buildFrames => [
    for (final f in frames)
      if (f.startsWith('build')) f,
  ];

  /// Its frame [share] of the way through being built: its build frames
  /// in equal parts, then `rest`.
  String buildFrameAt(double share) {
    final b = buildFrames;
    if (share >= 1 || b.isEmpty) return 'rest';
    return b[(share.clamp(0.0, 1.0) * b.length).floor().clamp(0, b.length - 1)];
  }

  /// What it costs in dewdrops; null, free.
  final int? price;

  /// Its frame [name]'s cell on its sheet (the first, `rest`, if it has
  /// none called that).
  int cellOf(String name) => frames.indexOf(name).clamp(0, frames.length - 1);

  String get sheet => 'things/$id.png';
  String get normal => 'things/${id}_normal.png';
  String get occlusion => 'things/${id}_occlusion.png';
  String get haze => 'things/${id}_haze.png';

  @override
  double get height => foot.dy;

  @override
  String get ghostSprite => sheet;

  /// The patch of moss it takes on its plot: a soil patch's, so the guide
  /// shows the same ovals as for a plant; two plots' in one, for a thing
  /// that takes two ([againstWall]).
  @override
  Size get patchSize => againstWall ? const Size(130, 14) : const Size(52, 14);

  @override
  Offset get patchFoot =>
      againstWall ? const Offset(65, 6) : const Offset(26, 6);
}

/// How bugs nap in a bed (its manifest's `nap`), on its canvas: how long
/// a nap lasts ([napTime]) and how long a sleepy bug waits by it to be
/// tucked in before it dozes off beside it ([sleepyTime]), in the garden's
/// time; where a bug's [mouth] goes on its pillow; its quilt's rows as the
/// game slides them back and up ([cover]); and where a bug climbing in
/// steps onto its mattress ([climbOn]) and lies down ([climbTo]).
class BedNap {
  const BedNap({
    required this.napTime,
    required this.sleepyTime,
    required this.mouth,
    required this.cover,
    required this.climbOn,
    required this.climbTo,
  });

  factory BedNap.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final c = json.object('cover');
    Duration minutes(String key) =>
        Duration(milliseconds: (json.number(key) * 60000).round());
    return BedNap(
      napTime: minutes('napMinutes'),
      sleepyTime: minutes('sleepyMinutes'),
      mouth: json.offset('mouth'),
      cover: (
        top: c.number('top').round(),
        band: c.number('band').round(),
        bottom: c.number('bottom').round(),
        travel: c.number('travel').round(),
      ),
      climbOn: json.offset('climbOn'),
      climbTo: json.offset('climbTo'),
    );
  }

  final Duration napTime, sleepyTime;

  /// Where a bug lying in it has its mouth, on the bed's canvas.
  final Offset mouth;

  /// The quilt's rows on the bed's canvas (`rest`'s): its band's [top] and
  /// how many rows it is ([band]), the row just after its hem ([bottom]),
  /// and how many rows the band slides down, pulled all the way back
  /// ([travel]).
  final ({int top, int band, int bottom, int travel}) cover;

  /// Where a bug climbing in steps onto the mattress, and where it lies
  /// down, its feet on the bed's canvas.
  final Offset climbOn, climbTo;
}

/// A thing in the jar: its kind (by id) on the plot called [plot], placed
/// at [placedAt] (in the garden's time; null, built long ago, as things
/// saved before building were), as saved in the garden's `things`. The
/// carpenter ants build it over its kind's [ThingKind.buildTime] from
/// then; till it's [builtAt], no bug can use it. A bed is one bug's
/// ([owner]): picked as it's bought, only that bug naps in it.
class Thing {
  const Thing(this.kind, {required this.plot, this.placedAt, this.owner});

  final String kind;
  final String plot;
  final DateTime? placedAt;

  /// Whose it is, a bed: its bug's place in the nursery
  /// (`Nursery.critters`); null for a thing every bug shares.
  final int? owner;

  /// It, now [owner]'s.
  Thing ownedBy(int? owner) =>
      Thing(kind, plot: plot, placedAt: placedAt, owner: owner);

  /// It, moved to the plot called [plot] (the Move tool): built as it was,
  /// still its bug's.
  Thing on(String plot) =>
      Thing(kind, plot: plot, placedAt: placedAt, owner: owner);

  /// When it's built: [placedAt] plus [kind]'s build time.
  DateTime? readyAt(ThingKind kind) => placedAt?.add(kind.buildTime);

  /// Whether it's built at [now].
  bool builtAt(ThingKind kind, DateTime now) {
    final ready = readyAt(kind);
    return ready == null || !now.isBefore(ready);
  }

  /// How far through being built it is at [now], 0 to 1.
  double buildShare(ThingKind kind, DateTime now) {
    final at = placedAt;
    if (at == null || kind.buildTime <= Duration.zero) return 1;
    final done =
        now.difference(at).inMilliseconds / kind.buildTime.inMilliseconds;
    return done.clamp(0.0, 1.0);
  }

  /// How long it has left to be built at [now] (none once built).
  Duration buildLeft(ThingKind kind, DateTime now) {
    final ready = readyAt(kind);
    if (ready == null || !now.isBefore(ready)) return Duration.zero;
    return ready.difference(now);
  }

  /// The saved thing, or null if it can't be read. A [placedAt] it can't
  /// read is none: it's built.
  static Thing? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'], plot = json['plot'];
    if (kind is! String || plot is! String) return null;
    final placed = switch (json['placedAt']) {
      final String s => DateTime.tryParse(s)?.toUtc(),
      _ => null,
    };
    final owner = switch (json['owner']) {
      final int i when i >= 0 => i,
      _ => null,
    };
    return Thing(kind, plot: plot, placedAt: placed, owner: owner);
  }

  Map<String, Object?> toJson() => {
    'kind': kind,
    'plot': plot,
    if (placedAt case final at?) 'placedAt': at.toUtc().toIso8601String(),
    'owner': ?owner,
  };
}

/// A kind of visitor: someone who comes into the jar to do a job and goes
/// again, not raised there (the carpenter ants, who build things). Read
/// from its manifest in `assets/content/visitors/`: its canvas ([size],
/// [foot] where it stands, the same facing either way), its [shadow], its
/// [frames], a row facing right then a row facing left, how fast it
/// walks ([speed], pixels a second; [stride] a walk frame), what it does
/// while it builds ([work]) and how far from a thing it stands to ([reach]).
class VisitorKind {
  const VisitorKind({
    required this.id,
    required this.name,
    required this.size,
    required this.foot,
    required this.shadow,
    required this.frames,
    required this.speed,
    this.stride = 3,
    this.work = WorkLoop.hammer,
    this.cheer = BuildVisit.defaultCheer,
    this.cheerHop = true,
    this.reach = 30,
  });

  factory VisitorKind.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    List<WorkStep> steps(Object? list) => [
      for (final s in list! as List)
        (
          frame: (s! as List)[0] as String,
          seconds: ((s as List)[1] as num).toDouble(),
        ),
    ];
    final frames = [for (final f in json.list('frames')) f! as String];
    if (frames.isEmpty || frames.first != 'rest') {
      throw FormatException('frames must start with rest: $frames');
    }
    return VisitorKind(
      id: json.string('id'),
      name: json.string('name'),
      size: json.size('size'),
      foot: json.offset('foot'),
      shadow: FootShadow.fromJson(json.object('shadow').map),
      frames: frames,
      speed: json.number('speed'),
      stride: json.number('stride', 3),
      work: _workOf(json, steps),
      cheer: json['cheer'] == null
          ? BuildVisit.defaultCheer
          : steps(json['cheer']),
      cheerHop: json['cheerHop'] != false,
      reach: json.number('reach', 30),
    );
  }

  static WorkLoop _workOf(Json json, List<WorkStep> Function(Object?) steps) {
    final jobs = json['jobs'] as List?;
    if (json['work'] == null && jobs == null) return WorkLoop.hammer;
    final fidgets = [
      for (final f in (json['fidgets'] as List?) ?? const []) steps(f),
      if (json['fidget'] case final String f)
        if (json['work'] != null)
          [(frame: f, seconds: WorkLoop.timeOf(steps(json['work'])))],
    ];
    final blinkEvery = json.number('blinkEvery', 0).round();
    final fidgetEvery = json.number('fidgetEvery', 0).round();
    if (jobs == null) {
      return WorkLoop(
        steps(json['work']),
        beatFrame: json['beat'] as String?,
        blinkEvery: blinkEvery,
        fidgets: fidgets,
        fidgetEvery: fidgetEvery,
      );
    }
    return WorkLoop.jobs(
      [
        for (final j in jobs)
          WorkJob(
            steps((j! as Map)['work']),
            beatFrame: j['beat'] as String?,
            loops: ((j['loops'] as num?) ?? 1).round(),
            fidgets: [
              for (final f in (j['fidgets'] as List?) ?? const []) steps(f),
            ],
            blinkFrame: (j['blink'] as String?) ?? 'blink',
          ),
      ],
      blinkEvery: blinkEvery,
      fidgets: fidgets,
      fidgetEvery: fidgetEvery,
    );
  }

  final String id;
  final String name;
  final Size size;
  final Offset foot;
  final FootShadow shadow;
  final List<String> frames;

  /// How fast it walks, pixels a second, and how far it goes a walk frame.
  final double speed;
  final double stride;

  /// What it does while it builds ([WorkLoop]), and once it's built
  /// (`BuildVisit.cheer`).
  final WorkLoop work;
  final List<WorkStep> cheer;

  /// Whether it hops for joy as it cheers (Randy, gruff, doesn't).
  final bool cheerHop;

  /// How far to the side of a thing's foot it stands to work on it.
  final double reach;

  /// Its frame [name]'s cell on its sheet, facing left if [left] (the
  /// first, `rest`, if it has none called that).
  /// Then the sheet has the same again wearing a [headlamp]; each of those
  /// looks starts a row of its own.
  int cellOf(String name, {bool left = false, bool headlamp = false}) {
    final look = (left ? 1 : 0) + (headlamp ? 2 : 0);
    final rows = (frames.length / columns).ceil();
    return frames.indexOf(name).clamp(0, frames.length - 1) +
        look * rows * columns;
  }

  /// How many frames its sheet has to a row, so it's never wider than a
  /// phone's textures can be (`COLUMNS` in
  /// `art/source/draw_carpenter_ants.py`).
  int get columns => math.min(mostColumns, math.max(1, frames.length));
  static const mostColumns = 56;

  /// Where its headlamp is in its frame [name], if it has one to wear.
  HeadlampSpot? headlampIn(String name) => headlampSpots[id]?[name];

  String get sheet => 'visitors/$id.png';
  String get normal => 'visitors/${id}_normal.png';
  String get occlusion => 'visitors/${id}_occlusion.png';
  String get haze => 'visitors/${id}_haze.png';
}
