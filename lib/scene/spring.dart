import 'dart:math' as math;

/// How the scene's springs (the grass's bend, a plant's lean and step
/// aside) are stepped through a frame: [step] at most at a time, since a
/// spring stepped coarsely swings wider each step instead of settling.
abstract final class SpringSteps {
  /// The longest step, in seconds.
  static const step = 1 / 120;

  /// The most of a frame a spring moves through, in seconds. A longer one
  /// is the app coming back from idle or the device waking, sometimes many
  /// in a row: played in full they'd fling a spring out to infinity, and
  /// what it bends could never be drawn again.
  static const most = 0.1;

  /// How many steps to take for a frame of [dt] seconds, and how long each
  /// is.
  static (int, double) of(double dt) {
    final time = math.min(dt, most);
    final n = math.max(1, (time / step).ceil());
    return (n, time / n);
  }
}
