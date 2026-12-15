import 'dart:ui' as ui;

import '../art/palette.dart';
import '../world/egg_warmth.dart';

/// The colors of an egg's warmth, all on the palette: the ring and the
/// egg's glow share them. Warming, they deepen from a soft peach through
/// amber and orange to a warm coral-red ([heat]), never so deep it looks
/// too hot; after a warming they
/// cool back through orange to a gentle gold ([afterglow]).
abstract final class WarmTones {
  /// Cool to hot: peach, amber, orange, a warm coral-red.
  static const heat = [
    Palette.dirt6,
    Palette.dirt5,
    Palette.dirt4,
    Palette.glow3,
    Palette.glow2,
    Palette.shell4,
  ];

  /// Hot to golden: the warmth settling after a warming.
  static const afterglow = [Palette.shell4, Palette.glow2, Palette.glow3];

  /// An egg that wants warming glows in and out in this warm orange
  /// (`CritterSprite.wantsWarmth`).
  static const beckon = Palette.glow3;

  /// The empty part of the ring: a faint soft peach.
  static const track = Palette.dirt6;

  /// [heat]'s step for [k] (0 to 1), [lift] steps hotter.
  static int stepOf(double k, {int lift = 0}) =>
      ((k.clamp(0.0, 1.0) * (heat.length - 1)).round() + lift).clamp(
        0,
        heat.length - 1,
      );

  /// The color for [k] (0 to 1) along [heat], [lift] steps hotter.
  static ui.Color heatAt(double k, {int lift = 0}) =>
      heat[stepOf(k, lift: lift)];

  /// The color for [k] (0 hot, 1 golden) along [afterglow].
  static ui.Color coolingAt(double k) =>
      afterglow[(k.clamp(0.0, 1.0) * (afterglow.length - 1)).round()];

  /// The color [w] glows now: by its heat while it's warmed, cooling to
  /// gold once it's had its warming.
  static ui.Color of(EggWarmth w) =>
      w.cooled > 0 ? coolingAt(w.cooled) : heatAt(w.heat);
}
