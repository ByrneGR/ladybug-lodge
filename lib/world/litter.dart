import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'moss_bed.dart';
import 'overgrowth.dart';

/// Which plots are raked clear, and until when: a plot raked clear stays
/// clear the rest of that day, and its litter comes back at the next
/// midnight (local time, [nextDay]), whether or not anything was planted.
/// So raking is a once-a-day chore, never a race. Saved with the garden
/// ([toJson], `Garden.cleared`), so a reload the same day keeps it clear.
class PlotClearing {
  PlotClearing([Map<String, DateTime> until = const {}]) {
    _until.addAll(until);
  }

  final _until = <String, DateTime>{};

  /// The start of the day after [now], local time: when a plot raked
  /// clear at [now] covers over again.
  static DateTime nextDay(DateTime now) {
    final local = now.toLocal();
    return DateTime(local.year, local.month, local.day + 1);
  }

  bool isClear(String id) => _until.containsKey(id);

  /// When the plot called [id] covers over again, or null if it isn't
  /// clear.
  DateTime? until(String id) => _until[id];

  /// How long from [now] before the plot called [id] covers over again,
  /// in seconds, or null if it isn't clear.
  double? timeLeft(String id, DateTime now) => switch (_until[id]) {
    final t? => t.difference(now).inMicroseconds / 1e6,
    null => null,
  };

  /// The plots clear just now.
  Iterable<String> get plots => _until.keys;

  /// The plot called [id] was raked clear at [now]: it stays clear till
  /// the next day.
  void clear(String id, DateTime now) => _until[id] = nextDay(now);

  /// The plot called [id] needn't be clear any more (it was planted).
  void forget(String id) => _until.remove(id);

  /// Every clear whose day is over by [now] ends. Returns those plots,
  /// which are no longer clear.
  List<String> update(DateTime now) {
    if (_until.isEmpty) return const [];
    final ran = [
      for (final MapEntry(:key, :value) in _until.entries)
        if (!now.isBefore(value)) key,
    ];
    ran.forEach(_until.remove);
    return ran;
  }

  /// The clears to save: each plot's id and when it covers over, UTC ISO
  /// 8601.
  Map<String, String> toJson() => {
    for (final MapEntry(:key, :value) in _until.entries)
      key: value.toUtc().toIso8601String(),
  };

  /// The clears saved by [toJson]: one it can't read is left out (those
  /// whose day is over end at the first [update]). Never throws.
  static Map<String, DateTime> fromJson(Object? json) {
    if (json is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in json.entries)
        if (key is String && value is String) key: ?DateTime.tryParse(value),
    };
  }
}

/// The debris on the moss, and which plots it covers. Each day (local
/// time) a few of the plots, picked at random ([plotsFor], by default
/// [daily]: [plotsPerDay] of them), get a little litter of their own
/// ([litterFor], [perPlot] pieces lying anywhere on the patch), all of it
/// seeded by the day, so it's the same all day and different the next.
/// A plot with no litter today isn't covered. One raked bare is clear
/// ([clearing]) for the rest of the day; at the next midnight yesterday's
/// litter, raked or not, goes and the new day's is laid. A plot with a
/// plant on it is never covered. Pass the plots with plants on them
/// ([taken]) to each change, since planting happens elsewhere. [now] is
/// its clock (the game's, so the debug clock moves it too), and [cleared]
/// the clears saved with the garden ([PlotClearing.fromJson]).
class Litter {
  Litter(
    this.bed, {
    Set<String> taken = const {},
    this.now = DateTime.now,
    Map<String, DateTime> cleared = const {},
    Set<String> Function(DateTime day)? plotsFor,
  }) : clearing = PlotClearing(cleared),
       plotsFor = plotsFor ?? ((day) => daily(bed, day)) {
    clearing.update(now());
    _lay(taken);
  }

  /// The time now, for the clears.
  final DateTime Function() now;

  /// The plots that get litter on [day] (its local midnight).
  final Set<String> Function(DateTime day) plotsFor;

  /// Every kind of debris, by id.
  static const kinds = ['leaf', 'twig', 'frond'];

