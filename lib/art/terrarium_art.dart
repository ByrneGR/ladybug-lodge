import 'dart:ui';

/// The terrarium background's geometry, in native art pixels.
///
/// The scene's world coordinates are art pixels with the art's top-left at
/// (0, 0). Keep these in step with `art/pipeline/build_background.py`.
abstract final class TerrariumArt {
  static const artFile = 'terrarium.png';
  static const roomFile = 'room.png';

  /// The art's normal map and the palette's light ramps
  /// (`art/pipeline/build_lighting.py`).
  static const normalFile = 'terrarium_normal.png';
  static const rampsFile = 'light_ramps.png';

  /// The art's contact shadows and ambient occlusion: how many light-ramp
  /// steps darker each pixel is where it meets a hill, rock or pebble
  /// (`build_lighting.py`, `SceneLight.shadeSteps`).
  static const occlusionFile = 'terrarium_occlusion.png';

  /// How far back each pixel of the ground is, for the haze over the far
  /// hills (aerial perspective): 0 at the front hills, 1 at the furthest
  /// back (`build_lighting.py`, `SceneLight.hazeStrength`).
  static const depthFile = 'terrarium_depth.png';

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

  /// The four window panes (the sky). The pipeline moves the window to be
  /// centered over the jar (`WINDOW_SHIFT`).
  static const windowPanes = [
    Rect.fromLTRB(17, 0, 79, 42),
    Rect.fromLTRB(93, 0, 160, 42),
    Rect.fromLTRB(17, 57, 79, 119),
    Rect.fromLTRB(93, 57, 160, 119),
  ];

  /// Lit windows in the town through the glass, centered on each. The
  /// pipeline snaps the town at its own grid offset (`resnap_town`), which
  /// sets it half a pixel left of the rest of the art.
  static const townWindows = [
    Offset(27.5, 115.5),
    Offset(37.5, 111.5),
    Offset(49, 113.5),
    Offset(65.5, 114),
    Offset(72, 116),
    Offset(108.5, 111.5),
    Offset(116.5, 117),
    Offset(141, 112.5),
    Offset(143, 116),
    Offset(156.5, 111.5),
    Offset(124.5, 105), // the church steeple's (`STEEPLE`)
  ];

  /// The part of the jar that always stays on screen: every planting spot
  /// and almost every path. The fit scales this to the screen's width; the
  /// jar's sides beyond it are reached by sliding sideways.
  static const core = Rect.fromLTRB(14, 0, 162, 264);

  /// How far past the art's sides the view may slide (a little wall).
  static const panMargin = 4.0;

  /// Where the moss and paths are: the band critters and plants live in.
  static const groundBand = Rect.fromLTRB(0, 125, 176, 214);
}
