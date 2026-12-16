/// The letters that come tied to eggs (`docs/food-loop-plan.md`): Scout's
/// note with the first egg. Each is read once on its egg
/// (`Nursling.letter`), then kept in the yearbook's Keepsakes
/// (`FieldBook.keepsakes`). A letter never says what kind of bug the egg
/// holds: the hatch is the reveal. It names the egg's food instead.
abstract final class Letters {
  /// Scout's note with a first egg.
  static const scout = 'scout';

  /// Who signs [letter].
  static String from(String letter) => 'Scout';

  /// [letter]'s greeting.
  static const greeting = 'Dear keeper,';

  /// [letter]'s body, a paragraph each, for an egg whose kind loves
  /// [food] (a plant's name). A part wrapped in `**` is bold: its rules.
  static List<String> body(String letter, {required String food}) => [
    'This little egg blew out of its clutch in last night’s storm. '
        'Now it’s yours to raise.',
    '**Keep it warm.** Hold it close now and then, and it’ll hatch '
        'before long.',
    '**Bugs grow by eating,** and every kind loves its own food. This one '
        'loves **${food.toLowerCase()}**. Plant some, and keep it watered!',
    'Storms blow plenty of little ones astray, so keep an eye on the sky. '
        'You’ll be seeing me again.',
  ];
}

/// A letter kept in the yearbook ([Letters]): which one, the arrival time
/// of the egg it came with (so it's filed under that bug once it hatches),
/// and when it was read.
class Keepsake {
  const Keepsake({required this.letter, this.egg, required this.readAt});

  final String letter;

  /// When its egg arrived (`Nursling.arrivedAt`), or null.
  final DateTime? egg;

  final DateTime readAt;

  static Keepsake? fromJson(Object? json) {
    if (json is! Map) return null;
    final letter = json['letter'];
    final read = json['readAt'];
    if (letter is! String || read is! String) return null;
    final readAt = DateTime.tryParse(read);
    if (readAt == null) return null;
    return Keepsake(
      letter: letter,
      egg: switch (json['egg']) {
        final String t => DateTime.tryParse(t)?.toUtc(),
        _ => null,
      },
      readAt: readAt.toUtc(),
    );
  }

  Map<String, Object?> toJson() => {
    'letter': letter,
    if (egg case final t?) 'egg': t.toUtc().toIso8601String(),
    'readAt': readAt.toUtc().toIso8601String(),
  };
}