  /// How many looks each kind has ([DebrisKind.looks]).
  static const looks = 2;

  /// How many pieces lie on a littered plot.
  static const perPlot = 2;

  /// How many plots get litter a day: between these, at random.
  static const plotsPerDay = (fewest: 1, most: 3);

  /// How far in from its patch's sides a plot's litter lies, in art
  /// pixels, so it reads as on the plot.
  static const inset = 4.0;

  /// How far apart a plot's pieces lie at least, in art pixels.
  static const apart = 7.0;

  final MossBed bed;
  final PlotClearing clearing;

  final _pieces = <int, Debris>{};

  /// The plots whose litter is laid today and not yet raked bare.
  final _laid = <String>{};
  var _nextId = 0;

  /// The day (its local midnight) whose litter is laid.
  DateTime? _day;

  /// Counts every change to the pieces (laid, pushed, swept, taken away),
  /// so whatever draws them knows when to look again.
  int get changes => _changes;
  var _changes = 0;

  /// Every piece on the moss.
  Iterable<Debris> get pieces => _pieces.values;

  Debris? piece(int id) => _pieces[id];

  /// The pieces lying on [plot]'s patch, whoever's litter they are.
  List<Debris> on(Plot plot) => [
    for (final d in pieces)
      if (plot.patch.contains(d.at)) d,
  ];

  /// The plots that must be raked before planting: every one with no plant
  /// on it ([taken]) whose litter is laid today and not raked off, or that
  /// has debris on its patch.
  Set<String> covered(Set<String> taken) => {
    for (final p in bed.plots)
      if (!taken.contains(p.id) &&
          ((_laid.contains(p.id) && !clearing.isClear(p.id)) ||
              on(p).isNotEmpty))
        p.id,
  };

  /// Moves piece [id] to [to], as the rake pushes it. Over the moss's edge
  /// ([MossEdges.sweptOff]) it's swept off and gone. Returns whether
  /// it was, and the plots this left bare, which are now clear.
  ({bool swept, List<String> cleared}) push(
    int id,
    Offset to,
    Set<String> taken,
  ) {
    final piece = _pieces[id];
    if (piece == null) return (swept: false, cleared: const []);
    _changes++;
    final at = to;
    final swept = MossEdges.sweptOff(at);
    if (swept) {
      _pieces.remove(id);
    } else {
      _pieces[id] = piece.movedTo(at);
    }
    final cleared = <String>[];
    for (final p in bed.plots) {
      if (!_laid.contains(p.id) || taken.contains(p.id)) continue;
      if (on(p).isNotEmpty) continue;
      _laid.remove(p.id);
      clearing.clear(p.id, now());
      cleared.add(p.id);
    }
    return (swept: swept, cleared: cleared);
  }

  /// The pieces the plants shed ([Debris.shedBy]), as they lie now.
  List<ShedPiece> get shed => [
    for (final d in pieces)
      if (d.shedBy case final by?)
        (kind: d.kind, at: d.at, look: d.look, flip: d.flip, shedBy: by),
  ];

  /// Lays [piece], shed by a plant ([Overgrowth]), on the moss.
  Debris addShed(ShedPiece piece) {
    final d = Debris(
      id: _nextId++,
      kind: piece.kind,
      at: piece.at,
      look: piece.look,
      flip: piece.flip,
      shedBy: piece.shedBy,
    );
    _pieces[d.id] = d;
    _changes++;
    return d;
  }

  /// Something was planted on the plot called [id]: any debris on its patch
  /// goes (planting clears it), and it's never covered while it grows.
  void planted(String id) {
    final plot = bed.plotOrNull(id);
    if (plot == null) return;
    for (final d in on(plot)) {
      _pieces.remove(d.id);
    }
    _laid.remove(id);
    clearing.forget(id);
    _changes++;
  }

  /// Ends the clears whose day is over ([PlotClearing.update]), and at a
  /// new day takes away yesterday's litter, wherever the rake left it, and
  /// lays the new day's. Returns the plots whose clears ended.
  List<String> update(Set<String> taken) {
    taken.forEach(clearing.forget);
    final ran = clearing.update(now());
    _lay(taken);
    return ran;
  }

