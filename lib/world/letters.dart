/// Scout's letters (`docs/food-loop-plan.md`): her note with the first egg
/// ([scout]), her note that another egg is on its way ([coming], which
/// lies in the jar by itself: `Deliveries`) and the one tied to each later
/// egg ([found]). An egg's is read once on its egg (`Nursling.letter`);
/// each is then kept in the yearbook's Keepsakes (`FieldBook.keepsakes`). A letter never says what kind of bug the egg
/// holds: the hatch is the reveal. It names the egg's food instead.
abstract final class Letters {
  /// Scout's note with a first egg.
  static const scout = 'scout';

  /// Scout's note that she's found another egg: no egg comes with it.
  static const coming = 'coming';

  /// Scout's note with a later egg.
  static const found = 'found';

  /// Whether [letter] names the egg's food (so it may offer its seeds).
  static bool namesFood(String letter) => letter != coming;

  /// Who signs [letter].
  static String from(String letter) => 'Scout';

  /// [letter]'s greeting.
  static const greeting = 'Dear keeper,';

  /// [letter]'s body, a paragraph each, for an egg whose kind loves
  /// [food] (a plant's name). A part wrapped in `**` is bold: its rules.
  static List<String> body(String letter, {required String food}) =>
      switch (letter) {
        coming => const [
          'I hear your little one is all grown up. I knew I’d picked the '
              'right keeper!',
          'I’ve found another egg, all by itself under a garden gate. '
              '**Might you have room for it?**',
          'I’ll stop by soon. Keep an eye on the moss.',
        ],
        found => [
          'Here’s the little one I wrote about. It’s yours to raise.',
          '**Keep it warm,** just like your first.',
          'This one loves **${food.toLowerCase()}**. Is there some growing?',
          'Your grown-up can show it around. I’ll write again.',
        ],
        _ => _first(food),
      };

  static List<String> _first(String food) => [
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
