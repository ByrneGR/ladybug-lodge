import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';

/// Music notes floating up out of the boombox while it plays: on each
/// beat ([beat]), a note or a pair of them ([shapes]) pops out of [from]
/// and drifts up and off to one side, swaying, fading as it goes. Pixel
/// art on whole coarse pixels ([TerrariumArt.coarse]) in [color] with an
/// [ink0] outline, over the ground band ([Depth.guide]). None with Reduce
/// Motion ([still]).
class MusicNotes extends Component {
  MusicNotes({
    required this.from,
    required this.beat,
    required this.color,
    required this.still,
    math.Random? random,
  }) : _random = random ?? math.Random(),
       super(priority: Depth.guide);

  /// Where they come out, in art pixels.
  final ui.Offset from;

  /// A beat, in seconds: a note each.
  final double beat;

  /// The notes' color (the CD's label).
  final ui.Color color;

  /// Whether to hold off (Reduce Motion).
  final bool Function() still;

  final math.Random _random;

  /// The notes: `x` filled, a row a string.
  static const shapes = [
    ['  x', '  xx', '  x x', '  x', 'xxx', 'xx'],
    ['  xxxxx', '  x   x', '  x   x', 'xxx xxx', 'xx  xx'],
  ];

  /// How long a note lasts, how far up it drifts, how far aside and how
  /// much it sways, in seconds and art pixels.
  static const life = 1.8, rise = 34.0, aside = 10.0, sway = 3.0;

  final _notes = <({double age, int shape, double side})>[];
  double _sinceBeat = 0;

  /// How many notes are in the air.
  int get count => _notes.length;

  @override
  void update(double dt) {
    if (still()) {
      _notes.clear();
      return;
    }
    _sinceBeat += dt;
    if (_sinceBeat >= beat) {
      _sinceBeat -= beat;
      _notes.add((
        age: 0,
        shape: _random.nextInt(shapes.length),
        side: _random.nextBool() ? 1 : -1,
      ));
    }
    for (var i = _notes.length - 1; i >= 0; i--) {
      final n = _notes[i];
      final age = n.age + dt;
      if (age >= life) {
        _notes.removeAt(i);
      } else {
        _notes[i] = (age: age, shape: n.shape, side: n.side);
      }
    }
  }

  @override
  void render(ui.Canvas canvas) {
    const c = TerrariumArt.coarse * 1.0;
    final fill = ui.Paint()..isAntiAlias = false;
    final line = ui.Paint()..isAntiAlias = false;
    for (final n in _notes) {
      final k = n.age / life;
      final alpha = (k < 0.15 ? k / 0.15 : 1 - (k - 0.15) / 0.85).clamp(
        0.0,
        1.0,
      );
      fill.color = color.withValues(alpha: alpha);
      line.color = Palette.ink0.withValues(alpha: alpha);
      final at =
          from +
          ui.Offset(
            n.side * (aside * k + sway * math.sin(k * math.pi * 3)),
            -rise * k,
          );
      final origin = ui.Offset(
        TerrariumArt.snapCoarse(at.dx),
        TerrariumArt.snapCoarse(at.dy),
      );
      final rows = shapes[n.shape];
      bool on(int x, int y) =>
          y >= 0 &&
          y < rows.length &&
          x >= 0 &&
          x < rows[y].length &&
          rows[y][x] == 'x';
      for (var y = -1; y <= rows.length; y++) {
        for (var x = -1; x <= 8; x++) {
          final r = ui.Rect.fromLTWH(
            origin.dx + x * c,
            origin.dy + y * c - rows.length * c,
            c,
            c,
          );
          if (on(x, y)) {
            canvas.drawRect(r, fill);
          } else if (on(x - 1, y) ||
              on(x + 1, y) ||
              on(x, y - 1) ||
              on(x, y + 1)) {
            canvas.drawRect(r, line);
          }
        }
      }
    }
  }
}
