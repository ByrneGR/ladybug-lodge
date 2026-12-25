import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'critter_sprite.dart';
import 'debris_sprite.dart';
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
    paint(
      canvas,
      alpha: leaving == null ? 1.0 : 1 - leaving,
      glow: leaving != null
          ? null
          : game.reduceMotion
          ? 0.6
          : 0.35 + 0.35 * (1 + math.sin(2 * math.pi * _time / glowEvery)) / 2,
    );
  }

  /// Draws the letter at the canvas's origin, [alpha] strong, with its
  /// glow (a cream ring a pixel out) [glow] strong, or none.
  static void paint(ui.Canvas canvas, {double alpha = 1, double? glow}) {
    final paint = ui.Paint()..isAntiAlias = false;
    if (glow != null) {
      paint.color = Palette.glow3.withValues(alpha: glow);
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

/// Scout's note that another egg is on its way (`Letters.coming`,
/// `Deliveries.note`): the same folded letter as an egg's ([EggLetter]),
/// lying by itself on the moss at [at] (its foot's middle, art pixels) and
/// glowing to be read ([TerrariumGame.noteAt]). Come while the jar's open
/// it blows in through the window as a drift's leaves do ([blowIn],
/// [DebrisSprite.blownAt]): carried in from above the art's top, then let
/// go to swing down like a falling leaf, over everything till it's low,
/// and it settles with a pixel's hop. Read, it hops up and fades ([read]).
/// With Reduce Motion it's just there, then gone.
class ScoutNote extends PositionComponent with HasGameReference<TerrariumGame> {
  ScoutNote({required this.at, bool blowIn = false}) : _blowing = blowIn {
    size = Vector2(
      EggLetter.cols * EggLetter.px,
      EggLetter.rows * EggLetter.px,
    );
  }

  final ui.Offset at;
  final bool _blowing;

  /// Where it blows in from: how far left of where it'll lie, and how far
  /// above the art's top, in art pixels.
  static const blowAside = 70.0, blowAbove = 30.0;

  /// It swings [blowSwings] times each way out to [blowSway], floating up
  /// [blowBob] at each end, and lands with a hop [settleHop] high over
  /// [settleTime] seconds.
  static const blowSwings = 3, blowSway = 11.0, blowBob = 4.0;
  static const settleHop = 2.0, settleTime = 0.25;

  /// Seconds its way in takes: a leaf's pace ([DebrisSprite.blowSpeed],
  /// [DebrisSprite.blowSettle]).
  double get blowTime =>
      _start.distance / DebrisSprite.blowSpeed + DebrisSprite.blowSettle;

  /// Its offset from where it lies as it starts in: across and up.
  ui.Offset get _start => ui.Offset(-blowAside, at.dy + blowAbove);

  double _time = 0;
  double? _leftAt;

  /// Read: it hops up and fades ([EggLetter.leaveTime]).
  void read() => _leftAt ??= game.reduceMotion ? -EggLetter.leaveTime : _time;

  double? get _leaving {
    final left = _leftAt;
    if (left == null) return null;
    return ((_time - left) / EggLetter.leaveTime).clamp(0.0, 1.0);
  }

  /// Whether it has landed (or never blew in).
  bool get landed => !_blowing || game.reduceMotion || _time >= blowTime;

  /// Whether it's lying there to be read: landed and not read yet.
  bool get waiting => _leftAt == null;

  /// Its box in art pixels, for a finger.
  ui.Rect get box => ui.Rect.fromLTWH(position.x, position.y, size.x, size.y);

  /// Its offset from where it lies now: across (right is plus) and up.
  ui.Offset get _off {
    if (!landed) {
      return DebrisSprite.blownAt(
        _start,
        _time / blowTime,
        swings: blowSwings,
        sway: blowSway,
        bob: blowBob,
      );
    }
    final since = _blowing && !game.reduceMotion ? _time - blowTime : null;
    if (since != null && since < settleTime) {
      return ui.Offset(0, settleHop * math.sin(math.pi * since / settleTime));
    }
    return ui.Offset(0, (_leaving ?? 0) * 10);
  }

  @override
  void update(double dt) {
    _time += dt;
    final off = _off;
    position = Vector2(
      TerrariumArt.snapCoarse(at.dx + off.dx - size.x / 2),
      TerrariumArt.snapCoarse(at.dy - size.y - off.dy),
    );
    priority = off.dy > DebrisSprite.blowOverFrom
        ? Depth.guide
        : Depth.of(at.dy);
    if (_leaving == 1) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final leaving = _leaving;
    EggLetter.paint(
      canvas,
      alpha: leaving == null ? 1 : 1 - leaving,
      glow: leaving != null || !landed
          ? null
          : game.reduceMotion
          ? 0.6
          : 0.35 +
                0.35 *
                    (1 + math.sin(2 * math.pi * _time / EggLetter.glowEvery)) /
                    2,
    );
  }
}
