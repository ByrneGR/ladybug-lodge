import 'critters.dart';
import 'plants.dart';

/// The field book, after v1's Garden Book: a page for every kind of plant
/// and bug, crossed off the first time one of that kind is grown all the
/// way up in the jar. Saved in the save's `book` section: each page
/// crossed off ([crossed], by [BookPage.id]) and when (UTC ISO 8601).
class FieldBook {
  const FieldBook([this.crossed = const {}]);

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
      has(page) ? this : FieldBook({...crossed, page: at.toUtc()});

  /// How many of [pages] are crossed off.
  int countIn(Iterable<BookPage> pages) => pages.where((p) => has(p.id)).length;

  /// The saved book: a page it can't read is left off. Never throws.
  factory FieldBook.fromJson(Map<String, Object?> json) {
    final raw = json['crossed'];
    if (raw is! Map) return empty;
    return FieldBook({
      for (final MapEntry(:key, :value) in raw.entries)
        if (key is String && value is String)
          if (DateTime.tryParse(value) case final at?) key: at.toUtc(),
    });
  }

  Map<String, Object?> toJson() => {
    'crossed': {
      for (final MapEntry(:key, :value) in crossed.entries)
        key: value.toUtc().toIso8601String(),
    },
  };
}

/// A page of the [FieldBook]: a kind of plant or of bug.
class BookPage {
  const BookPage.plant(PlantType this.plant) : bug = null;
  const BookPage.bug(CritterType this.bug) : plant = null;

  final PlantType? plant;
  final CritterType? bug;

  /// The page's id in the book: `plant:fern`, `bug:ladybug`.
  String get id => plant != null ? plantId(plant!.id) : bugId(bug!.id);

  /// What the player calls the kind.
  String get name => plant?.name ?? bug!.name;

  static String plantId(String kind) => 'plant:$kind';
  static String bugId(String kind) => 'bug:$kind';

  /// Every page, plants first, then bugs, each in [plants] and [bugs]
  /// order.
  static List<BookPage> all(
    Iterable<PlantType> plants,
    Iterable<CritterType> bugs,
  ) => [
    for (final p in plants) BookPage.plant(p),
    for (final b in bugs) BookPage.bug(b),
  ];
}
