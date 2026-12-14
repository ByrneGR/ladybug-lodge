import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A sprite drawn crisp at about [zoom] logical pixels a pixel, as whole
/// physical pixels; for a sheet, its first of [frames] side by side.
class PixelSprite extends StatelessWidget {
  const PixelSprite({
    required this.asset,
    required this.size,
    this.frames = 1,
    this.zoom = 1.5,
    super.key,
  });
  final String asset;
  final Size size;
  final int frames;

  /// About how many logical pixels one of its pixels is shown.
  final double zoom;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (zoom * ratio).round()) / ratio;
    return SizedBox(
      width: size.width * pixel,
      height: size.height * pixel,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxWidth: size.width * pixel * frames,
          child: Image.asset(
            asset,
            width: size.width * pixel * frames,
            height: size.height * pixel,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.none,
          ),
        ),
      ),
    );
  }
}
