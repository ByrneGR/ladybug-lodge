import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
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
      sprouted = false,
      dryIn = null;
  const WateringTap.grown(this.name)
    : kind = WateringTapKind.grown,
      number = 0,
      of = 0,
      step = 0,
      sprouted = false,
      dryIn = null;
  const WateringTap.stillWet(this.name, Duration this.dryIn)
    : kind = WateringTapKind.stillWet,
      number = 0,
      of = 0,
      step = 0,
      sprouted = false;
  const WateringTap.watered(
    this.name, {
    required this.number,
    required this.of,
    this.step = 0,
    this.sprouted = false,
  }) : kind = WateringTapKind.watered,
       dryIn = null;

  final WateringTapKind kind;

  /// The plant's kind, as the player calls it.
  final String name;

  /// Watered: which watering of its stage this was (from 1), [of] how many
  /// the stage takes; both 0 for a grown plant watered to grow its bites
  /// back.
  final int number, of;

  /// Watered: which watering of a run it was ([WateringRun], from 0).
  final int step;

  /// Watered: whether it was a seed, and sprouted.
  final bool sprouted;

  /// Still wet: how long until it's dry.
  final Duration? dryIn;

  /// A few words for the player about it, or null for a miss.
  String? get note => switch (kind) {
    WateringTapKind.watered =>
      sprouted
          ? '$name sprouted!'
          : of == 0
          ? '$name · Growing its bites back'
          : '$name · Watering $number of $of to grow',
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
/// watering of a stage, "Needs water · Last one!". Grown with bites out of
/// it: "Nibbled · Needs water", or while they grow back, "Wet · Growing
/// back 2 bites".
String soilNote(PlantType type, Plant plant, DateTime now) {
  if (plant.isSeed) return plant.sown ? 'Seed · Needs water' : 'Half sown';
  final steps = plant.wateringSteps(type, now);
  if (steps == null) {
    if (!plant.needsRegrowing(type, now)) return 'All grown';
    if (plant.dryIn(type, now) == null) return 'Nibbled · Needs water';
    final n = plant.bittenAt(type, now).total;
    return 'Wet · Growing back $n ${n == 1 ? 'bite' : 'bites'}';
  }
  if (plant.dryIn(type, now) case final wait?) {
    return 'Wet · Water again in ${WateringTap.waitLabel(wait)}';
  }
  if (steps.needed > 1 && steps.done == steps.needed - 1) {
    return 'Needs water · Last one!';
  }
  return 'Needs water';
}

/// A run of waterings: each one within [gap] of the last is a step up (a
/// wider splash, more drops, more sparkles, bubbles from the third on, a
/// firmer tap), and a run [cheerAt] long has the jar's bugs cheer.
abstract final class WateringRun {
  static const gap = Duration(milliseconds: 1400);

  /// A run this long has the bugs nearest the plant cheer.
  static const cheerAt = 5;

  /// How many bugs cheer, nearest first.
  static const cheerers = 3;

  /// How much wider a splash is on [step]: up to 1.4 times.
  static double splashScale(int step) => 1 + 0.1 * math.min(step, 4);

  /// How many drops a splash on [step] showers down: 9, up to 15.
  static int splashDrops(int step) => 9 + math.min(step, 4) * 3 ~/ 2;

  /// How many sparkles twinkle round the plant after it on [step]: 4, up to 8.
  static int sparkles(int step) => 4 + math.min(step, 4);

  /// How many bubbles rise from the soil on [step]: none before the third.
  static int bubbles(int step) => step < 2 ? 0 : math.min(step, 4);

  /// How hard the haptic tap is on [step]: 0 light, 1 medium, 2 heavy.
  static int tap(int step) => switch (step) {
    < 2 => 0,
    < 4 => 1,
    _ => 2,
  };
}

/// One drop of a [WaterSplash]: where it lands and when.
typedef SplashDrop = ({int x, int landY, double start, double startY});

/// Water showering onto a plant: chunky drops fall from over its [top]
/// onto its soil at [foot], each landing with a splat and a crown of two
/// droplets hopping out; a double ripple spreads across the soil, sparkles
/// twinkle round the plant, and late in a run ([step]) bubbles rise. All
/// on whole coarse pixels ([TerrariumArt.coarse], as it was drawn before
/// the art went fine: its shapes and timing are worked out in coarse
/// pixels, [drops] and [dropsAt] too), in the sky's lavender (water at
/// sunset) with cream glints, over the ground and under the light. It
/// removes itself when done.
class WaterSplash extends Component with HasGameReference<TerrariumGame> {
  WaterSplash(this.foot, {ui.Offset? top, this.step = 0, this.width = 44})
    : top = top ?? foot.translate(0, -40),
      super(priority: Depth.guide + 1);

  /// Where the plant meets its soil, in art pixels.
  final ui.Offset foot;

  /// The top of the plant: the drops start a little over it.
  final ui.Offset top;

  /// Which watering of a run this is (from 0).
  final int step;

  /// The soil's width, in art pixels.
  final double width;

  /// How long the whole splash lasts, in seconds.
  static const duration = 1.35;

  /// Seconds over which the drops set off, first to last.
  static const shower = 0.4;

  /// Seconds a drop takes to fall, speeding up as it goes.
  static const fallTime = 0.26;

  /// Seconds a landing's crown hops out.
  static const crownTime = 0.24;

  /// How far over the plant's top the drops start, in coarse pixels.
  static const over = 8;

  static const water = Palette.dusk2,
      bright = Palette.dusk4,
      glint = Palette.cream3;

  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    if (_time >= duration) removeFromParent();
  }

  /// A little hash for spreading drops and sparkles evenly but not in rows.
  static double _jitter(int i, int salt) {
    final v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// Every drop of a splash: spread across the soil (shuffled, so they
  /// don't land left to right), setting off over [shower]. In coarse
  /// pixels ([TerrariumArt.coarse]), as it's drawn.
  static List<SplashDrop> drops(
    ui.Offset foot,
    ui.Offset top,
    double width,
    int step,
  ) {
    final w = width * WateringRun.splashScale(step);
    final n = WateringRun.splashDrops(step);
    final half = (w * 0.42).floorToDouble();
    return [
      for (var i = 0; i < n; i++)
        (
          x: (foot.dx - half + (2 * half) * ((i * 7 % n) + _jitter(i, 1)) / n)
              .floor(),
          landY: (foot.dy + _jitter(i, 2) * 2 - 1).floor(),
          start: shower * i / math.max(1, n - 1),
          startY: top.dy - over - _jitter(i, 3) * 6,
        ),
    ];
  }

  /// The drops in the air at [time] seconds: each one's bottom-left coarse
  /// pixel (a drop is two wide and two tall, with a faint trail over it).
  static List<(int, int)> dropsAt(
    double time,
    ui.Offset foot,
    ui.Offset top,
    double width,
    int step,
  ) => [
    for (final d in drops(foot, top, width, step))
      if (time >= d.start && time < d.start + fallTime)
        (
          d.x,
          (d.startY +
                  (d.landY - d.startY) *
                      math.pow((time - d.start) / fallTime, 2))
              .floor(),
        ),
  ];

  @override
  void render(ui.Canvas canvas) {
    const k = TerrariumArt.coarse * 1.0;
    canvas
      ..save()
      ..scale(k);
    _render(canvas, foot / k, top / k, width / k);
    canvas.restore();
  }

  /// Draws it in coarse pixels: [foot], [top] and [width] in them.
  void _render(ui.Canvas canvas, ui.Offset foot, ui.Offset top, double width) {
    final paint = ui.Paint()..isAntiAlias = false;
    void px(int x, int y, ui.Color c, [double alpha = 1]) => canvas.drawRect(
      ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
      paint..color = c.withValues(alpha: alpha.clamp(0.0, 1.0)),
    );
    final w = width * WateringRun.splashScale(step);
    final all = drops(foot, top, width, step);

    // A double ripple across the soil from the first landing: a bright
    // ring, then a fainter one after it, growing and fading.
    final firstLand = fallTime;
    for (final (delay, color, strength) in [
      (0.0, glint, 0.9),
      (0.18, bright, 0.7),
    ]) {
      final ripple = ((_time - firstLand - delay) / 0.75).clamp(0.0, 1.0);
      if (ripple == 0 || ripple >= 1) continue;
      final rx = w * (0.15 + ripple * 0.45), ry = math.max(1.0, rx * 0.28);
      final seen = <(int, int)>{};
      for (var a = 0; a < 64; a++) {
        final t = a / 64 * 2 * math.pi;
        final p = (
          (foot.dx + math.cos(t) * rx).floor(),
          (foot.dy + 1 + math.sin(t) * ry).floor(),
        );
        if (seen.add(p)) px(p.$1, p.$2, color, strength * (1 - ripple));
      }
    }

    // Bubbles rising from the soil, late in a run.
    for (var i = 0; i < WateringRun.bubbles(step); i++) {
      final rise = (_time - 0.45 - i * 0.09) / 0.6;
      if (rise < 0 || rise >= 1) continue;
      final x = foot.dx + w * ((i.isEven ? -1 : 1) * (0.1 + 0.07 * i));
      final wobble = math.sin(rise * math.pi * 3 + i);
      final y = foot.dy - w * 0.5 * rise;
      px((x + wobble).floor(), y.floor(), water, 1 - rise * rise);
      px((x + wobble).floor(), y.floor() - 1, glint, 1 - rise * rise);
    }

    // Landings: a splat on the soil, then a crown of two droplets hopping
    // out to each side.
    for (final d in all) {
      final since = _time - d.start - fallTime;
      if (since < 0 || since >= crownTime) continue;
      final p = since / crownTime;
      if (p < 0.3) {
        for (var dx = -1; dx <= 2; dx++) {
          px(d.x + dx, d.landY, dx == 0 || dx == 1 ? bright : water);
        }
      }
      final out = (1 + p * 3).floor();
      final up = (math.sin(p * math.pi) * 3).round();
      for (final (side, x) in [(-1, d.x - out), (1, d.x + 1 + out)]) {
        px(x, d.landY - 1 - up, side < 0 ? glint : bright, 1 - p * p);
      }
    }

    // The drops: two wide and two tall, a cream glint at the top left,
    // with a faint streak over them as they fall.
    for (final (x, y) in dropsAt(_time, foot, top, width, step)) {
      px(x, y - 3, water, 0.35);
      px(x, y - 2, water, 0.7);
      px(x, y - 1, glint);
      px(x + 1, y - 1, bright);
      px(x, y, water);
      px(x + 1, y, water);
    }

    // Sparkles twinkling round the plant once it's soaked: each a cream
    // plus at its brightest, a single pixel as it comes and goes.
    final sparkleFrom = shower + fallTime;
    final n = WateringRun.sparkles(step);
    for (var i = 0; i < n; i++) {
      final s = (_time - sparkleFrom - i * 0.06) / 0.4;
      if (s < 0 || s >= 1) continue;
      final x = (foot.dx + (_jitter(i, 4) - 0.5) * w * 0.9).floor();
      final y = (top.dy + (foot.dy - top.dy) * _jitter(i, 5) - 2).floor();
      final fade = math.sin(s * math.pi);
      px(x, y, glint, fade + 0.3);
      if (fade > 0.7) {
        px(x - 1, y, glint, 0.8);
        px(x + 1, y, glint, 0.8);
        px(x, y - 1, glint, 0.8);
        px(x, y + 1, glint, 0.8);
      }
    }
  }
}

/// While watering, a little drop over each plant whose soil is dry, so it's
/// plain which want water. It bobs up and down a coarse pixel (still with
/// Reduce Motion), on whole coarse pixels ([TerrariumArt.coarse], as it was
/// drawn before the art went fine).
class WateringGuide extends Component with HasGameReference<TerrariumGame> {
  WateringGuide() : super(priority: Depth.guide);

  /// Seconds for one bob.
  static const bob = 1.2;

  /// How far over a plant's top the drop's bottom is, in coarse pixels.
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
    const k = TerrariumArt.coarse * 1.0;
    canvas
      ..save()
      ..scale(k);
    for (final at in game.thirstyTops()) {
      final top = at / k;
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
    canvas.restore();
  }
}
