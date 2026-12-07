import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import 'offscreen.dart';
import 'terrarium_game.dart';

/// The waterfall's water in motion ([TerrariumArt.water]): streaks running
/// down the falls, foam churning where they land, and rings spreading over
/// the pond, frames drawn by `art/pipeline/build_water.py`.
///
/// It draws nothing itself: the art takes its [frame] into its albedo
/// before it's lit ([over], `LitArt.relight`), so the water is lit, hazed
/// and shadowed just as the painted water was, and the waterfall's
/// occluder, cut from the lit art, shows it too. With Reduce Motion
/// [frame] is null and the art is as painted.
class Water extends Component with HasGameReference<TerrariumGame> {
  Water({
    required this.colors,
    required this.index,
    this.frames = TerrariumArt.water,
  });

  /// The frames as painted ([WaterFrames.file]).
  final ui.Image colors;

  /// The same as palette indices, as the light shader reads them.
  final ui.Image index;

  final WaterFrames frames;

  /// Seconds of flowing so far.
  double time = 0;

  @override
  void update(double dt) {
    if (!game.reduceMotion) time += dt;
  }

  /// The frame to show now, or null for the painting (Reduce Motion).
  int? get frame => game.reduceMotion ? null : frames.frameAt(time);

  /// [base] (the art, as painted or as palette indices) with frame [n]'s
  /// water over it, from [sheet] ([colors] or [index], to match). The
  /// caller owns the image.
  ui.Image over(ui.Image base, ui.Image sheet, int n) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawImage(base, ui.Offset.zero, TerrariumGame.crisp)
      ..drawImageRect(sheet, frames.cell(n), frames.rect, TerrariumGame.crisp);
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, base.width, base.height);
    picture.dispose();
    return out;
  }
}
