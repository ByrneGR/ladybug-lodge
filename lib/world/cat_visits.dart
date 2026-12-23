import 'dart:math' as math;

/// When the room's cat comes, as saved in the save's `cat` section: the
/// rules, no drawing (`RoomCat` plays them).
///
/// It comes in about one session in three ([opened]): each one it's away
/// for has a [chance] of it, and after [missedMost] in a row without it the
/// next is sure to. Once it's [coming] it stays so until it has arrived, so
/// a jar closed too soon doesn't miss it.
class CatVisits {
  const CatVisits({this.arrivedAt, this.coming = false, this.missed = 0});

  /// The saved visits; anything unreadable is as if it had never come.
  factory CatVisits.fromJson(Map<String, Object?> json) => CatVisits(
    arrivedAt: switch (json['arrivedAt']) {
      final String at => DateTime.tryParse(at),
      _ => null,
    },
    coming: json['coming'] == true,
    missed: switch (json['missed']) {
      final int n when n > 0 => n,
      _ => 0,
    },
  );

  static const section = 'cat';

  /// How likely a session is to bring it, and how many in a row may not.
  /// Together they come to one in three: a visit every
  /// 1 + q + q² + q³ = 3 sessions, where q is 1 - [chance].
  static const chance = 0.19;
  static const missedMost = 3;

  /// The jar opened again within this is still the same session.
  static const sameSession = Duration(minutes: 5);

  /// A jar left open counts as a new session this often, in seconds, so it
  /// still gets visits.
  static const sessionLasts = 3600.0;

  /// Seconds into the session it comes, once the player has settled.
  static const comesAfter = (20.0, 60.0);

  /// When it last arrived, or null if it never has.
  final DateTime? arrivedAt;

  /// Whether it's on its way, but hasn't arrived.
  final bool coming;

  /// Sessions in a row it could have come in and didn't.
  final int missed;

  /// A new session with the cat away: whether it's coming.
  CatVisits opened(math.Random random) {
    if (coming) return this;
    final comes = random.nextDouble() < chance || missed >= missedMost;
    return CatVisits(
      arrivedAt: arrivedAt,
      coming: comes,
      missed: comes ? 0 : missed + 1,
    );
  }

  /// It has arrived, [at].
  CatVisits arrived(DateTime at) => CatVisits(arrivedAt: at);

  Map<String, Object?> toJson() => {
    if (arrivedAt case final at?) 'arrivedAt': at.toUtc().toIso8601String(),
    if (coming) 'coming': true,
    if (missed > 0) 'missed': missed,
  };
}
