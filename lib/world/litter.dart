import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';
import 'leaf_toss.dart';

/// A piece of debris as saved: its kind and look, and where it lies.
typedef LyingPiece = ({String kind, Offset at, int look, bool flip});

/// The litter as saved with the garden (its `litter`): the pieces on the
/// moss and when the next drift is due.
class LitterState {
  const LitterState({this.pieces = const [], this.next, this.tosses = 0});

  /// None, with the first drift a whole wait away.
  static const none = LitterState();

  final List<LyingPiece> pieces;

  /// When the next drift comes in, or null for a new jar (a wait from
  /// when it opens).
  final DateTime? next;

  /// How many leaf toss levels are cleared ([LeafToss]).
  final int tosses;

  bool get isEmpty => pieces.isEmpty && next == null && tosses == 0;

  /// From the save. Anything it can't read is left out; never throws.
  static LitterState fromJson(Object? json) {
    if (json is! Map) return none;
    final next = switch (json['next']) {
      final String s => DateTime.tryParse(s),
      _ => null,
    };
    return LitterState(
      pieces: piecesFrom(json['debris']),
      next: next,
      tosses: switch (json['tosses']) {
        final int n when n > 0 => n,
        _ => 0,
      },
    );
  }

  /// The pieces saved in [json], a list of `{kind, x, y, look, flip}`; one
  /// it can't read is left out.
  static List<LyingPiece> piecesFrom(Object? json) {
    if (json is! List) return const [];
    final pieces = <LyingPiece>[];
    for (final p in json) {
      if (p is! Map) continue;
      final (kind, x, y) = (p['kind'], p['x'], p['y']);
      final look = p['look'] ?? 0, flip = p['flip'] ?? false;
      if (kind is! String || x is! num || y is! num) continue;
      if (look is! int || look < 0 || flip is! bool) continue;
      pieces.add((
        kind: kind,
        at: Offset(x.toDouble(), y.toDouble()),
        look: look,
        flip: flip,
      ));
    }
    return pieces;
  }

  Map<String, Object?> toJson() => {
    if (next case final t?) 'next': t.toUtc().toIso8601String(),
    if (tosses > 0) 'tosses': tosses,
    'debris': [
      for (final p in pieces)
        {
          'kind': p.kind,
          'x': p.at.dx.round(),
          'y': p.at.dy.round(),
          if (p.look != 0) 'look': p.look,
          if (p.flip) 'flip': true,
        },
    ],
  };
}

/// The debris on the moss, for the rake. It has nothing to do with the
/// plants: every so often ([every], a random wait each time, on the
/// calendar, so playing fast never means more raking) a drift of a few
/// pieces ([perDrift], never fewer than [pileOf]) comes in through the
/// window and lands scattered on the open moss ([drift]), but only onto
/// bare moss: while any is still lying there, the next drift waits, and
/// once the moss is cleared the next is at least a whole wait off
/// ([_cleared]), so a pile swept away is never followed by a drift at once.
/// While the jar is closed it keeps time, so one drift is waiting when it opens.
/// The rake pulls the pieces together ([push], never off the moss); once
/// they're all in one [pile] it glows, and one stroke sweeps the whole pile
/// off ([sweep]). Planting sweeps what lies on the plot ([plantedOn]).
/// A piece of overgrowth sawn off a plant falls as itself, a look of its
/// kind's clipping debris, in front of it ([clip]), for the rake too.
/// [now] is its clock (the game's calendar, so the debug clock moves it
/// too).
class Litter {
  Litter({
    this.now = DateTime.now,
    LitterState saved = LitterState.none,
    math.Random? random,
  }) : _random = random ?? math.Random(),
       _tosses = saved.tosses {
    for (final p in saved.pieces) {
      add(p);
    }
    _changes = 0;
    _next = saved.next ?? now().add(_wait());
  }

  /// The time now, on the calendar.
  final DateTime Function() now;

  final math.Random _random;

  /// Every kind of debris, by id.
  static const kinds = ['leaf', 'twig', 'frond'];

  /// How many looks each kind has ([DebrisKind.looks]).
  static const looks = 2;

  /// How long between drifts: a random wait between these.
  static const every = (
    fewest: Duration(minutes: 45),
    most: Duration(minutes: 90),
  );

  /// How long a first jar's first drift waits (`docs/onboarding-plan.md`):
  /// long enough that its "tidy up" step calls it in first ([driftBy]),
  /// so the rake comes when it's wanted.
  static const firstWait = Duration(minutes: 20);

  /// How many pieces a drift brings: between these, at random.
  static const perDrift = (fewest: 3, most: 5);

