import 'dart:math' as math;
import 'dart:ui';

import 'debris.dart';

/// A piece of debris as saved: its kind and look, and where it lies.
typedef LyingPiece = ({String kind, Offset at, int look, bool flip});

/// The litter as saved with the garden (its `litter`): the pieces on the
/// moss and when the next drift is due.
class LitterState {
  const LitterState({this.pieces = const [], this.next});

  /// None, with the first drift a whole wait away.
  static const none = LitterState();

  final List<LyingPiece> pieces;

  /// When the next drift comes in, or null for a new jar (a wait from
  /// when it opens).
  final DateTime? next;

  bool get isEmpty => pieces.isEmpty && next == null;

  /// From the save. Anything it can't read is left out; never throws.
  static LitterState fromJson(Object? json) {
    if (json is! Map) return none;
    final next = switch (json['next']) {
      final String s => DateTime.tryParse(s),
      _ => null,
    };
    return LitterState(pieces: piecesFrom(json['debris']), next: next);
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
/// calendar, so playing fast never means more raking) a few pieces
/// ([perDrift]) drift in through the window and land on the open moss
/// ([drift]), but never past [most] on the moss at once, so it never gets
/// messy. While the jar is closed the drifts keep coming (caught up as it
/// opens, still never past [most]). Planting sweeps what lies on the plot
/// ([plantedOn]); otherwise it waits to be raked off ([push]). [now] is
/// its clock (the game's calendar, so the debug clock moves it too).
class Litter {
  Litter({
    this.now = DateTime.now,
    LitterState saved = LitterState.none,
    math.Random? random,
  }) : _random = random ?? math.Random() {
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
    fewest: Duration(minutes: 5),
    most: Duration(minutes: 10),
  );

  /// How many pieces a drift brings: between these, at random.
  static const perDrift = (fewest: 1, most: 3);

  /// The most pieces on the moss at once: a drift lands only what fits.
  static const most = 6;

  /// How far apart pieces lie at least, and in from the moss's sides, in
  /// art pixels.
  static const apart = 10.0, margin = 8.0;

  /// How many spots it tries for a piece before giving up on it.
  static const tries = 24;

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
  );

  Duration _wait() {
    final (:fewest, :most) = every;
    final span = most.inMicroseconds - fewest.inMicroseconds;
    return fewest +
        Duration(microseconds: (_random.nextDouble() * span).round());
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

  /// Moves piece [id] to [to], as the rake pushes it. Over the moss's edge
  /// ([MossEdges.sweptOff]) it's swept off and gone. Returns whether it
  /// was.
  bool push(int id, Offset to) {
    final piece = _pieces[id];
    if (piece == null) return false;
    _changes++;
    if (MossEdges.sweptOff(to)) {
      _pieces.remove(id);
      return true;
    }
    _pieces[id] = piece.movedTo(to);
    return false;
  }

  /// Something was planted on [patch]: the debris lying on it goes.
  void plantedOn(Rect patch) {
    final before = _pieces.length;
    _pieces.removeWhere((_, d) => patch.contains(d.at));
    if (_pieces.length != before) _changes++;
  }

  /// Lays every drift due by now ([every] apart) on the open moss, where
  /// [keepOff] allows (not under a plant or a prop), never past [most] on
  /// the moss. Returns the pieces that landed. Caught up after a long
  /// absence, it lays at most [most] drifts and waits a whole [every] from
  /// now.
  List<Debris> drift({bool Function(Offset)? keepOff}) {
    final at = now();
    final landed = <Debris>[];
    var drifts = 0;
    while (!_next.isAfter(at)) {
      if (drifts++ >= most) {
        _next = at.add(_wait());
        break;
      }
      final (:fewest, most: upTo) = perDrift;
      final n = fewest + _random.nextInt(upTo - fewest + 1);
      for (var i = 0; i < n && _pieces.length < most; i++) {
        final piece = _place(keepOff);
        if (piece != null) landed.add(add(piece));
      }
      _next = _next.add(_wait());
    }
    return landed;
  }

  /// A random spot on the open moss ([margin] in from its sides) that
  /// [keepOff] allows and that's [apart] from every piece, with a random
  /// kind and look; null if none will do.
  LyingPiece? _place(bool Function(Offset)? keepOff) {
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
      if (pieces.any((d) => (d.at - at).distance < apart)) continue;
      return (kind: kind, at: at, look: look, flip: flip);
    }
    return null;
  }
}
