import 'dart:ui';

import '../art/terrarium_art.dart';
import '../content/content.dart';

/// A bit of debris lying on the moss for the rake to sweep off: a dried
/// leaf, a twig, a bit of dried frond, drifted in through the window
/// (`Litter.drift`).
class Debris {
  const Debris({
    required this.id,
    required this.kind,
    required this.at,
    this.look = 0,
    this.flip = false,
  });

  /// Unique among the pieces on the moss.
  final int id;

  /// Its kind's id: what it looks like ([Litter.kinds]).
  final String kind;

  /// Where its middle lies, in art pixels.
  final Offset at;

  /// How it lies: which of its kind's looks ([DebrisKind.looks]), and
  /// mirrored or not. Never turned: it lies flat in the jar's 3/4 view, and
  /// its pixels stay crisp.
  final int look;
  final bool flip;

  Debris movedTo(Offset at) =>
      Debris(id: id, kind: kind, at: at, look: look, flip: flip);

  @override
  String toString() => 'Debris($id, $kind, $at)';
}

/// A kind of debris (`assets/content/debris/<id>.json`): its looks, each a
/// canvas of [size] with the point it lies at ([Debris.at]) at [middle],
/// side by side on its sheet, then a row of them mirrored
/// (`art/pipeline/build_debris.py`).
class DebrisKind {
  const DebrisKind({
    required this.id,
    required this.name,
    required this.size,
    required this.middle,
    required this.looks,
    this.fall = DebrisFall.flutter,
    this.from = const [],
  });

  factory DebrisKind.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final looks = json.number('looks').toInt();
    if (looks < 1) throw const FormatException('"looks" must be at least 1');
    return DebrisKind(
      id: json.string('id'),
      name: json.string('name'),
      size: json.size('size'),
      middle: json.offset('middle'),
      looks: looks,
      fall: switch (json['fall']) {
        null || 'flutter' => DebrisFall.flutter,
        'drop' => DebrisFall.drop,
        final f => throw FormatException('no such "fall": $f'),
      },
      from: [
        for (final p in (map['from'] as List?) ?? const [])
          switch (p) {
            [final num x, final num y] => Offset(x.toDouble(), y.toDouble()),
            _ => throw const FormatException('"from": not [x, y] pairs'),
          },
      ],
    );
  }

  final String id;

  /// What it's called, for the player.
  final String name;

  /// Each look's canvas, in art pixels.
  final Size size;

  /// Where on its canvas it lies: [Debris.at], and the row it sorts by.
  final Offset middle;

  /// How many looks it has.
  final int looks;

  /// How it falls onto the moss when it first appears (the manifest's
  /// `fall`; `flutter` if none).
  final DebrisFall fall;

  /// For a plant's clippings (`<plant>_clipping`, written by
  /// `build_debris.py`): where each look's middle was on its plant's
  /// canvas, so a sawn-off piece falls from where it was. Empty for the
  /// rest.
  final List<Offset> from;

  /// Its sheet and maps, as the pipeline writes them.
  String get sheet => 'debris/$id.png';
  String get normal => 'debris/${id}_normal.png';
  String get occlusion => 'debris/${id}_occlusion.png';
  String get haze => 'debris/${id}_haze.png';

  /// The cell of its sheet that shows [debris]: its look, in the mirrored
  /// row if it's flipped. Looks past its last show the last.
  int cellOf(Debris debris) => cell(debris.look, flip: debris.flip);

  /// The cell of its sheet that shows [look], mirrored if [flip].
  int cell(int look, {bool flip = false}) =>
      look.clamp(0, looks - 1) + (flip ? looks : 0);
}

/// How a kind of debris falls onto the moss (`DebrisSprite.fallIn`).
enum DebrisFall {
  /// Light and flat (a leaf, a bit of frond): it flutters down, rocking
  /// side to side and turning over, slowing as it nears the moss.
  flutter,

  /// Stiff (a twig): it drops nearly straight, faster, and bounces once.
  drop,
}

/// The moss's edges ([TerrariumArt.mossInside]): it narrows toward the
/// back, so each row has its own sides.
abstract final class MossEdges {
  static Offset get _backLeft => TerrariumArt.mossInside[0];
  static Offset get _backRight => TerrariumArt.mossInside[1];
  static Offset get _frontRight => TerrariumArt.mossInside[2];
  static Offset get _frontLeft => TerrariumArt.mossInside[3];

  /// The moss's back and front rows.
  static double get back => _backLeft.dy;
  static double get front => _frontLeft.dy;

  /// How far along from the back row to the front [y] is, held to the moss.
  static double _t(double y) => ((y - back) / (front - back)).clamp(0.0, 1.0);

  /// The moss's left side on row [y].
  static double leftAt(double y) =>
      lerpDouble(_backLeft.dx, _frontLeft.dx, _t(y))!;

  /// The moss's right side on row [y].
  static double rightAt(double y) =>
      lerpDouble(_backRight.dx, _frontRight.dx, _t(y))!;

  /// Whether [p] lies on the moss.
  static bool contains(Offset p) =>
      p.dy >= back &&
      p.dy <= front &&
      p.dx >= leftAt(p.dy) &&
      p.dx <= rightAt(p.dy);

  /// Whether debris pushed to [p] has gone over the moss's edge (a side,
  /// the back or the front): the rake has swept it off.
  static bool sweptOff(Offset p) =>
      p.dy < back ||
      p.dy > front ||
      p.dx < leftAt(p.dy) ||
      p.dx > rightAt(p.dy);
}