  /// The fewest pieces a drift brings, so gathering them is a job.
  /// A pile ([pile]) is whatever lies on the moss, however few: one or
  /// two clippings off the shears, or what's left of a drift once
  /// planting swept some, must still be sweepable.
  static const pileOf = 3;

  /// How close to the pile's middle every piece must lie for it to be a
  /// pile, in art pixels: about a piece wide.
  static const pileReach = 9.0;

  /// How far apart a drift's pieces land at least (scattered, so there's
  /// gathering to do), and how far in from the moss's sides, in art
  /// pixels.
  static const apart = 24.0, margin = 12.0;

  /// How far in from the moss's sides the rake leaves what it pushes there.
  static const edgeKeep = 3.0;

  /// How many spots it tries for a piece before giving up on it.
  static const tries = 24;

  /// How many leaf toss levels are cleared, and the one being played.
  int get tosses => _tosses;
  int _tosses;
  int get tossLevel => LeafToss.levelOf(_tosses);

  /// The flung pile dropped into the basket: its level's cleared.
  void clearToss() => _tosses++;

  final _pieces = <int, Debris>{};
  var _nextId = 0;

  /// When the next drift comes in.
  DateTime get next => _next;
  late DateTime _next;

  /// Counts every change to the pieces (laid, pushed, swept, taken away),
  /// so whatever draws them knows when to look again.
  int get changes => _changes;
  var _changes = 0;

  /// Every piece on the moss.
  Iterable<Debris> get pieces => _pieces.values;

  Debris? piece(int id) => _pieces[id];

  /// The litter to save.
  LitterState get state => LitterState(
    pieces: [
      for (final d in pieces)
        (kind: d.kind, at: d.at, look: d.look, flip: d.flip),
    ],
    next: _next,
    tosses: _tosses,
  );

  Duration _wait() {
    final (:fewest, :most) = every;
    final span = most.inMicroseconds - fewest.inMicroseconds;
    return fewest +
        Duration(microseconds: (_random.nextDouble() * span).round());
  }

  /// Brings the next drift forward to [at], if it was due later. Whether
  /// it did.
  bool driftBy(DateTime at) {
    if (!at.isBefore(_next)) return false;
    _next = at;
    return true;
  }

  /// Lays [piece] on the moss.
  Debris add(LyingPiece piece) {
    final d = Debris(
      id: _nextId++,
      kind: piece.kind,
      at: piece.at,
      look: piece.look,
      flip: piece.flip,
    );
    _pieces[d.id] = d;
    _changes++;
    return d;
  }

  /// Moves piece [id] toward [to], as the rake pushes it, but never off
  /// the moss: pushed against its edge it stops [edgeKeep] in. Only a
  /// whole [pile] leaves the moss ([sweep]).
  void push(int id, Offset to) {
    final piece = _pieces[id];
    if (piece == null) return;
    final at = keptOn(to);
    if (at == piece.at) return;
    _changes++;
    _pieces[id] = piece.movedTo(at);
  }

  /// [p], held [edgeKeep] inside the moss's edges.
  static Offset keptOn(Offset p) {
    final y = p.dy.clamp(MossEdges.back + edgeKeep, MossEdges.front - edgeKeep);
    final x = p.dx.clamp(
      MossEdges.leftAt(y) + edgeKeep,
      MossEdges.rightAt(y) - edgeKeep,
    );
    return Offset(x, y);
  }

  /// The pieces on the moss, if they're gathered into one pile: every
  /// one within [pileReach] of their middle (a single piece is a pile of
  /// its own). Null otherwise, or with none.
  List<Debris>? get pile {
    final all = pieces.toList();
    if (all.isEmpty) return null;
    final mid = pileMiddle(all);
    if (all.any((d) => (d.at - mid).distance > pileReach)) return null;
    return all;
  }

  /// The shooting line: the row just in front of the front pebble wall's
  /// foot (the front terrace's back), which a pile must be pulled past to
  /// be flung ([ready]). Flung from behind it, the window's too near for
  /// the basket to be a challenge. Keep it in front of every wall's
  /// `baseY` and behind every front-terrace plot (a test checks).
  static const frontLine = 436.0;

  /// The line a pile must be past to fling ([ready]), or null for none:
  /// the game sets it ([frontLine], none with Reduce Motion, where no
  /// basket comes).
  double? shootLine;

  /// Whether a pile with its middle at [mid] is past the shooting line.
  bool pastLine(Offset mid) => shootLine == null || mid.dy >= shootLine!;

  /// The [pile], if it's past the shooting line ([shootLine]), ready to
  /// fling. Behind it, a stroke drags it like any pieces.
  List<Debris>? get ready {
    final all = pile;
    if (all == null || !pastLine(pileMiddle(all))) return null;
    return all;
  }

