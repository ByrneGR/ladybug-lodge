import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'moss_bed.dart';
import 'overgrowth.dart';

/// Which plots are raked clear just now, and for how long: a clear plot
/// waits [clearHold] seconds to be planted, then its litter comes back. Not
/// saved: after a reload every empty plot is covered.
class PlotClearing {
  /// How long a raked plot stays clear with nothing planted on it.
  static const clearHold = 30.0;

  final _left = <String, double>{};

  bool isClear(String id) => _left.containsKey(id);

  /// The seconds left before the plot called [id] covers over again, or
  /// null if it isn't clear.
  double? timeLeft(String id) => _left[id];

  /// The plots clear just now.
  Iterable<String> get plots => _left.keys;

  /// The plot called [id] was raked clear: its [clearHold] starts now.
  void clear(String id) => _left[id] = clearHold;

  /// The plot called [id] needn't be clear any more (it was planted).
  void forget(String id) => _left.remove(id);

  /// Counts every clear down by [dt] seconds, unless [paused] (the seed
  /// tray is open, so the player is still choosing). Returns the plots
  /// whose time ran out, which are no longer clear.
  List<String> update(double dt, {bool paused = false}) {
    if (paused || _left.isEmpty) return const [];
    final ran = <String>[];
    for (final id in _left.keys.toList()) {
      final left = _left[id]! - dt;
      if (left <= 0) {
        _left.remove(id);
        ran.add(id);
      } else {
        _left[id] = left;
      }
    }
    return ran;
  }
}

/// The debris on the moss, and which plots it covers. Every empty plot lies
/// under its own little litter ([litterFor]) until it's raked bare; then
/// it's clear ([clearing]) for [PlotClearing.clearHold], and if nothing is
/// planted there by then its litter comes back as it was. A plot with a
/// plant on it is never covered. Pass the plots with plants on them
/// ([taken]) to each change, since planting happens elsewhere.
class Litter {
  Litter(this.bed, {Set<String> taken = const {}}) {
    _lay(taken);
  }

  /// Every kind of debris, by id.
  static const kinds = ['leaf', 'twig', 'frond'];

  /// How many looks each kind has ([DebrisKind.looks]).
  static const looks = 2;

  /// How many pieces cover an empty plot.
  static const perPlot = 4;

  /// How far in from its patch's sides a plot's litter lies, in art
  /// pixels, so it reads as on the plot.
  static const inset = 4.0;

  final MossBed bed;
  final clearing = PlotClearing();

  final _pieces = <int, Debris>{};

  /// The plots whose litter is laid and not yet raked bare.
  final _laid = <String>{};
  var _nextId = 0;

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
  /// on it ([taken]) that isn't clear, or that has debris on its patch.
  Set<String> covered(Set<String> taken) => {
    for (final p in bed.plots)
      if (!taken.contains(p.id) &&
          (!clearing.isClear(p.id) || on(p).isNotEmpty))
        p.id,
  };

  /// Moves piece [id] to [to], as the rake pushes it ([MossEdges.pushed]).
  /// Past one of the moss's sides it's swept off and gone. Returns whether
  /// it was, and the plots this left bare, which are now clear.
  ({bool swept, List<String> cleared}) push(
    int id,
    Offset to,
    Set<String> taken,
  ) {
    final piece = _pieces[id];
    if (piece == null) return (swept: false, cleared: const []);
    _changes++;
    final at = MossEdges.pushed(to);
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
      clearing.clear(p.id);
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

  /// Counts the clears down by [dt] seconds (not while [paused]: the seed
  /// tray is open). A plot whose time ran out gets its own litter back as
  /// it was, wherever the rake left those pieces. Returns those plots.
  List<String> update(double dt, Set<String> taken, {bool paused = false}) {
    taken.forEach(clearing.forget);
    final ran = clearing.update(dt, paused: paused);
    for (final id in ran) {
      _pieces.removeWhere((_, d) => d.plot == id);
    }
    _lay(taken);
    return ran;
  }

  /// Lays litter on every empty plot that has none and isn't clear.
  void _lay(Set<String> taken) {
    for (final p in bed.plots) {
      if (taken.contains(p.id)) {
        clearing.forget(p.id);
        continue;
      }
      if (clearing.isClear(p.id) || _laid.contains(p.id)) continue;
      for (final d in litterFor(p, _nextId)) {
        _pieces[d.id] = d;
      }
      _nextId += perPlot;
      _laid.add(p.id);
      _changes++;
    }
  }

  /// [plot]'s litter, numbered from [firstId]: [perPlot] pieces spread
  /// across its patch on whole art pixels, in two staggered rows (back,
  /// front, back, front, so they hardly overlap), each its own kind and
  /// look, nudged a little. It's seeded by the plot's id, so a plot's
  /// litter always looks the same.
  static List<Debris> litterFor(Plot plot, int firstId) {
    final r = math.Random(seedOf(plot.id));
    final patch = plot.patch;
    final left = patch.left + inset;
    final step = (patch.width - 2 * inset) / perPlot;
    return [
      for (var i = 0; i < perPlot; i++)
        Debris(
          id: firstId + i,
          kind: kinds[r.nextInt(kinds.length)],
          at: Offset(
            (left + step * (i + 0.5) + r.nextInt(5) - 2).roundToDouble(),
            (plot.foot.dy + (i.isEven ? -3 : 3) + r.nextInt(3) - 1).toDouble(),
          ),
          look: r.nextInt(looks),
          flip: r.nextBool(),
          plot: plot.id,
        ),
    ];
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
