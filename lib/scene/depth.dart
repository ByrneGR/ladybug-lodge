import 'package:flame/components.dart';

/// Draw order in the terrarium's world.
///
/// Fixed layers sit below and above a depth-sorted band, where anything
/// standing on the ground (props, plants and critters) is
/// ordered by the art row its foot rests on: lower on screen draws in front.
abstract final class Depth {
  static const room = 0;
  static const art = 1;

  /// The window's view as the day has it (`WindowView`), over the art's
  /// own midday.
  static const view = 2;

  /// What moves on the sea through the window (foam, glints, a boat) and
  /// the lighthouse's lamp: over the art's sea, under the clouds.
  static const sea = 3;

  /// The clouds drifting in the window's sky, over the art's sky and
  /// under the frame (they're drawn only on the sky's pixels).
  static const clouds = 4;

  /// Far birds crossing the window, in front of the clouds.
  static const birds = 5;

  /// The near trees' crowns through the window leaning with the breeze
  /// (`TreeSway`), over the sky and sea behind them and the far birds.
  static const treeSway = 6;

  /// The robin landing on the near roofs now and then (`RoofBird`), in
  /// front of the far birds.
  static const roofBird = 7;

  /// Litter flung out the window, sailing off into the view in front of
  /// the birds (drawn only in the window's opening, so its frame stays in
  /// front).
  static const outside = 8;

  /// Snow falling in the window's view on a snowy day (`Snowfall`), in
  /// front of everything out there.
  static const snow = 9;

  /// Drips, glints and a kite in the window's view on the rainbow day
  /// (`AfterRain`), with the snow.
  static const afterRain = 10;

  /// The cat napping on top of the window frame (`RoomCat`), its tail
  /// hanging in front of the view and everything in it.
  static const roomCat = 11;

  /// The cup of tea on the window's sill and its steam (`Teacup`), in the
  /// room in front of the view.
  static const sill = 12;

  /// The depth-sorted band starts here.
  static const ground = 1000;

  /// Where a plant could go, while planting: over everything on the
  /// ground, under the light.
  static const guide = 99990;

  /// Lighting and dust, over everything on the ground.
  static const sunGlow = 100000;

  /// The carpenter ants' headlamps at night (`HeadlampLight`), over the
  /// night's wash.
  static const headlamps = 100005;
  static const beams = 100010;
  static const dust = 100030;

  static const debug = 200000;

  /// Sixteen steps per art pixel, so sub-pixel feet still sort.
  static int of(double footY) => ground + (footY * 16).round();
}

/// A component in the depth-sorted band. Call [updateDepth] whenever [footY]
/// changes (a walking critter: every update).
mixin DepthSorted on Component {
  /// The art row this thing stands on.
  double get footY;

  void updateDepth() => priority = Depth.of(footY);
}