  /// The middle of [pieces].
  static Offset pileMiddle(Iterable<Debris> pieces) {
    var sum = Offset.zero;
    for (final d in pieces) {
      sum += d.at;
    }
    return sum / pieces.length.toDouble();
  }

  /// Sweeps the whole [pile] off the moss at once, if it's past the
  /// shooting line ([ready]). Returns the pieces, or an empty list if they
  /// aren't in one pile there.
  List<Debris> sweep() {
    final swept = ready;
    if (swept == null) return const [];
    _pieces.clear();
    _changes++;
    _cleared();
    return swept;
  }

  /// The moss was just cleared: however long the last drift waited to be
  /// raked, the next stays a whole wait ([every]) off from now.
  void _cleared() {
    final rested = now().add(_wait());
    if (_next.isBefore(rested)) _next = rested;
  }

  /// Something was planted on [patch]: the debris lying on it goes.
  void plantedOn(Rect patch) {
    final before = _pieces.length;
    _pieces.removeWhere((_, d) => patch.contains(d.at));
    if (_pieces.length == before) return;
    _changes++;
    if (_pieces.isEmpty) _cleared();
  }

  /// Lays the drift due by now, if the moss is bare: [perDrift] pieces
  /// scattered on the open moss where [keepOff] allows (not under a plant
  /// or a prop), [apart] from each other. Returns the pieces that landed
  /// (none if it isn't due, the moss isn't bare, or fewer than [pileOf]
  /// found room: then it tries again after another wait). The next comes
  /// a whole wait after this one, or after now if it was long overdue.
  List<Debris> drift({bool Function(Offset)? keepOff}) {
    final at = now();
    if (_next.isAfter(at) || _pieces.isNotEmpty) return const [];
    final (:fewest, :most) = perDrift;
    final n = fewest + _random.nextInt(most - fewest + 1);
    final spots = <LyingPiece>[];
    for (var i = 0; i < n; i++) {
      if (_place(keepOff, spots) case final p?) spots.add(p);
    }
    _next = _next.add(_wait());
    if (_next.isBefore(at)) _next = at.add(_wait());
    if (spots.length < pileOf) return const [];
    return [for (final p in spots) add(p)];
  }

  /// How far a clipping lands at least from what's there ([clip]), and
  /// the furthest from where it fell it may, in art pixels.
  static const clipApart = 7.0, clipReach = 48.0;

  /// Lays look [look] of [kind] (a sawn-off piece of overgrowth, as it was
  /// on the plant: never mirrored) on the moss at [around], or as near it
  /// as there's room, out to [clipReach]: [clipApart] from what's there,
  /// where [keepOff] allows (not on a plant's patch or a prop). Returns
  /// it, or null if there's no room.
  Debris? clip(
    String kind,
    int look,
    Offset around, {
    bool Function(Offset)? keepOff,
  }) {
    for (var i = 0; i < tries * 4; i++) {
      final r = i == 0 ? 0.0 : 2 + clipReach * i / (tries * 4);
      final a = _random.nextDouble() * 2 * math.pi;
      final at = Offset(
        (around.dx + r * math.cos(a)).roundToDouble(),
        (around.dy + r * math.sin(a) * 0.6).roundToDouble(),
      );
      if (!MossEdges.contains(at) || keptOn(at) != at) continue;
      if (keepOff?.call(at) ?? false) continue;
      if (pieces.any((d) => (d.at - at).distance < clipApart)) continue;
      return add((kind: kind, at: at, look: look, flip: false));
    }
    return null;
  }

  /// A random spot on the open moss ([margin] in from its sides) that
  /// [keepOff] allows and that's [apart] from every one of [others], with
  /// a random kind and look; null if none will do.
  LyingPiece? _place(bool Function(Offset)? keepOff, List<LyingPiece> others) {
    final kind = kinds[_random.nextInt(kinds.length)];
    final look = _random.nextInt(looks), flip = _random.nextBool();
    final depth = MossEdges.front - MossEdges.back - 2 * margin;
    for (var i = 0; i < tries; i++) {
      final y = MossEdges.back + margin + _random.nextDouble() * depth;
      final left = MossEdges.leftAt(y) + margin;
      final right = MossEdges.rightAt(y) - margin;
      final at = Offset(
        (left + _random.nextDouble() * (right - left)).roundToDouble(),
        y.roundToDouble(),
      );
      if (!MossEdges.contains(at)) continue;
      if (keepOff?.call(at) ?? false) continue;
      if (others.any((o) => (o.at - at).distance < apart)) continue;
      return (kind: kind, at: at, look: look, flip: flip);
    }
    return null;
  }
}
