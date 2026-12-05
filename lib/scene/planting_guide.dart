import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/plants.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// While planting, a little mark on every square of the moss bed where a
/// [type] of plant could go (`TerrariumGame.openSpotsFor`): a pale mound of
/// a few pixels at the foot it would stand on, on whole art pixels, over
/// the ground and under the light. It glows softly in and out ([pulse]);
/// with Reduce Motion it holds still.
class PlantingGuide extends Component with HasGameReference<TerrariumGame> {
  PlantingGuide(this.type) : super(priority: Depth.guide);

  final PlantType type;

  /// Seconds for one glow in and out.
  static const pulse = 1.6;

  /// How opaque the marks are, faintest to brightest.
  static const faint = 0.55, bright = 0.95;

  double _time = 0;

  /// Where a [type] could stand now: each open square's foot, to the art
  /// pixel.
  List<ui.Offset> get spots => [
    for (final cell in game.openSpotsFor(type))
      switch (game.map.bed.footOf(type, cell)) {
        final f => ui.Offset(f.dx.roundToDouble(), f.dy.roundToDouble()),
      },
  ];

  /// How opaque the marks are now.
  double get opacity {
    if (game.reduceMotion) return bright;
    final k = (1 - math.cos(2 * math.pi * _time / pulse)) / 2;
    return faint + (bright - faint) * k;
  }

  @override
  void update(double dt) => _time += dt;

  @override
  void render(ui.Canvas canvas) {
    final a = opacity;
    final mound = ui.Paint()
      ..isAntiAlias = false
      ..color = Palette.cream3.withValues(alpha: a);
    final top = ui.Paint()
      ..isAntiAlias = false
      ..color = Palette.cream2.withValues(alpha: a);
    for (final s in spots) {
      canvas
        ..drawRect(ui.Rect.fromLTWH(s.dx - 1, s.dy - 1, 3, 1), mound)
        ..drawRect(ui.Rect.fromLTWH(s.dx, s.dy - 2, 1, 1), top);
    }
  }
}
