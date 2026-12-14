import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/saw.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The shears' cut lines, after v1's, while they're out
/// (`TerrariumGame.trimming`): each whole dried piece's line
/// (`TerrariumGame.cutLines`, at least [Saw.leastLength]) dashed in cream
/// with an ink edge, in a ring of dots turning slowly round it, so the
/// ones left are easy to find; a line part sawn shows its notch, ink from
/// the middle out, longer with each stroke. Everything breathes slowly;
/// with Reduce Motion it holds still. Saw strokes shake loose a few specks
/// ([dust]) that fall away. All on whole art pixels, at [Depth.guide].
class CutGuide extends Component with HasGameReference<TerrariumGame> {
  CutGuide() : super(priority: Depth.guide);

  double _t = 0;

  /// How long a breath of the lines takes, in seconds.
  static const breath = 2.0;

  /// How far the ring reaches past each end of its line, and the least
  /// it's drawn, in art pixels.
  static const ringPad = 5.0, ringLeast = 9.0;

  /// How far apart, along the ring, its dots and gaps are, art pixels.
  static const ringStep = 1.5;

  /// How fast the ring turns, radians a second.
  static const ringTurn = 0.4;

  final _specks = <({ui.Offset at, ui.Offset v, double t, ui.Color color})>[];

  /// How long a speck of saw dust lasts, and how fast it falls.
  static const speckLife = 0.5, speckGravity = 120.0;

  static const _speckColors = [Palette.dirt5, Palette.dirt2, Palette.cream3];

  /// A saw stroke at [at] (the line's middle) toward [side] (-1 or 1):
  /// a few specks fly off (not with Reduce Motion).
  void dust(ui.Offset at, int side, math.Random random) {
    if (game.reduceMotion) return;
    for (var i = 0; i < 3; i++) {
      _specks.add((
        at: at,
        v: ui.Offset(
          (side == 0 ? 1 : side) * (10 + random.nextDouble() * 18),
          -12 - random.nextDouble() * 16,
        ),
        t: 0,
        color: _speckColors[random.nextInt(_speckColors.length)],
      ));
    }
  }

  @override
  void update(double dt) {
    _t += dt;
    for (var i = _specks.length - 1; i >= 0; i--) {
      final s = _specks[i];
      final t = s.t + dt;
      if (t >= speckLife) {
        _specks.removeAt(i);
        continue;
      }
      _specks[i] = (
        at: s.at + s.v * dt,
        v: s.v + ui.Offset(0, speckGravity * dt),
        t: t,
        color: s.color,
      );
    }
  }

  /// How bright the lines are now, 0 to 1.
  double get pulse =>
      game.reduceMotion ? 1 : 0.5 + 0.5 * math.sin(2 * math.pi * _t / breath);

  static void _dot(ui.Canvas canvas, ui.Offset p, ui.Paint paint) =>
      canvas.drawRect(
        ui.Rect.fromLTWH(p.dx.floorToDouble(), p.dy.floorToDouble(), 1, 1),
        paint,
      );

  static ui.Offset _round(ui.Offset p) =>
      ui.Offset(p.dx.roundToDouble(), p.dy.roundToDouble());

  /// The whole pixels along [from] to [to], one a step.
  static List<ui.Offset> pixelsAlong(ui.Offset from, ui.Offset to) {
    final n = math.max(1, (to - from).distance.ceil());
    return [
      for (var i = 0; i <= n; i++)
        ui.Offset(
          (from.dx + (to.dx - from.dx) * i / n).roundToDouble(),
          (from.dy + (to.dy - from.dy) * i / n).roundToDouble(),
        ),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    final speck = ui.Paint();
    for (final s in _specks) {
      speck.color = s.color.withValues(alpha: 1 - s.t / speckLife);
      _dot(canvas, s.at, speck);
    }
    if (!game.trimming) return;
    final k = pulse;
    final ink = ui.Paint()..color = Palette.ink0.withValues(alpha: 0.7);
    final cream = ui.Paint()
      ..color = ui.Color.lerp(Palette.cream2, Palette.cream3, k)!;
    final ring = ui.Paint()
      ..color = Palette.cream3.withValues(alpha: 0.7 + 0.3 * k);
    final notch = ui.Paint()..color = Palette.ink0;
    final shade = ui.Paint()..color = Palette.ink0.withValues(alpha: 0.35);
    final turn = game.reduceMotion ? 0.0 : _t * ringTurn;
    for (final raw in game.cutLines) {
      final line = Saw.stretched(raw);
      final mid = (line.from + line.to) / 2;
      final r = math.max(
        ringLeast,
        (line.to - line.from).distance / 2 + ringPad,
      );
      final count = math.max(16, (2 * math.pi * r / ringStep).round());
      final dots = <ui.Offset>{
        for (var i = 0; i < count; i += 2)
          _round(
            mid +
                ui.Offset(
                      math.cos(turn + i * 2 * math.pi / count),
                      math.sin(turn + i * 2 * math.pi / count),
                    ) *
                    r,
          ),
      };
      for (final p in dots) {
        _dot(canvas, p + const ui.Offset(0, 1), shade);
      }
      for (final p in dots) {
        _dot(canvas, p, ring);
      }
      final pixels = pixelsAlong(line.from, line.to);
      final dashes = [
        for (final (i, p) in pixels.indexed)
          if ((i ~/ 2).isEven) p,
      ];
      for (final p in dashes) {
        for (final d in const [
          ui.Offset(-1, 0),
          ui.Offset(1, 0),
          ui.Offset(0, -1),
          ui.Offset(0, 1),
        ]) {
          _dot(canvas, p + d, ink);
        }
      }
      for (final p in dashes) {
        _dot(canvas, p, cream);
      }
      final sawn = game.saw.progress(raw);
      if (sawn > 0) {
        final half = (line.to - line.from) / 2 * sawn;
        for (final p in pixelsAlong(mid - half, mid + half)) {
          _dot(canvas, p, notch);
        }
      }
    }
  }
}
