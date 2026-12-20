import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/day_palettes.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// A star in the night's sky brightening and dimming once.
class Twinkle {
  Twinkle(this.at, this.life);

  /// Its coarse pixel's top-left ([NightPalette.stars]).
  final ui.Offset at;

  /// Seconds it twinkles.
  final double life;
  double age = 0;

  bool get done => age >= life;

  /// How bright, 0 to 1 and back.
  double get brightness => math.sin(math.pi * (age / life).clamp(0, 1));
}

/// Stars twinkling on a starry day through the window (`WindowDay.starry`,
/// the night): every so often one of the view's stars ([NightPalette.stars])
/// brightens, at its peak throwing a little cross, and dims again. Drawn
/// over the view and under the clouds (so a cloud drifting by hides them),
/// on whole coarse pixels in the night's own colors, fading in and out with
/// the day as the view dissolves. With Reduce Motion they hold still.
class StarTwinkle extends Component with HasGameReference<TerrariumGame> {
  StarTwinkle({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.view);

  final math.Random _random;
  final twinkles = <Twinkle>[];

  /// Seconds between one star's twinkle and the next, how many at once,
  /// and how long each lasts.
  static const every = (0.25, 0.9);
  static const most = 3;
  static const life = (0.8, 1.6);

  double _wait = 0;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  /// How much of the view is a starry day's now, 0 to 1.
  double get amount {
    final shown = game.windowDay;
    var sum = 0.0;
    for (final (i, day) in WindowDays.all.indexed) {
      if (day.starry) sum += shown.showing(i);
    }
    return sum;
  }

  /// Whether they're twinkling at all.
  bool get twinkling => !game.reduceMotion && amount > 0;

  @override
  void update(double dt) {
    if (!twinkling) {
      twinkles.clear();
      return;
    }
    for (final t in twinkles) {
      t.age += dt;
    }
    twinkles.removeWhere((t) => t.done);
    _wait -= dt;
    if (_wait <= 0 && twinkles.length < most) {
      _wait = _between(every);
      twinkle();
    }
  }

  /// A star starts twinkling now (one not already).
  void twinkle() {
    final stars = NightPalette.stars;
    if (stars.isEmpty) return;
    final at = stars[_random.nextInt(stars.length)];
    if (twinkles.any((t) => t.at == at)) return;
    twinkles.add(Twinkle(at, _between(life)));
  }

  static const double _c = TerrariumArt.coarse * 1.0;

  @override
  void render(ui.Canvas canvas) {
    if (!twinkling) return;
    final a = amount;
    ui.Paint paint(ui.Color c) => ui.Paint()
      ..color = c.withValues(alpha: a)
      ..isAntiAlias = false;
    final star = paint(NightPalette.star);
    final dim = paint(NightPalette.starDim);
    for (final t in twinkles) {
      final b = t.brightness;
      if (b < 0.3) continue;
      canvas.drawRect(t.at & const ui.Size(_c, _c), star);
      if (b > 0.75) {
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          canvas.drawRect(
            (t.at + ui.Offset(dx * _c, dy * _c)) & const ui.Size(_c, _c),
            dim,
          );
        }
      }
    }
  }
}