  /// The local midnight starting [t]'s day.
  static DateTime dayOf(DateTime t) {
    final local = t.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// Lays today's litter on each of today's plots ([plotsFor]) that's
  /// empty, has none and isn't clear; at a new day, first takes away the
  /// last day's.
  void _lay(Set<String> taken) {
    final day = dayOf(now());
    if (day != _day) {
      if (_day != null) {
        final before = _pieces.length;
        _pieces.removeWhere((_, d) => d.plot != null);
        if (_pieces.length != before) _changes++;
      }
      _laid.clear();
      _day = day;
    }
    final today = plotsFor(day);
    for (final p in bed.plots) {
      if (taken.contains(p.id)) {
        clearing.forget(p.id);
        continue;
      }
      if (!today.contains(p.id)) continue;
      if (clearing.isClear(p.id) || _laid.contains(p.id)) continue;
      for (final d in litterFor(p, _nextId, day: day)) {
        _pieces[d.id] = d;
      }
      _nextId += perPlot;
      _laid.add(p.id);
      _changes++;
    }
  }

  /// The plots that get litter on [day]: [first] on the day the jar was
  /// [started] (its first plant planted), so a first session's litter lies
  /// where it's wanted; [daily] after.
  static Set<String> Function(DateTime day) startingThen(
    MossBed bed,
    DateTime started,
    Set<String> first,
  ) {
    final firstDay = dayOf(started);
    return (day) => day == firstDay ? first : daily(bed, day);
  }

  /// The plots that get litter on [day]: [plotsPerDay] of [bed]'s, picked
  /// at random, seeded by the day, so it's the same all day. Picked from
  /// every plot, planted or not, so planting doesn't move it elsewhere.
  static Set<String> daily(MossBed bed, DateTime day) {
    final r = math.Random(_daySeed(day));
    final (:fewest, :most) = plotsPerDay;
    final n = fewest + r.nextInt(most - fewest + 1);
    final ids = [for (final p in bed.plots) p.id]..shuffle(r);
    return ids.take(n).toSet();
  }

  /// Every plot, every day: for tests that rake a particular plot.
  static Set<String> Function(DateTime) everyPlot(MossBed bed) {
    final all = {for (final p in bed.plots) p.id};
    return (_) => all;
  }

  /// [plot]'s litter on [day], numbered from [firstId]: [perPlot] pieces
  /// lying anywhere on its patch ([inset] in), on whole art pixels and at
  /// least [apart], each its own kind and look. Seeded by the plot and the
  /// day, so it's the same all day and lies differently the next.
  static List<Debris> litterFor(Plot plot, int firstId, {DateTime? day}) {
    final r = math.Random(seedOf(plot.id) ^ (day == null ? 0 : _daySeed(day)));
    final patch = plot.patch.deflate(inset);
    final spots = <Offset>[];
    for (var i = 0; i < perPlot; i++) {
      var at = Offset.zero;
      for (var t = 0; t < 20; t++) {
        at = Offset(
          (patch.left + r.nextDouble() * patch.width).roundToDouble(),
          (plot.foot.dy - 3 + r.nextInt(7)).toDouble(),
        );
        if (spots.every((o) => (o - at).distance >= apart)) break;
      }
      spots.add(at);
    }
    return [
      for (var i = 0; i < perPlot; i++)
        Debris(
          id: firstId + i,
          kind: kinds[r.nextInt(kinds.length)],
          at: spots[i],
          look: r.nextInt(looks),
          flip: r.nextBool(),
          plot: plot.id,
        ),
    ];
  }

  static int _daySeed(DateTime day) {
    final d = dayOf(day);
    return seedOf('${d.year}-${d.month}-${d.day}');
  }

  /// A seed from [id] that's the same on every run (FNV-1a).
  static int seedOf(String id) {
    var h = 0x811c9dc5;
    for (final c in id.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h;
  }
}
