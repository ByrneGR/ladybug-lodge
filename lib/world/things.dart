import 'dart:ui';

import '../content/content.dart';
import 'moss_bed.dart';
import 'plants.dart';
import 'stats.dart';

/// A kind of thing for the jar: not a plant or a bug, just something that
/// stands on a plot (the trampoline). Read from its manifest in
/// `assets/content/things/`: its canvas ([size], [foot] where it stands on
/// its plot), its [shadow], its [frames] side by side on its sheet, where
/// a bug's feet land on it ([bounce]), the stat a go on it fills
/// ([fills]) and how long a bug rests between goes ([rest]).
class ThingKind implements Placeable {
  const ThingKind({
    required this.id,
    required this.name,
    required this.size,
    required this.foot,
    required this.shadow,
    required this.frames,
    required this.bounce,
    required this.fills,
    required this.rest,
    this.price,
  });

  factory ThingKind.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final fills = Stat.values.asNameMap()[json.string('fills')];
    if (fills == null) throw FormatException('no stat "${map['fills']}"');
    final frames = [for (final f in json.list('frames')) f! as String];
    if (frames.isEmpty || frames.first != 'rest') {
      throw FormatException('frames must start with rest: $frames');
    }
    return ThingKind(
      id: json.string('id'),
      name: json.string('name'),
      size: json.size('size'),
      foot: json.offset('foot'),
      shadow: FootShadow.fromJson(json.object('shadow').map),
      frames: frames,
      bounce: json.offset('bounce'),
      fills: fills,
      rest: Duration(seconds: (json.number('restMinutes') * 60).round()),
      price: switch (map['price']) {
        final num p => p.round(),
        _ => null,
      },
    );
  }

  @override
  final String id;

  @override
  final String name;

  @override
  final Size size;

  @override
  final Offset foot;

  /// The shadow it casts on the ground round its foot.
  final FootShadow shadow;

  /// Its frames' names, in its sheet's order, starting with `rest`.
  final List<String> frames;

  /// Where a bug's feet land on it, on its canvas.
  final Offset bounce;

  /// How far above its foot a bug's feet land on it, in art pixels.
  double get bounceHeight => foot.dy - bounce.dy;

  /// The stat a go on it fills.
  final Stat fills;

  /// How long a bug rests between goes on it.
  final Duration rest;

  /// What it costs in dewdrops; null, free.
  final int? price;

  /// Its frame [name]'s cell on its sheet (the first, `rest`, if it has
  /// none called that).
  int cellOf(String name) => frames.indexOf(name).clamp(0, frames.length - 1);

  String get sheet => 'things/$id.png';
  String get normal => 'things/${id}_normal.png';
  String get occlusion => 'things/${id}_occlusion.png';
  String get haze => 'things/${id}_haze.png';

  @override
  double get height => foot.dy;

  @override
  String get ghostSprite => sheet;

  /// The patch of moss it takes on its plot: a soil patch's, so the guide
  /// shows the same ovals as for a plant.
  @override
  Size get patchSize => const Size(52, 14);

  @override
  Offset get patchFoot => const Offset(26, 6);
}

/// A thing in the jar: its kind (by id) on the plot called [plot], as saved
/// in the garden's `things`.
class Thing {
  const Thing(this.kind, {required this.plot});

  final String kind;
  final String plot;

  /// The saved thing, or null if it can't be read.
  static Thing? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'], plot = json['plot'];
    if (kind is! String || plot is! String) return null;
    return Thing(kind, plot: plot);
  }

  Map<String, Object?> toJson() => {'kind': kind, 'plot': plot};
}
