import 'dart:ui' as ui;

/// Something drawn into the art's contact shadows each time it changes
/// ([LitArt.relight]), so the moss under it steps darker on its ramps and
/// stays on the palette: a critter's shadow, the debris's shadows, the
/// rake's furrows. Drawn as contact-shadow gray (steps over the shader's
/// shade steps), the darker of it and what's there.
abstract interface class GroundMark {
  /// What it looks like now: when this changes, the art is relit.
  Object get look;

  /// The art pixels it may cover.
  ui.Rect get area;

  /// Where it sorts: a hill or rock sorted in front of it covers it, so
  /// it's cut out where that's drawn.
  int get priority;

  /// Draws it in jar coordinates.
  void paint(ui.Canvas canvas);
}
