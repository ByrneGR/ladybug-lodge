import 'dart:math' as math;

import 'critters.dart';

/// Scout's later eggs (`docs/features/critters.md`, **Scout's deliveries**):
/// when her note comes and when the egg it promises does, as saved under
/// the save's [section].
///
/// It runs on **play days**, the calendar days the jar was opened on
/// ([days], [opened]), not days passed: a player who comes daily and one
/// who comes twice a week get the same story, a beat a visit, and nobody
/// comes back to a pile of them. Once every bug in the jar is grown and
/// there's room, Scout writes ([noteDue], [noteCame]); the note read
/// ([noteRead]), the egg is there the next play day ([eggDue], [eggCame]).
/// No countdown, and nothing is ever missed: a note or an egg waits as long
/// as it takes.
class Deliveries {
  const Deliveries({
    this.days = 0,
    this.day,
    this.brought = 0,
    this.grownOn,
    this.note = false,
    this.promisedOn,
  });

  /// The save's section for it (`SaveStore`).
  static const section = 'scout';

  /// How many play days the last bug to grow up has been grown before
  /// Scout writes about the next egg: none for the second egg (the note
  /// follows the first bug's first flight), then more for each after, as
  /// more bugs give a visit more to do. Past the list, the last.
  static const gaps = [0, 2, 4];

  /// The kind in the second egg ([pick]), by id: the Roly Poly, so every
  /// player's second bug is a new one.
  static const second = 'roly_poly';

  /// How much likelier an egg holds a kind not raised yet ([pick]).
  static const newKindWeight = 3.0;

  /// The play days so far: calendar days the jar was opened on.
  final int days;

  /// The last play day, as [dayOf] names it; null before the first.
  final String? day;

  /// The eggs Scout has brought since the first.
  final int brought;

  /// The play day ([days]) the last bug to grow all the way up did; null
  /// if none has since the last egg came (or the save's from before this).
  final int? grownOn;

  /// Whether Scout's note is lying in the jar, unread.
  final bool note;

  /// The play day ([days]) her note was read on: the egg comes on a later
  /// one. Null while no egg is promised.
  final int? promisedOn;

  /// [at]'s calendar day where the player is, as saved: "2026-12-24".
  static String dayOf(DateTime at) {
    final t = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}';
  }

  Deliveries _with({
    int? days,
    String? day,
    int? brought,
    int? Function()? grownOn,
    bool? note,
    int? Function()? promisedOn,
  }) => Deliveries(
    days: days ?? this.days,
    day: day ?? this.day,
    brought: brought ?? this.brought,
    grownOn: grownOn == null ? this.grownOn : grownOn(),
    note: note ?? this.note,
    promisedOn: promisedOn == null ? this.promisedOn : promisedOn(),
  );

  /// The jar opened (or came back from the background) at [at]: a new play
  /// day if it's a calendar day it hasn't been opened on.
  Deliveries opened(DateTime at) {
    final today = dayOf(at);
    return today == day ? this : _with(days: days + 1, day: today);
  }

  /// A bug grew all the way up today.
  Deliveries grewUp() => _with(grownOn: () => days);

  /// Whether Scout's note should come now: none's out and no egg is
  /// promised, there's a bug and [room] for another, [allGrown] (one to
  /// raise at a time), and the last to grow up has been grown long enough
  /// ([gaps]).
  bool noteDue({
    required int bugs,
    required bool room,
    required bool allGrown,
  }) {
    if (note || promisedOn != null) return false;
    if (bugs < 1 || !room || !allGrown) return false;
    final gap = gaps[math.min(brought, gaps.length - 1)];
    return days - (grownOn ?? 0) >= gap;
  }

  /// Her note has come: it lies in the jar till it's read.
  Deliveries noteCame() => _with(note: true);

  /// Her note was read today: the egg comes the next play day.
  Deliveries noteRead() => _with(note: false, promisedOn: () => days);

  /// Whether the promised egg should arrive now: on a play day after the
  /// one her note was read on, with [room] for it (else it waits).
  bool eggDue({required bool room}) =>
      room && promisedOn != null && days > promisedOn!;

  /// The egg has come.
  Deliveries eggCame() =>
      _with(brought: brought + 1, promisedOn: () => null, grownOn: () => null);

  /// The kind inside the next egg, from [kinds]: only those that hatch from
  /// an egg are in the draw. The second egg is always the Roly Poly
  /// ([second]; were it not among them, a kind not in [raised] if there is
  /// one), so every player learns there are other bugs to find; after that
  /// it's chance, a new kind [newKindWeight] times as likely. Null if no
  /// kind can come by egg.
  CritterType? pick(
    Iterable<CritterType> kinds, {
    required Set<String> raised,
    required math.Random random,
  }) {
    final ready = [
      for (final k in kinds)
        if (k.hatches) k,
    ];
    if (ready.isEmpty) return null;
    final fresh = [
      for (final k in ready)
        if (!raised.contains(k.id)) k,
    ];
    if (brought == 0) {
      for (final k in ready) {
        if (k.id == second) return k;
      }
      if (fresh.isNotEmpty) return fresh[random.nextInt(fresh.length)];
    }
    double weight(CritterType k) => raised.contains(k.id) ? 1 : newKindWeight;
    var roll = random.nextDouble() * ready.fold(0.0, (s, k) => s + weight(k));
    for (final k in ready) {
      roll -= weight(k);
      if (roll < 0) return k;
    }
    return ready.last;
  }

  /// The saved deliveries; a first jar's if there are none or they can't
  /// be read. Never throws.
  static Deliveries fromJson(Map<String, Object?> json) {
    int? whole(Object? v) =>
        v is num && v.isFinite && v >= 0 ? v.toInt() : null;
    return Deliveries(
      days: whole(json['days']) ?? 0,
      day: switch (json['day']) {
        final String d => d,
        _ => null,
      },
      brought: whole(json['brought']) ?? 0,
      grownOn: whole(json['grownOn']),
      note: json['note'] == true,
      promisedOn: whole(json['promisedOn']),
    );
  }

  Map<String, Object?> toJson() => {
    'days': days,
    'day': ?day,
    'brought': brought,
    'grownOn': ?grownOn,
    if (note) 'note': true,
    'promisedOn': ?promisedOn,
  };
}
