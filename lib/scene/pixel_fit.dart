import 'dart:math' as math;
import 'dart:ui';

import '../art/terrarium_art.dart';

/// How the art fits the screen: scaled up by a whole number of *physical*
/// pixels per art pixel, and placed on a whole physical pixel, so every art
/// pixel is a crisp square.
///
/// The scale is the largest whole number at which the jar's core
/// ([TerrariumArt.core]: every planting spot and almost every path) is
/// still as wide as the screen and the art no taller than it. On a phone the
/// jar's sides then run a little off-screen; [pan] slides the view sideways
/// to them, by whole physical pixels.
class PixelFit {
  const PixelFit({
    required this.scale,
    required this.devicePixelRatio,
    required this.artOrigin,
    required this.screen,
    this.pan = 0,
    this.panLimits = (0, 0),
  });

  /// Fits the terrarium into a [screen] of logical size, slid sideways by
  /// [pan] art pixels (positive looks right), kept within [panLimits].
  factory PixelFit.of(Size screen, double devicePixelRatio, {double pan = 0}) {
    const art = TerrariumArt.size;
    final physW = screen.width * devicePixelRatio;
    final physH = screen.height * devicePixelRatio;
    final scale = math.max(
      1,
      math.min(
        (physW / TerrariumArt.core.width).floor(),
        (physH / art.height).floor(),
      ),
    );

    // How far the view may slide: to the jar's edges and a little wall.
    final view = physW / scale;
    const margin = TerrariumArt.panMargin;
    final slack = math.max(0.0, (art.width + 2 * margin - view) / 2);
    final limits = (-slack, slack);

    // Whole physical pixels only, so the art stays crisp while sliding.
    final slid = (pan.clamp(-slack, slack) * scale).roundToDouble();
    final left = ((physW - art.width * scale) / 2).floorToDouble() - slid;
    final top = ((physH - art.height * scale) / 2).floorToDouble();
    return PixelFit(
      scale: scale,
      devicePixelRatio: devicePixelRatio,
      artOrigin: Offset(left / devicePixelRatio, top / devicePixelRatio),
      screen: screen,
      pan: slid / scale,
      panLimits: limits,
    );
  }

  /// Physical pixels per art pixel.
  final int scale;
  final double devicePixelRatio;

  /// Where the art's top-left lands on screen, in logical pixels.
  final Offset artOrigin;

  /// The screen's logical size.
  final Size screen;

  /// How far the view is slid sideways, in art pixels (after clamping and
  /// rounding to a whole physical pixel).
  final double pan;

  /// How far [pan] may go each way, in art pixels.
  final (double, double) panLimits;

  /// Where the view rests when nobody is dragging: centered on the window
  /// ([TerrariumArt.windowCenterX]) as far as [panLimits] allow, on a whole
  /// physical pixel.
  double get restPan {
    final want = TerrariumArt.windowCenterX - TerrariumArt.size.width / 2;
    return (want.clamp(panLimits.$1, panLimits.$2) * scale).roundToDouble() /
        scale;
  }

  /// Logical pixels per art pixel: the camera's zoom.
  double get zoom => scale / devicePixelRatio;

  /// The art-space point at the screen's top-left: the camera's position.
  Offset get cameraTopLeft => -artOrigin / zoom;

  /// The part of art space the screen shows.
  Rect get visible => cameraTopLeft & (screen / zoom);

  /// Converts a logical screen point to art pixels.
  Offset toArt(Offset screenPoint) => (screenPoint - artOrigin) / zoom;
}
