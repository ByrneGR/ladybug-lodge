import 'critters.dart';
import 'letters.dart';
import 'plants.dart';

/// The field book, after v1's Garden Book, kept like a yearbook: a page
/// for every kind of plant, crossed off the first time one is grown all
/// the way up in the jar, and for each stage of every kind of bug out of
/// its egg, crossed off the first time one reaches it ([BookPage]). Saved in the save's `book` section: each page
/// crossed off ([crossed], by [BookPage.id]) and when (UTC ISO 8601).
///
/// Its Keepsakes ([keepsakes]) are the letters read off eggs.
class FieldBook {
  const FieldBook([this.crossed = const {}, this.keepsakes = const []]);

  /// The letters kept, in the order they were read.
  final List<Keepsake> keepsakes;

  /// With [k] kept.
  FieldBook keep(Keepsake k) => FieldBook(crossed, [...keepsakes, k]);

  static const section = 'book';

  /// A book with nothing crossed off.
  static const empty = FieldBook();

  /// The pages crossed off, by [BookPage.id], with when.
  final Map<String, DateTime> crossed;

  /// Whether [page] is crossed off.
  bool has(String page) => crossed.containsKey(page);

  /// When [page] was crossed off, or null if it isn't.
  DateTime? crossedAt(String page) => crossed[page];

  /// With [page] crossed off at [at]; itself if it already is.
  FieldBook crossOff(String page, DateTime at) =>
      has(page) ? this : FieldBook({...crossed, page: at.toUtc()}, keepsakes);

  /// How many of [pages] are crossed off.
  int countIn(Iterable<BookPage> pages) => pages.where((p) => has(p.id)).length;

  /// The saved book: a page it can't read is left off. Never throws.
  factory FieldBook.fromJson(Map<String, Object?> json) {
    final raw = json['crossed'];
    final kept = json['keepsakes'];
    return FieldBook(
      {
        if (raw is Map)
          for (final MapEntry(:key, :value) in raw.entries)
            if (key is String && value is String)
              if (DateTime.tryParse(value) case final at?) key: at.toUtc(),
      },
      [
        if (kept is List)
          for (final k in kept) ?Keepsake.fromJson(k),
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'crossed': {
      for (final MapEntry(:key, :value) in crossed.entries)
        key: value.toUtc().toIso8601String(),
    },
    if (keepsakes.isNotEmpty)
      'keepsakes': [for (final k in keepsakes) k.toJson()],
  };
}

/// A page of the [FieldBook], an entry in it as in a yearbook: a kind of
/// plant, crossed off grown all the way up, or one stage of a kind of bug
/// out of its egg (the ladybug's baby, adolescent and grown each have
/// one), crossed off as one first reaches it. Each has a fun fact ([fact]).
class BookPage {
  const BookPage.plant(PlantType this.plant) : bug = null, stage = null;

  /// [bug] at [stage] (its grown stage if none).
  BookPage.bug(CritterType this.bug, [CritterStage? stage])
    : plant = null,
      stage = stage ?? bug.grown;

  final PlantType? plant;
  final CritterType? bug;

  /// The bug's stage, for a bug's page.
  final CritterStage? stage;

  /// Whether it's a bug's grown stage, or a plant (grown all the way up).
  bool get grown => plant != null || identical(stage, bug!.grown);

  /// The page's id in the book: `plant:fern`, `bug:ladybug` (grown, as
  /// the book wrote it before it had a page a stage), `bug:ladybug:baby`.
  String get id => plant != null
      ? plantId(plant!.id)
      : grown
      ? bugId(bug!.id)
      : bugId(bug!.id, stage!.name);

  /// What the player calls it: "Fern", "Ladybug", "Baby Ladybug".
  String get name {
    if (plant case final p?) return p.name;
    if (grown) return bug!.name;
    final s = stage!.name;
    return '${s[0].toUpperCase()}${s.substring(1)} ${bug!.name}';
  }

  /// Its fun fact, or null if its manifest has none.
  String? get fact => plant?.fact ?? stage!.fact;

  /// Whether it's the bug's first stage out of its egg: it's crossed off
  /// as one hatches.
  bool get hatched =>
      bug != null &&
      bug!.hatches &&
      bug!.stages.indexOf(stage!) == bug!.firstAfterEgg;

  /// What the moment as it's crossed off cheers: "Grown all the way up!",
  /// "Hatched!", "Grew up!".
  String get headline => grown
      ? 'Grown all the way up!'
      : hatched
      ? 'Hatched!'
      : 'Grew up!';

  /// What its entry says under its name once crossed off, before the day:
  /// "Grown", "Hatched", "Grew up".
  String get crossedVerb => grown
      ? 'Grown'
      : hatched
      ? 'Hatched'
      : 'Grew up';

  static String plantId(String kind) => 'plant:$kind';
  static String bugId(String kind, [String? stage]) =>
      stage == null ? 'bug:$kind' : 'bug:$kind:$stage';

  /// [bug]'s pages: each of its stages out of its egg, first to last.
  static List<BookPage> stagesOf(CritterType bug) => [
    for (final s in bug.stages.skip(bug.firstAfterEgg)) BookPage.bug(bug, s),
  ];

  /// Every page: the plants, then each bug's stages, each in [plants] and
  /// [bugs] order.
  static List<BookPage> all(
    Iterable<PlantType> plants,
    Iterable<CritterType> bugs,
  ) => [
    for (final p in plants) BookPage.plant(p),
    for (final b in bugs) ...stagesOf(b),
  ];
}
