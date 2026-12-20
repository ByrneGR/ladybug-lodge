import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// A little puff of moss where a finger looking for a hiding bug found
/// only moss (`TerrariumGame.seekTap`): a few specks hop up and out and
/// fade (a patch of ground changing, `TerrainTap`, puffs its own). Whole
/// coarse pixels in the moss's greens (or [colors] given), over the ground
/// ([Depth.guide]). Gone once it's played; none with Reduce Motion.
class SeekPuff extends Component with HasGameReference<TerrariumGame> {
  SeekPuff(
    this.at, {
    required math.Random random,
    List<ui.Color> colors = SeekPuff.colors,
  }) : _specks = [
         for (var i = 0; i < count; i++)
           (
             way: (i / count + random.nextDouble() * 0.15) * 2 * math.pi,
             reach:
                 reachRange.$1 +
                 random.nextDouble() * (reachRange.$2 - reachRange.$1),
             color: colors[random.nextInt(colors.length)],
           ),
       ],
       super(priority: Depth.guide);

  /// Where the finger landed, art pixels.
  final ui.Offset at;

  final List<({double way, double reach, ui.Color color})> _specks;

  /// How many specks, how far each goes (art pixels, least and most), how
  /// high they hop and how long it lasts, seconds.
  static const count = 7;
  static const reachRange = (5.0, 11.0);
  static const hop = 5.0, lasts = 0.45;

  static const colors = [Palette.turf3, Palette.turf5, Palette.moss6];

  /// Seconds in.
  double get time => _time;
  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    if (_time >= lasts) removeFromParent();
  }

  /// Each speck's top-left now, on the coarse grid, and how opaque it is.
  List<(ui.Offset, ui.Color, double)> get specks {
    final k = (_time / lasts).clamp(0.0, 1.0);
    final out = 1 - (1 - k) * (1 - k);
    return [
      for (final s in _specks)
        (
          ui.Offset(
            TerrariumArt.snapCoarse(at.dx + math.cos(s.way) * s.reach * out),
            TerrariumArt.snapCoarse(
              at.dy +
                  math.sin(s.way) * s.reach * out * 0.45 -
                  hop * math.sin(math.pi * k),
            ),
          ),
          s.color,
          1 - k,
        ),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    const px = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint();
    for (final (p, color, alpha) in specks) {
      paint.color = color.withValues(alpha: alpha);
      canvas.drawRect(p & const ui.Size(px, px), paint);
    }
  }
}
