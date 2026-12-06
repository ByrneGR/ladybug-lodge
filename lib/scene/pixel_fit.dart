import 'dart:math' as math;
import 'dart:ui';

import '../art/terrarium_art.dart';

/// How the art fits the screen: scaled up by a whole number of *physical*
/// pixels per art pixel, and placed on a whole physical pixel, so every art
/// pixel is a crisp square.
///
/// The scale is the largest multiple of [TerrariumArt.finest] at which the
/// jar's core ([TerrariumArt.core]: every planting spot and almost every
/// path) is still as wide as the screen and the art no taller than it, so
/// fine pixels (half an art pixel) are whole physical pixels too. On a phone
/// the jar's sides then run a little off-screen. A screen too small for
/// even that takes any whole number.
class PixelFit {
  const PixelFit({
    required this.scale,
    required this.devicePixelRatio,
    required this.artOrigin,
    required this.screen,
  });

  /// Fits the terrarium into a [screen] of logical size, centered.
  factory PixelFit.of(Size screen, double devicePixelRatio) {
    const art = TerrariumArt.size;
    final physW = screen.width * devicePixelRatio;
    final physH = screen.height * devicePixelRatio;
    int fits(int step) =>
        math.min(
          (physW / (TerrariumArt.core.width * step)).floor(),
          (physH / (art.height * step)).floor(),
        ) *
        step;
    final fine = fits(TerrariumArt.finest);
    final scale = math.max(1, fine > 0 ? fine : fits(1));

    final left = ((physW - art.width * scale) / 2).floorToDouble();
    final top = ((physH - art.height * scale) / 2).floorToDouble();
    return PixelFit(
      scale: scale,
      devicePixelRatio: devicePixelRatio,
      artOrigin: Offset(left / devicePixelRatio, top / devicePixelRatio),
      screen: screen,
    );
  }

  /// Physical pixels per art pixel.
  final int scale;
  final double devicePixelRatio;

  /// Where the art's top-left lands on screen, in logical pixels.
  final Offset artOrigin;

  /// The screen's logical size.
  final Size screen;

  /// Logical pixels per art pixel: the camera's zoom.
  double get zoom => scale / devicePixelRatio;

  /// The art-space point at the screen's top-left: the camera's position.
  Offset get cameraTopLeft => -artOrigin / zoom;

  /// The part of art space the screen shows.
  Rect get visible => cameraTopLeft & (screen / zoom);

  /// Converts a logical screen point to art pixels.
  Offset toArt(Offset screenPoint) => (screenPoint - artOrigin) / zoom;
}
