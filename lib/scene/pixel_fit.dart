import 'dart:math' as math;
import 'dart:ui';

import '../art/terrarium_art.dart';

/// How the art fits the screen: scaled up by a whole number of *physical*
/// pixels per art pixel, and placed on a whole physical pixel, so every art
/// pixel is a crisp square.
///
/// The scale is the largest whole number at which the whole art still fits;
/// the room around the jar fills what's left.
class PixelFit {
  const PixelFit({
    required this.scale,
    required this.devicePixelRatio,
    required this.artOrigin,
    required this.screen,
  });

  /// Fits [art] (default: the terrarium) into a [screen] of logical size.
  factory PixelFit.of(
    Size screen,
    double devicePixelRatio, {
    Size art = TerrariumArt.size,
  }) {
    final physW = screen.width * devicePixelRatio;
    final physH = screen.height * devicePixelRatio;
    final scale = math.max(
      1,
      math.min((physW / art.width).floor(), (physH / art.height).floor()),
    );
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
