import 'dart:ui';

/// Which way a headlamp shines: to the side (where its wearer faces), out
/// toward us, or away from us, up the screen (only its strap shows).
enum HeadlampWay { side, front, back }

/// Where the headlamp on a carpenter ant's hard hat is in one of its frames
/// (`headlampSpots`): its lens's middle on the frame's canvas, facing
/// right, and which way it shines.
class HeadlampSpot {
  const HeadlampSpot(this.x, this.y, this.way);

  final double x;
  final double y;
  final HeadlampWay way;

  /// The lens's middle on a canvas [width] across, mirrored facing [left].
  Offset on(double width, {required bool left}) =>
      Offset(left ? width - x : x, y);
}
