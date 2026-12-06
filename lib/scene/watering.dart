import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/plants.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// What a tap while watering did (`TerrariumGame.wateringTapAt`).
enum WateringTapKind {
  /// It watered a plant.
  watered,

  /// The plant's soil is still wet: [WateringTap.dryIn] says how long.
  stillWet,

  /// The plant is grown and needs no more.
  grown,

  /// It landed on no plant.
  missed,
}

/// What a tap while watering did, and to which plant.
class WateringTap {
  const WateringTap.missed()
    : kind = WateringTapKind.missed,
      name = '',
      number = 0,
      of = 0,
      step = 0,
      dryIn = null;
  const WateringTap.grown(this.name)
    : kind = WateringTapKind.grown,
      number = 0,
      of = 0,
      step = 0,
      dryIn = null;
  const WateringTap.stillWet(this.name, Duration this.dryIn)
    : kind = WateringTapKind.stillWet,
      number = 0,
      of = 0,
      step = 0;
  const WateringTap.watered(
    this.name, {
    required this.number,
    required this.of,
    this.step = 0,
  }) : kind = WateringTapKind.watered,
       dryIn = null;

  final WateringTapKind kind;

  /// The plant's kind, as the player calls it.
  final String name;

  /// Watered: which watering of its stage this was (from 1), [of] how many
  /// the stage takes.
  final int number, of;

  /// Watered: which watering of a run it was ([WateringRun], from 0).
  final int step;

  /// Still wet: how long until it's dry.
  final Duration? dryIn;

  /// A few words for the player about it, or null for a miss.
  String? get note => switch (kind) {
    WateringTapKind.watered => '$name · Watering $number of $of to grow',
    WateringTapKind.stillWet =>
      'Still wet · Water again in ${waitLabel(dryIn!)}',
    WateringTapKind.grown => '$name is all grown',
    WateringTapKind.missed => null,
  };

