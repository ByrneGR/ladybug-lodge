import '../content/content.dart';
import 'dance.dart';

/// A CD for the boombox: a song and the dance the bugs do to it. Read from
/// its manifest in `assets/content/cds/`: its [name], its [price] (none:
/// it comes with the boombox, [bundled]), its disc's [label] colors (for
/// `art/source/draw_boombox.py`), its song (`art/pipeline/build_sounds.py`
/// writes it to [song] from its `style`), played at [bpm] in bars of
/// [beatsPerBar], [loopBeats] a loop and [loops] loops, and its [dance]:
/// moves, each some beats, round and round for the song, each next bug
/// [canon] beats behind the one before.
class CdKind {
  const CdKind({
    required this.id,
    required this.name,
    required this.bpm,
    required this.dance,
    this.price,
    this.beatsPerBar = 4,
    this.loopBeats = 32,
    this.loops = 2,
    this.canon = 0,
  });

  factory CdKind.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final song = json.object('song');
    final dance = [
      for (final step in json.list('dance'))
        switch (step) {
          [final String move, final num beats] when beats > 0 => (
            move:
                DanceMove.values.asNameMap()[move] ??
                (throw FormatException('no dance move "$move"')),
            beats: beats.round(),
          ),
          _ => throw FormatException('a dance step is [move, beats]: $step'),
        },
    ];
    if (dance.isEmpty) throw const FormatException('a CD needs a dance');
    return CdKind(
      id: json.string('id'),
      name: json.string('name'),
      price: switch (map['price']) {
        final num p => p.round(),
        _ => null,
      },
      bpm: song.number('bpm'),
      beatsPerBar: song.number('beatsPerBar', 4).round(),
      loopBeats: song.number('loopBeats', 32).round(),
      loops: song.number('loops', 2).round(),
      dance: dance,
      canon: json.number('canon', 0),
    );
  }

  final String id;
  final String name;

  /// What it costs in dewdrops; null, it comes with the boombox.
  final int? price;

  /// Whether it comes with the boombox (it has no [price]).
  bool get bundled => price == null;

  /// Its song's beats a minute, beats a bar, beats a loop of its file and
  /// how many times the loop plays.
  final double bpm;
  final int beatsPerBar, loopBeats, loops;

  /// Its dance: each move and how many beats it lasts, in order.
  final List<DanceStep> dance;

  /// How many beats each next dancer is behind the one before.
  final double canon;

  /// A beat, in seconds.
  double get beat => 60 / bpm;

  /// How many beats the song lasts, and how many seconds.
  int get beats => loopBeats * loops;
  double get length => beats * beat;

  /// Its song, under `assets/` (`AssetSource`'s root).
  String get song => 'sounds/cd_$id.wav';

  /// Its disc's picture, under `assets/images/`.
  String get picture => 'cds/$id.png';
}
