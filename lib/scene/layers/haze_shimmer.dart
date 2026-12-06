import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// A very slight shimmer in the haze over the far hills behind the town,
/// like the day's warmth still rising ([TerrariumArt.hazeShimmer]): each
/// row of the hills' ridge and the sky above it ([TerrariumArt.hazeFile])
/// slides sideways a little on a slow wave, so the ridge line wavers.
///
/// A row slides less than an art pixel, to the nearest physical pixel
/// (like the clouds), so only edges move, crisp. Its pixels land only on
/// other hill and sky pixels (a `dstIn` of the same cut), never on the
/// town; where a row slides off, the art underneath shows. The panes are
/// unlit, so it's drawn as painted; the grade goes over it. How much it
/// shimmers is `Lighting.shimmer` (none at night). With Reduce Motion it
/// holds still, as painted.
class HazeShimmer extends Component with HasGameReference<TerrariumGame> {
  HazeShimmer({required this.haze}) : super(priority: Depth.haze);

  /// The ridge and sky it moves, clear elsewhere (the art's size).
  final ui.Image haze;

  /// Seconds of shimmer so far.
  double time = 0;

  @override
  void update(double dt) {
    if (!game.reduceMotion) time += dt;
  }

  int get _scale => game.fit?.scale ?? 1;

  /// How far [row] is slid right now, art pixels, to the nearest physical
  /// pixel (0 with Reduce Motion, at night, or outside its rows).
  double shiftOf(int row) {
    final wave = TerrariumArt.hazeShimmer;
    if (row < wave.top || row >= wave.bottom || game.reduceMotion) return 0;
    final reach = wave.reach * game.lighting.shimmer;
    // Rows ripple in coarse pairs, as the haze was cut before the art went
    // fine.
    final phase =
        2 * math.pi * time / wave.period +
        (row ~/ TerrariumArt.coarse) * wave.rowPhase;
    final scale = _scale;
    return (reach * math.sin(phase) * scale).roundToDouble() / scale;
  }

  static final _mask = ui.Paint()
    ..blendMode = ui.BlendMode.dstIn
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  /// The lower panes, where the far hills are.
  static final panes = TerrariumArt.windowPanes.sublist(2);

  @override
  void render(ui.Canvas canvas) {
    final wave = TerrariumArt.hazeShimmer;
    final shifts = [
      for (var row = wave.top; row < wave.bottom; row++) shiftOf(row),
    ];
    if (shifts.every((s) => s == 0)) return;
    final bounds = ui.Rect.fromLTRB(
      panes.first.left,
      wave.top.toDouble(),
      panes.last.right,
      wave.bottom.toDouble(),
    );
    canvas.saveLayer(bounds, ui.Paint());
    for (final pane in panes) {
      canvas.save();
      canvas.clipRect(pane, doAntiAlias: false);
      for (var i = 0; i < shifts.length; i++) {
        if (shifts[i] == 0) continue;
        final row = ui.Rect.fromLTRB(
          pane.left - 2,
          (wave.top + i).toDouble(),
          pane.right + 2,
          (wave.top + i + 1).toDouble(),
        );
        canvas.drawImageRect(
          haze,
          row,
          row.shift(ui.Offset(shifts[i], 0)),
          TerrariumGame.crisp,
        );
      }
      canvas.restore();
    }
    // Only onto the hills and sky: the town stays as it is.
    canvas.drawImageRect(haze, bounds, bounds, _mask);
    canvas.restore();
  }
}