  /// A wait, short and plain: "2h 10m", "40m", "under a minute".
  static String waitLabel(Duration d) {
    final minutes = (d.inSeconds / 60).ceil();
    if (minutes < 1) return 'under a minute';
    final h = minutes ~/ 60, m = minutes % 60;
    if (h == 0) return '${m}m';
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

/// What a plant's card says about its soil at [now], after v1's: "All
/// grown", "Wet · Water again in 40m", "Needs water", or on the last
/// watering of a stage, "Needs water · Last one!".
String soilNote(PlantType type, Plant plant, DateTime now) {
  final steps = plant.wateringSteps(type, now);
  if (steps == null) return 'All grown';
  if (plant.dryIn(type, now) case final wait?) {
    return 'Wet · Water again in ${WateringTap.waitLabel(wait)}';
  }
  if (steps.needed > 1 && steps.done == steps.needed - 1) {
    return 'Needs water · Last one!';
  }
  return 'Needs water';
}

/// A run of waterings: each one within [gap] of the last is a step up (a
/// wider splash, more drops, bubbles from the third on, a firmer tap), and
/// a run [cheerAt] long has the jar's bugs cheer.
abstract final class WateringRun {
  static const gap = Duration(milliseconds: 1400);

  /// A run this long has the bugs nearest the plant cheer.
  static const cheerAt = 5;

  /// How many bugs cheer, nearest first.
  static const cheerers = 3;

  /// How much wider a splash is on [step]: up to 1.4 times.
  static double splashScale(int step) => 1 + 0.1 * math.min(step, 4);

  /// How many drops a splash on [step] throws: 6, up to 10.
  static int splashDrops(int step) => 6 + math.min(step, 4);

  /// How many bubbles rise from the soil on [step]: none before the third.
  static int bubbles(int step) => step < 2 ? 0 : math.min(step, 4);

  /// How hard the haptic tap is on [step]: 0 light, 1 medium, 2 heavy.
  static int tap(int step) => switch (step) {
    < 2 => 0,
    < 4 => 1,
    _ => 2,
  };
}

/// Water splashing onto a plant's soil at [foot]: drops arc down onto it,
/// a ripple spreads across the soil, and late in a run ([step]) bubbles
/// rise. All on whole art pixels, in the sky's lavender (water at sunset)
/// with cream glints, over the ground and under the light. It removes
/// itself when done.
class WaterSplash extends Component with HasGameReference<TerrariumGame> {
  WaterSplash(this.foot, {this.step = 0, this.width = 22})
    : super(priority: Depth.guide + 1);

  /// Where the plant meets its soil, in art pixels.
  final ui.Offset foot;

  /// Which watering of a run this is (from 0).
  final int step;

  /// The soil's width, in art pixels.
  final double width;

  /// How long the whole splash lasts, in seconds.
  static const duration = 0.95;

  static const water = Palette.dusk2, glint = Palette.cream3;

  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    if (_time >= duration) removeFromParent();
  }

  /// The drops in the air at [time] seconds: each one's art pixel, and
  /// whether it's the glint at its top.
  static List<(int, int)> dropsAt(
    double time,
    ui.Offset foot,
    double width,
    int step,
  ) {
    final w = width * WateringRun.splashScale(step);
    final n = WateringRun.splashDrops(step);
    final out = <(int, int)>[];
    for (var i = 0; i < n; i++) {
      final fall = (time - i * 0.038 * 6 / n) / 0.26;
      if (fall < 0 || fall >= 1) continue;
      final x =
          foot.dx + w * (i - (n - 1) / 2) * 0.72 / n + (1 - fall) * w * 0.37;
      final y = foot.dy - w * (1 - fall * fall) * (0.6 + (i % 2) * 0.15);
      out.add((x.floor(), y.floor()));
    }
    return out;
  }

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint()..isAntiAlias = false;
    void px(int x, int y, ui.Color c, [double alpha = 1]) => canvas.drawRect(
      ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
      paint..color = c.withValues(alpha: alpha),
    );
    final w = width * WateringRun.splashScale(step);
    // Bubbles rising from the soil, late in a run.
    for (var i = 0; i < WateringRun.bubbles(step); i++) {
      final rise = (_time - 0.22 - i * 0.09) / 0.6;
      if (rise < 0 || rise >= 1) continue;
      final x = foot.dx + w * ((i.isEven ? -1 : 1) * (0.1 + 0.07 * i));
      final wobble = math.sin(rise * math.pi * 3 + i);
      final y = foot.dy - w * 0.5 * rise;
      px((x + wobble).floor(), y.floor(), water, 1 - rise * rise);
      px((x + wobble).floor(), y.floor() - 1, glint, 1 - rise * rise);
    }
    // The drops: a lavender pixel with a cream glint on top.
    for (final (x, y) in dropsAt(_time, foot, width, step)) {
      px(x, y, water);
      px(x, y - 1, glint);
    }
    // A ripple across the soil: a ring of pixels growing and fading.
    final ripple = ((_time - 0.24) / 0.67).clamp(0.0, 1.0);
    if (ripple == 0 || ripple >= 1) return;
    final rx = w * (0.13 + ripple * 0.4), ry = math.max(1.0, rx * 0.25);
    final seen = <(int, int)>{};
    for (var a = 0; a < 48; a++) {
      final t = a / 48 * 2 * math.pi;
      final p = (
        (foot.dx + math.cos(t) * rx).floor(),
        (foot.dy + 1 + math.sin(t) * ry).floor(),
      );
      if (seen.add(p)) px(p.$1, p.$2, water, 0.75 * (1 - ripple));
    }
  }
}

/// While watering, a little drop over each plant whose soil is dry, so it's
/// plain which want water. It bobs up and down an art pixel (still with
/// Reduce Motion), on whole art pixels.
class WateringGuide extends Component with HasGameReference<TerrariumGame> {
  WateringGuide() : super(priority: Depth.guide);

  /// Seconds for one bob.
  static const bob = 1.2;

  /// How far over a plant's top the drop's bottom is, in art pixels.
  static const gap = 3;

  /// The drop, as rows of pixels: 0 clear, 1 water, 2 glint.
  static const drop = [
    [0, 1, 0],
    [1, 2, 1],
    [1, 1, 1],
    [0, 1, 0],
  ];

  double _time = 0;

  @override
  void update(double dt) => _time += dt;

  @override
  void render(ui.Canvas canvas) {
    final up = !game.reduceMotion && (_time / bob) % 1 < 0.5 ? 1 : 0;
    final paint = ui.Paint()..isAntiAlias = false;
    for (final top in game.thirstyTops()) {
      final left = top.dx.round() - 1;
      final bottom = top.dy.round() - gap - up;
      for (var r = 0; r < drop.length; r++) {
        for (var c = 0; c < drop[r].length; c++) {
          final v = drop[r][c];
          if (v == 0) continue;
          paint.color = v == 1 ? WaterSplash.water : WaterSplash.glint;
          canvas.drawRect(
            ui.Rect.fromLTWH(
              (left + c).toDouble(),
              (bottom - drop.length + r).toDouble(),
              1,
              1,
            ),
            paint,
          );
        }
      }
    }
  }
}
