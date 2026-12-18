import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// The clouds in the window's sky, drifting slowly right and wrapping round
/// ([TerrariumArt.cloudBands]): an art pixel or so a second, slow enough
/// to be calm but plain to see.
///
/// The pipeline splits them from the painted sky (`split_clouds`), so the
/// art's sky behind them is clear. They're drawn over it only on its sky
/// pixels ([TerrariumArt.skyFile]), so the frame, the glass's outline and
/// the town stay in front. The panes are unlit (their normal map's response
/// is 0: the sky glows on its own), so the clouds are drawn as painted,
/// just as the lit art draws the sky; the sun glow, sky tint and the
/// frame's grade over them are the same as over the sky.
///
/// They're drawn at their place to the nearest physical pixel, like the
/// critters, so they glide and stay crisp. With Reduce Motion they hold
/// still, as painted.
///
/// Each day through the window has its own clouds, where the midday's are
/// ([days], `WindowDays`): they dissolve into the next day's with the view.
class CloudLayer extends Component with HasGameReference<TerrariumGame> {
  CloudLayer({
    required ui.Image clouds,
    required this.sky,
    List<ui.Image>? days,
    this.dissolve,
  }) : days = days ?? [clouds],
       super(priority: Depth.clouds);

  /// Each day's cloud pixels, clear elsewhere (the art's size), in
  /// [WindowDays.all]'s order.
  final List<ui.Image> days;

  /// The midday's clouds, as painted.
  ui.Image get clouds => days.first;

  /// How a day dissolves into the next (none: only the first day shows).
  final Dissolve? dissolve;

  /// The sky they may cover: opaque where they may show (the art's size).
  final ui.Image sky;

  /// Seconds of drift so far.
  double time = 0;

  @override
  void update(double dt) {
    if (!game.reduceMotion) time += dt;
  }

  /// Physical pixels per art pixel (`PixelFit.scale`).
  int get _scale => game.fit?.scale ?? 1;

  /// How far [band]'s clouds have drifted right along its strip, in art
  /// pixels, 0 up to its period, to the nearest physical pixel.
  double shiftOf(CloudBand band) {
    final scale = _scale;
    final steps = (time * band.speed * scale).round();
    final period = (band.period * scale).round();
    return (steps % period) / scale;
  }

  static final _mask = ui.Paint()
    ..blendMode = ui.BlendMode.dstIn
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  void render(ui.Canvas canvas) {
    final d = dissolve;
    final parts = d == null ? const <DayPart>[(0, null)] : game.windowDay.parts;
    for (final (day, mask) in parts) {
      final clouds = days[day.clamp(0, days.length - 1)];
      for (final band in TerrariumArt.cloudBands) {
        if (d == null || mask == null) {
          _band(canvas, band, clouds);
        } else {
          d.draw(canvas, band.bounds, mask, () => _band(canvas, band, clouds));
        }
      }
    }
  }

  /// [band]'s clouds from [clouds], drifted, on the sky only.
  void _band(ui.Canvas canvas, CloudBand band, ui.Image clouds) {
    final bounds = band.bounds;
    final shift = shiftOf(band);
    canvas.saveLayer(bounds, ui.Paint());
    for (var i = 0; i < band.panes.length; i++) {
      final dest = band.rect(i);
      canvas.save();
      canvas.clipRect(dest, doAntiAlias: false);
      for (var j = 0; j < band.panes.length; j++) {
        final src = band.rect(j);
        // Pane j's sky, placed along the strip where pane i shows it.
        final dx = dest.left - src.left + band.start(j) - band.start(i) + shift;
        for (final wrap in const [-1, 0, 1]) {
          final at = src.shift(ui.Offset(dx + wrap * band.period, 0));
          if (!at.overlaps(dest)) continue;
          canvas.drawImageRect(clouds, src, at, TerrariumGame.crisp);
        }
      }
      canvas.restore();
    }
    // Only on the sky: the frame, glass outline and town stay in front.
    canvas.drawImageRect(sky, bounds, bounds, _mask);
    canvas.restore();
  }
}
