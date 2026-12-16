import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The letter tied to an egg (`Nursling.letter`, `docs/food-loop-plan.md`):
/// a little folded note tied with twine and sealed with a red dot, leaning
/// on the egg's left side, glowing softly in and out to be read
/// ([TerrariumGame.letterOf]; still with Reduce Motion). Read, it hops up
/// and fades ([read]; gone at once with Reduce Motion). Pixel art on whole
/// coarse pixels in palette colors ([pixels]), sorted just in front of the
/// egg.
class EggLetter extends PositionComponent with HasGameReference<TerrariumGame> {
  EggLetter({required this.critter}) {
    size = Vector2(cols * px, rows * px);
  }

  final CritterSprite critter;

  /// The letter, a row a string: `o` its outline, `c` its paper, `C` the
  /// paper's shade, `t` twine, `r` the seal, `R` its shade.
  static const pixels = [
    ' oooooooo ',
    'occcctccco',
    'occcctccco',
    'otttrRttto',
    'occcRtccco',
    'oCCCCtCCCo',
    ' oooooooo ',
  ];

  static const colors = {
    'o': Palette.wood2,
    'c': Palette.cream3,
    'C': Palette.cream1,
    't': Palette.bark8,
    'r': Palette.shell3,
    'R': Palette.shell1,
  };

  static final cols = pixels.first.length;
  static final rows = pixels.length;

  /// Its pixels: coarse ones ([TerrariumArt.coarse]).
  static const double px = TerrariumArt.coarse * 1.0;

  /// How far left of the egg's foot its right edge sits, and how far its
  /// foot sits in front of the egg's, in art pixels.
  static const overlap = 6.0, front = 2.0;

  /// Seconds a breath of its glow takes.
  static const glowEvery = 1.6;

  /// Seconds its hop off takes once read.
  static const leaveTime = 0.6;

  double _time = 0;
  double? _leftAt;

  /// Read: it hops up and fades ([leaveTime]).
  void read() => _leftAt ??= game.reduceMotion ? -leaveTime : _time;

  /// How far through leaving it is, 0 to 1; null if it's still there.
  double? get _leaving {
    final at = _leftAt;
    if (at == null) return null;
    return ((_time - at) / leaveTime).clamp(0.0, 1.0);
  }

  /// Whether it shows now.
  bool get showing {
    final l = _leaving;
    if (l != null) return l < 1;
    return game.letterOf(critter) != null;
  }

  /// Its box in art pixels, for a finger ([TerrariumGame.letterAt]).
  ui.Rect get box => ui.Rect.fromLTWH(position.x, position.y, size.x, size.y);

  @override
  void update(double dt) {
    _time += dt;
    if (_leftAt == null && game.letterOf(critter) == null) return;
    final foot = critter.at;
    final half = critter.stage.size.width / 2 - 6;
    final right = foot.dx - half + overlap;
    final x = TerrariumArt.snapCoarse(right - cols * px);
    final lift = (_leaving ?? 0) * 10;
    final y = TerrariumArt.snapCoarse(foot.dy + front - rows * px - lift);
    position = Vector2(x, y);
    priority = Depth.of(foot.dy + front);
  }

  @override
  void render(ui.Canvas canvas) {
    if (!showing) return;
    final leaving = _leaving;
    final alpha = leaving == null ? 1.0 : 1 - leaving;
    final paint = ui.Paint()..isAntiAlias = false;
    // Its glow: a cream ring a pixel out, breathing.
    if (leaving == null) {
      final breath = game.reduceMotion
          ? 0.6
          : 0.35 + 0.35 * (1 + math.sin(2 * math.pi * _time / glowEvery)) / 2;
      paint.color = Palette.glow3.withValues(alpha: breath);
      for (var y = -1; y <= rows; y++) {
        for (var x = -1; x <= cols; x++) {
          if (_at(x, y) != null) continue;
          final near = [
            (x - 1, y),
            (x + 1, y),
            (x, y - 1),
            (x, y + 1),
          ].any((p) => _at(p.$1, p.$2) != null);
          if (!near) continue;
          canvas.drawRect(ui.Rect.fromLTWH(x * px, y * px, px, px), paint);
        }
      }
    }
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final color = _at(x, y);
        if (color == null) continue;
        paint.color = color.withValues(alpha: alpha);
        canvas.drawRect(ui.Rect.fromLTWH(x * px, y * px, px, px), paint);
      }
    }
  }

  static ui.Color? _at(int x, int y) {
    if (y < 0 || y >= rows || x < 0 || x >= cols) return null;
    return colors[pixels[y][x]];
  }
}
