import 'dart:ui';

/// The terrarium background's geometry, in native art pixels.
///
/// The scene's world coordinates are art pixels with the art's top-left at
/// (0, 0). Keep these in step with `art/pipeline/build_background.py`.
abstract final class TerrariumArt {
  static const artFile = 'terrarium.png';
  static const roomFile = 'room.png';

  /// The background's true pixel size.
  static const size = Size(176, 264);

  /// The room drawn around the jar, and its top-left in art pixels.
  static const roomSize = Size(216, 480);
  static const roomOrigin = Offset(-20, -108);

  static Rect get roomRect => roomOrigin & roomSize;

  /// The inside of the glass jar (its outline runs along this shape).
  static final glass = RRect.fromLTRBAndCorners(
    1.5,
    -1,
    174.5,
    257.5,
    topLeft: const Radius.elliptical(18, 31),
    topRight: const Radius.elliptical(19, 31),
    bottomLeft: const Radius.elliptical(26, 21),
    bottomRight: const Radius.elliptical(26, 21),
  );

  /// The four window panes (the sky).
  static const windowPanes = [
    Rect.fromLTRB(24, 0, 86, 42),
    Rect.fromLTRB(100, 0, 167, 42),
    Rect.fromLTRB(24, 57, 86, 119),
    Rect.fromLTRB(100, 57, 167, 119),
  ];

  /// Lit windows in the town through the glass, centered on each.
  static const townWindows = [
    Offset(35, 115.5),
    Offset(45, 111.5),
    Offset(56.5, 113.5),
    Offset(73, 114),
    Offset(79.5, 116),
    Offset(116, 111.5),
    Offset(124, 117),
    Offset(148.5, 112.5),
    Offset(150.5, 116),
    Offset(164, 111.5),
  ];

  /// The part of the jar that always stays on screen: every planting spot
  /// and almost every path. The fit scales this to the screen's width; the
  /// jar's sides beyond it are reached by sliding sideways.
  static const core = Rect.fromLTRB(14, 0, 162, 264);

  /// The middle of the window frame (the pipeline's WINDOW_LEFT/RIGHT,
  /// 18 to 172). It's a little right of the jar's middle; the view rests
  /// centered on it, so the window looks even.
  static const windowCenterX = 95.0;

  /// How far past the art's sides the view may slide (a little wall).
  static const panMargin = 4.0;

  /// Where the moss and paths are: the band critters and plants live in.
  static const groundBand = Rect.fromLTRB(0, 125, 176, 214);
}
