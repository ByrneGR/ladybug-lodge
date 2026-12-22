import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A sprite drawn crisp at about [zoom] logical pixels a pixel, as whole
/// physical pixels; for a sheet, its [frame] of [frames] side by side
/// (the first unless said), or in rows of [columns].
class PixelSprite extends StatelessWidget {
  const PixelSprite({
    required this.asset,
    required this.size,
    this.frames = 1,
    int? columns,
    this.zoom = 1.5,
    this.frame = 0,
    super.key,
  }) : columns = columns ?? frames;
  final String asset;
  final Size size;
  final int frames;

  /// How many of its [frames] are in a row (all of them, unless said).
  final int columns;

  /// Which of its [frames] it shows, from the left, then down.
  final int frame;

  /// About how many logical pixels one of its pixels is shown.
  final double zoom;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (zoom * ratio).round()) / ratio;
    final rows = (frames / columns).ceil();
    return SizedBox(
      width: size.width * pixel,
      height: size.height * pixel,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxWidth: size.width * pixel * columns,
          maxHeight: size.height * pixel * rows,
          child: Transform.translate(
            offset: Offset(
              -size.width * pixel * (frame % columns),
              -size.height * pixel * (frame ~/ columns),
            ),
            child: Image.asset(
              asset,
              width: size.width * pixel * columns,
              height: size.height * pixel * rows,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.none,
            ),
          ),
        ),
      ),
    );
  }
}
