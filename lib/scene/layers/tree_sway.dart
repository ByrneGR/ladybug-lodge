import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// The near trees through the window leaning with the room's breeze: as a
/// gust rolls in at the window (`Breeze.gustAt`) their crowns lean its way
/// a pixel or two, a strip at a time across the view as it passes, and in
/// its breath between gusts they stir now and then.
///
/// Each crown's top rows ([crownsFile]'s red) lean the whole way, the rows
/// under them (its green) half as far. A leaning crown is drawn over the
/// view as it is, moved along; it may cover only its own tree, other trees
/// and what's behind them ([crownsFile]'s blue), so it never spills over a
/// house. The view under it stays, so a crown leaning off its place leaves
/// no gap. Each day's crowns are its own view's (`WindowDay.viewFile`, the
/// art's for the midday), drawn through the day's dissolve like the view.
/// With Reduce Motion they hold still.
class TreeSway extends Component with HasGameReference<TerrariumGame> {
  TreeSway({required this.cover, required this.dissolve, required this.days})
    : super(priority: Depth.treeSway);

  /// Written by `build_days.py`: the view's size.
  static const crownsFile = 'days/crowns.png';

  /// How wide each strip of the view that leans together is, art pixels.
  static const strip = 16.0;

  /// The row a strip's wind is felt at: about the trees' middle.
  static const windRow = 112.0;

  /// How far a crown's top leans in a full gust, art pixels, and how fast
  /// its lean follows the wind (a spring, per second).
  static const leanMost = 2.0;
  static const leanFollow = 3.0;

  /// The breath's share of a gust's lean.
  static const breathShare = 0.4;

  /// Where a leaning crown may cover ([crownsFile]'s blue), as alpha.
  final ui.Image cover;
  final Dissolve dissolve;

  /// Each day's crowns ([WindowDays.all]): its top rows and the rows under
  /// them, each an image the view's size, clear but for them.
  final List<(ui.Image, ui.Image)> days;

  /// How far each strip leans now, art pixels (+ is right).
  List<double> get leans => _leans;
  late final List<double> _leans = List.filled(strips, 0);

  static int get strips => (TerrariumArt.view.width / strip).ceil();

  /// The strip [i]'s left edge.
  static double stripLeft(int i) => TerrariumArt.view.left + i * strip;

  /// The trees, from [crowns] ([crownsFile]) and each day's view ([views],
  /// null for the art's own, [art]).
  static Future<TreeSway> load({
    required ui.Image crowns,
    required List<ui.Image?> views,
    required ui.Image art,
    required Dissolve dissolve,
  }) async {
    final view = TerrariumArt.view;
    final w = crowns.width, h = crowns.height;
    final rgba = (await crowns.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
    // Each channel as a mask of its own, its alpha the channel (a color
    // filter would do it as it's drawn, but not on every renderer).
    Future<ui.Image> maskOf(int channel) {
      final out = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        out[i * 4] = out[i * 4 + 1] = out[i * 4 + 2] = 255;
        out[i * 4 + 3] = rgba[i * 4 + channel];
      }
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        out,
        w,
        h,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      return done.future;
    }

    final top = await maskOf(0), mid = await maskOf(1);
    final keep = ui.Paint()..blendMode = ui.BlendMode.dstIn;
    Future<ui.Image> cut(ui.Image? day, ui.Image mask) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)
        ..saveLayer(ui.Offset.zero & view.size, ui.Paint());
      if (day == null) {
        canvas.drawImage(art, -view.topLeft, TerrariumGame.crisp);
      } else {
        canvas.drawImage(day, ui.Offset.zero, TerrariumGame.crisp);
      }
      canvas
        ..drawImage(mask, ui.Offset.zero, keep)
        ..restore();
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      picture.dispose();
      return image;
    }

    return TreeSway(
      cover: await maskOf(2),
      dissolve: dissolve,
      days: [
        for (final day in views) (await cut(day, top), await cut(day, mid)),
      ],
    );
  }

  static final _cover = ui.Paint()..blendMode = ui.BlendMode.dstIn;

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      _leans.fillRange(0, strips, 0);
      return;
    }
    final breeze = game.breeze;
    final follow = math.min(1.0, leanFollow * dt);
    for (var i = 0; i < strips; i++) {
      final p = ui.Offset(stripLeft(i) + strip / 2, windRow);
      final wind = breeze.gustAt(p) + breeze.breathNow(p) * breathShare;
      // The gusts roll down and to the right: the trees lean right.
      final goal = wind * leanMost;
      _leans[i] += (goal - _leans[i]) * follow;
    }
  }

  /// How far strip [i]'s top rows (band 0) and the rows under them (band
  /// 1) are moved now, whole art pixels.
  int shiftOf(int i, int band) =>
      (band == 0 ? _leans[i] : _leans[i] / 2).round();

  @override
  void render(ui.Canvas canvas) {
    var any = false;
    for (var i = 0; i < strips && !any; i++) {
      any = shiftOf(i, 0) != 0;
    }
    if (!any) return;
    final view = TerrariumArt.view;
    dissolve.drawDays(canvas, view, game.windowDay, (day) {
      canvas.saveLayer(view, ui.Paint());
      for (var band = 0; band < 2; band++) {
        final image = band == 0 ? days[day].$1 : days[day].$2;
        for (var i = 0; i < strips; i++) {
          final d = shiftOf(i, band).toDouble();
          if (d == 0) continue;
          canvas
            ..save()
            ..clipRect(
              ui.Rect.fromLTWH(stripLeft(i) + d, view.top, strip, view.height),
            )
            ..drawImage(
              image,
              view.topLeft.translate(d, 0),
              TerrariumGame.crisp,
            )
            ..restore();
        }
      }
      // Never over a house: only on trees and what's behind them.
      canvas
        ..drawImage(cover, view.topLeft, _cover)
        ..restore();
    });
  }
}
