import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/plants.dart';
import '../world/shelf.dart';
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
      regrew = false,
      nectar = false,
      mist = false,
      dryIn = null;
  const WateringTap.grown(this.name, {this.nectar = false, this.mist = false})
    : kind = WateringTapKind.grown,
      number = 0,
      of = 0,
      step = 0,
      sprouted = false,
      regrew = false,
      dryIn = null;
  const WateringTap.stillWet(this.name, Duration this.dryIn)
    : kind = WateringTapKind.stillWet,
      number = 0,
      of = 0,
      step = 0,
      sprouted = false,
      regrew = false,
      nectar = false,
      mist = false;
  const WateringTap.watered(
    this.name, {
    required this.number,
    required this.of,
    this.step = 0,
    this.sprouted = false,
    this.regrew = false,
    this.nectar = false,
  }) : kind = WateringTapKind.watered,
       mist = false,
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

  /// Watered: whether it was nibbled and grew a bite back at once
  /// (`Plant.watered`).
  final bool regrew;

  /// Watered: whether it was grown and whole, watered to make nectar.
  /// Grown: whether it has a drop of nectar ready (so it needs none).
  final bool nectar;

  /// Grown: whether it wants misting to make nectar (`Plant.wantsMisting`).
  final bool mist;

  /// Still wet: how long until it's dry.
  final Duration? dryIn;

  /// A few words for the player about it, or null for a miss.
  String? get note => switch (kind) {
    WateringTapKind.watered =>
      sprouted
          ? '$name sprouted!'
          : nectar
          ? '$name · Making nectar'
          : of == 0
          ? (regrew
                ? '$name · Grew a bite back'
                : '$name · Growing its bites back')
          : of == 1
          ? '$name · Growing'
          : '$name · Watering $number of $of to grow',
    WateringTapKind.stillWet =>
      'Still wet · Water again in ${waitLabel(dryIn!)}',
    WateringTapKind.grown =>
      nectar
          ? '$name has nectar to pick'
          : mist
          ? (Shelf.nectar
                ? '$name · Ready for a misting'
                : '$name · Mist it for nectar')
          : '$name is all grown',
    WateringTapKind.missed => null,
  };

  /// A wait, short and plain: "2h 10m", "40m", "20s" (a first stage's
  /// waterings last a minute, so the seconds matter), "a moment".
  static String waitLabel(Duration d) {
    final seconds = (d.inMilliseconds / 1000).ceil();
    if (seconds < 1) return 'a moment';
    if (seconds < 60) return '${seconds}s';
    final minutes = (seconds / 60).ceil();
    final h = minutes ~/ 60, m = minutes % 60;
    if (h == 0) return '${m}m';
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }
}

/// What a plant's card says about its soil at [now], after v1's: "All
/// grown", "Wet · Water again in 40m", "Needs water", or on the last
/// watering of a stage, "Needs water · Last one!". Grown with bites out of
/// it: "Nibbled · Needs water", or once watered, "Nibbled · Water again
/// in 1m" (with nectar, while they grow back, "Wet · Growing back 2
/// bites"); with nectar ready, "Nectar ready · Tap to pick";
/// overgrown (`Overgrowing.overgrown`), "Overgrown · Needs a trim";
/// unmisted (`Plant.wantsMisting`), "Needs misting for nectar"; dry
/// and making nectar, "Needs water for nectar"; wet and making
/// nectar, "Wet · Nectar in 20m" (or "Wet · Making nectar" if this
/// watering won't finish the drop).
String soilNote(PlantType type, Plant plant, DateTime now) {
  if (plant.isSeed) return plant.sown ? 'Seed · Needs water' : 'Half sown';
  final steps = plant.wateringSteps(type, now);
  if (steps == null) {
    final dryIn = plant.dryIn(type, now);
    if (plant.needsRegrowing(type, now)) {
      if (dryIn == null) return 'Nibbled · Needs water';
      // A watering grew one back at once: the next waits for dry soil.
      if (type.nectar == null) {
        return 'Nibbled · Water again in ${WateringTap.waitLabel(dryIn)}';
      }
      // As many as this watering's wet soil grows back, no more.
      final per = type.bites!.regrowTime.inMicroseconds;
      final n = math.min(
        plant.bittenAt(type, now).total,
        (dryIn.inMicroseconds + per - 1) ~/ per,
      );
      return 'Wet · Growing back $n ${n == 1 ? 'bite' : 'bites'}';
    }
    if (plant.nectarReady(type, now)) return 'Nectar ready · Tap to pick';
    if (plant.overgrown(type, now)) return 'Overgrown · Needs a trim';
    if (plant.wantsMisting(type, now)) {
      return Shelf.nectar
          ? 'All grown · Ready for a misting'
          : 'Needs misting for nectar';
    }
    final nectarIn = plant.nectarIn(type, now);
    if (nectarIn != null && dryIn == null) return 'Needs water for nectar';
    if (nectarIn != null && dryIn != null) {
      // Only a drop this watering's wet soil will finish gets a time.
      return nectarIn <= dryIn
          ? 'Wet · Nectar in ${WateringTap.waitLabel(nectarIn)}'
          : 'Wet · Making nectar';
    }
    return 'All grown';
  }
  if (plant.dryIn(type, now) case final wait?) {
    return 'Wet · Water again in ${WateringTap.waitLabel(wait)}';
  }
  if (steps.needed > 1 && steps.done == steps.needed - 1) {
    return 'Needs water · Last one!';
  }
  return 'Needs water';
}

/// What the hint says as the mist passes over a plant still growing, with
/// how long is [left] if its last watering will see it all grown.
String growingNote(String name, {Duration? left}) => left == null
    ? '$name · Still growing'
    : '$name · Still growing · ${WateringTap.waitLabel(left)} left';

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

  /// How many drops a splash on [step] showers down: 16, up to 24.
  static int splashDrops(int step) => 16 + math.min(step, 4) * 2;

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

/// One drop of a [WaterSplash]: where it sets off ([x0], [startY]) and when
/// ([start]), where it lands ([x], [landY]), and whether that's on the
/// plant's cap ([onCap]) rather than its soil. In art pixels.
typedef SplashDrop = ({
  double x0,
  double startY,
  double x,
  double landY,
  double start,
  bool onCap,
});

/// A drop in the air ([WaterSplash.dropsAt]): its bottom-left pixel and how
/// fast it's going, 0 setting off to 1 landing.
typedef FallingDrop = ({int x, int y, double speed});

/// Water poured onto a plant as if from a can's rose held high: drops set
/// off well over its [top], fanning out as they fall and stretching into
/// streaks as they speed up, with a fine mist among them. Some land on the
/// plant's cap and spray off it; the rest splat on its soil at [foot], each
/// throwing a crown of droplets that arc up and fall back. Ripples spread
/// across the soil, drips gather on the cap's rim and fall, sparkles
/// twinkle round the plant, and late in a run ([step]) bubbles rise. On
/// whole art pixels, in the sky's lavender (water at sunset) with cream
/// glints, over the ground and under the light. It removes itself when
/// done.
class WaterSplash extends Component with HasGameReference<TerrariumGame> {
  WaterSplash(this.foot, {ui.Offset? top, this.step = 0, this.width = 52})
    : top = top ?? foot.translate(0, -80),
      super(priority: Depth.guide + 1);

  /// Where the plant meets its soil, in art pixels.
  final ui.Offset foot;

  /// The top of the plant: the drops start well over it.
  final ui.Offset top;

  /// Which watering of a run this is (from 0).
  final int step;

  /// The soil's width, in art pixels.
  final double width;

  /// How long the whole splash lasts, in seconds.
  static const duration = 2.3;

  /// Seconds over which the drops set off, first to last.
  static const shower = 0.6;

  /// Seconds a drop takes to fall [fallSpan] art pixels; nearer or further
  /// takes as long as falling from rest would.
  static const fallTime = 0.42;

  /// The fall [fallTime] is for, in art pixels.
  static const fallSpan = 110.0;

  /// Seconds a landing's crown of droplets is in the air.
  static const crownTime = 0.34;

  /// How far over the plant's top the drops start, in art pixels (and up
  /// to [overSpread] more).
  static const over = 56.0, overSpread = 18.0;

  /// The highest a drop ever starts, in art pixels from the art's top.
  static const minStartY = 6.0;

  /// The share of the way out the drops are when they set off: they fan
  /// out from a rose, as a can's do.
  static const rose = 0.4;

  /// The share of drops that land on a tall plant's cap.
  static const capShare = 0.35;

  /// A plant at least this tall (foot to top, in art pixels) has a cap the
  /// drops land on and drip from; a seed or a nub doesn't.
  static const capFrom = 14.0;

  /// Pull on droplets thrown up, in art pixels a second squared.
  static const gravity = 260.0;

  /// When the drips off the cap's rim start gathering, a second apart.
  static const dripFrom = 1.05, dripEvery = 0.24;

  /// Seconds a drip gathers on the rim, then falls.
  static const dripGather = 0.28, dripFall = 0.2;

  static const water = Palette.dusk2,
      dark = Palette.dusk0,
      mid = Palette.dusk3,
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

  /// Whether a plant from [top] to [foot] has a cap to land on.
  static bool hasCap(ui.Offset foot, ui.Offset top) =>
      foot.dy - top.dy >= capFrom;

  /// How far either side of the middle the plant's cap reaches.
  static double capHalf(ui.Offset foot, ui.Offset top, double width) =>
      math.min(width * 0.3, (foot.dy - top.dy) * 0.45);

  /// Every drop of a splash: spread across the soil (shuffled, so they
  /// don't land left to right), setting off over [shower], a share of them
  /// onto the cap ([capShare]).
  static List<SplashDrop> drops(
    ui.Offset foot,
    ui.Offset top,
    double width,
    int step,
  ) {
    final w = width * WateringRun.splashScale(step);
    final n = WateringRun.splashDrops(step);
    final half = w * 0.42;
    final cap = hasCap(foot, top), capReach = capHalf(foot, top, width);
    return [
      for (var i = 0; i < n; i++)
        () {
          final off = -half + 2 * half * ((i * 7 % n) + _jitter(i, 1)) / n;
          final onCap =
              cap && _jitter(i, 6) < capShare && off.abs() < capReach * 0.8;
          return (
            x0: foot.dx + off * rose,
            startY: math.max(
              minStartY,
              top.dy - over - _jitter(i, 3) * overSpread,
            ),
            x: foot.dx + off,
            landY: onCap
                ? top.dy + 2 + _jitter(i, 2) * 3 + off.abs() * 0.25
                : foot.dy + _jitter(i, 2) * 4 - 2,
            start: shower * i / math.max(1, n - 1) + _jitter(i, 7) * 0.05,
            onCap: onCap,
          );
        }(),
    ];
  }

  /// How long [d] takes to fall.
  static double fallOf(SplashDrop d) =>
      fallTime * math.sqrt(((d.landY - d.startY) / fallSpan).clamp(0.2, 2.0));

  /// When [d] lands.
  static double landOf(SplashDrop d) => d.start + fallOf(d);

  /// How far along its fall a drop is at [p] (0 to 1) of its time: from a
  /// gentle start, speeding up.
  static double _fall(double p) => 0.3 * p + 0.7 * p * p;

  /// The drops in the air at [time] seconds.
  static List<FallingDrop> dropsAt(
    double time,
    ui.Offset foot,
    ui.Offset top,
    double width,
    int step,
  ) => [
    for (final d in drops(foot, top, width, step))
      if (time >= d.start && time < landOf(d))
        () {
          final p = (time - d.start) / fallOf(d);
          return (
            x: (d.x0 + (d.x - d.x0) * p).floor(),
            y: (d.startY + (d.landY - d.startY) * _fall(p)).floor(),
            speed: p,
          );
        }(),
  ];

  /// A drop setting off: a round bead. Rows top to bottom: `g` glint,
  /// `b` bright, `m` mid, `w` water, `d` dark (its underside, so it reads
  /// on the moss), `.` clear.
  static const bead = ['.gb.', 'gbmw', 'bmwd', '.wd.'];

  /// A drop falling fast: stretched into a teardrop, its tip up.
  static const teardrop = ['.b..', '.bm.', 'gbmw', 'bmwd', 'bmwd', '.wd.'];

  static const _ink = {
    'g': glint,
    'b': bright,
    'm': mid,
    'w': water,
    'd': dark,
  };

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint()..isAntiAlias = false;
    void px(
      num x,
      num y,
      ui.Color c, [
      double alpha = 1,
      double w = 1,
      double h = 1,
    ]) {
      if (alpha <= 0) return;
      canvas.drawRect(
        ui.Rect.fromLTWH(x.floorToDouble(), y.floorToDouble(), w, h),
        paint..color = c.withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }

    // A shape from rows of [_ink] letters, its bottom-left at (x, y).
    void shape(List<String> rows, int x, int y, [double alpha = 1]) {
      for (var r = 0; r < rows.length; r++) {
        for (var c = 0; c < rows[r].length; c++) {
          final ink = _ink[rows[r][c]];
          if (ink != null) px(x + c, y - rows.length + 1 + r, ink, alpha);
        }
      }
    }

    final t = _time;
    final w = width * WateringRun.splashScale(step);
    final all = drops(foot, top, width, step);
    final cap = hasCap(foot, top), capReach = capHalf(foot, top, width);

    // A droplet (two pixels square, a glint on top) thrown from (x, y) at
    // (vx, vy), [since] seconds ago, falling back under [gravity]; drawn
    // only till it's back under [floor].
    void droplet(
      double x,
      double y,
      double vx,
      double vy,
      double since,
      double life,
      ui.Color c,
      double floor,
    ) {
      if (since < 0 || since >= life) return;
      final dx = x + vx * since,
          dy = y + vy * since + gravity * since * since / 2;
      if (dy > floor) return;
      final fade = 1 - math.pow(since / life, 3).toDouble();
      px(dx, dy - 1, c, fade, 2);
      px(dx, dy, water, fade, 2);
    }

    // Ripples across the soil from the first landings: a bright ring, then
    // fainter ones after it, growing and fading; a third late in a run.
    final firstLand = all
        .where((d) => !d.onCap)
        .map(landOf)
        .fold(double.infinity, math.min);
    for (final (delay, color, strength) in [
      (0.0, glint, 0.9),
      (0.22, bright, 0.75),
      if (step >= 2) (0.44, mid, 0.6),
    ]) {
      final ripple = ((t - firstLand - delay) / 0.9).clamp(0.0, 1.0);
      if (ripple == 0 || ripple >= 1) continue;
      final rx = w * (0.1 + ripple * 0.5), ry = math.max(2.0, rx * 0.26);
      final seen = <(int, int)>{};
      for (var a = 0; a < 128; a++) {
        final th = a / 128 * 2 * math.pi;
        final p = (
          (foot.dx + math.cos(th) * rx).floor(),
          (foot.dy + 2 + math.sin(th) * ry).floor(),
        );
        // The far side of the ring is fainter, so it lies on the soil; two
        // pixels wide, so it reads.
        final near = math.sin(th) > 0 ? 1.0 : 0.6;
        if (seen.add(p)) {
          px(p.$1, p.$2, color, strength * near * (1 - ripple), 2);
        }
      }
    }

    // Bubbles rising from the soil, late in a run: each a little ring with
    // a glint.
    for (var i = 0; i < WateringRun.bubbles(step); i++) {
      final rise = (t - 0.75 - i * 0.12) / 0.8;
      if (rise < 0 || rise >= 1) continue;
      final x = foot.dx + w * ((i.isEven ? -1 : 1) * (0.1 + 0.07 * i));
      final wobble = math.sin(rise * math.pi * 3 + i) * 2;
      final y = foot.dy - w * 0.6 * rise;
      final fade = 1 - rise * rise;
      shape(
        const ['.bw.', 'g..w', 'b..d', '.wd.'],
        (x + wobble).floor(),
        y.floor(),
        fade,
      );
    }

    // Landings.
    for (final (i, d) in all.indexed) {
      final since = t - landOf(d);
      if (since < 0 || since >= crownTime + 0.2) continue;
      final x = d.x.floorToDouble() + 1, y = d.landY.floorToDouble();
      if (d.onCap) {
        // On the cap: a flash where it hits, and a spray of droplets
        // flying off it, mostly outward, falling past its rim.
        if (since < 0.08) {
          px(x - 1, y - 1, glint, 1, 2);
          px(x - 3, y, bright, 0.9, 6);
        }
        final out = d.x >= foot.dx ? 1.0 : -1.0;
        for (var k = 0; k < 3; k++) {
          final side = k == 2 ? -out : out;
          droplet(
            x,
            y - 2,
            side * (18 + 16 * _jitter(i * 3 + k, 8)),
            -(22 + 18 * _jitter(i * 3 + k, 9)),
            since,
            crownTime + 0.2,
            k == 0 ? glint : bright,
            foot.dy,
          );
        }
      } else {
        // On the soil: a splat spreading flat and soaking in, and a crown
        // of droplets arcing out each side.
        if (since < 0.07) {
          shape(const ['..gb..', '.bmmw.', 'bmwwwd'], x.toInt() - 3, y.toInt());
        } else if (since < 0.16) {
          shape(const ['..bm....', 'mbwwwwmd'], x.toInt() - 4, y.toInt(), 0.9);
        } else if (since < 0.34) {
          px(x - 2, y, water, 0.7, 4);
        }
        for (var k = 0; k < 4; k++) {
          final side = k.isEven ? -1.0 : 1.0;
          final wide = k < 2 ? 0.0 : 1.0;
          droplet(
            x + side * 2,
            y - 1,
            side * (16 + 12 * wide + 8 * _jitter(i * 4 + k, 10)),
            -(42 - 14 * wide + 12 * _jitter(i * 4 + k, 11)),
            since,
            crownTime,
            k < 2 ? glint : bright,
            y + 1,
          );
        }
      }
    }

    // A fine mist among the drops: single pale pixels, quicker and fainter.
    final mist = 10 + 3 * math.min(step, 4);
    for (var i = 0; i < mist; i++) {
      final start = shower * _jitter(i, 12);
      final p = (t - start) / (fallTime * 0.8);
      if (p < 0 || p >= 1) continue;
      final off = (_jitter(i, 13) - 0.5) * w;
      final y0 = math.max(minStartY, top.dy - over - _jitter(i, 14) * 10);
      final y1 = foot.dy - 2 - _jitter(i, 15) * (foot.dy - top.dy);
      px(
        foot.dx + off * (rose + (1 - rose) * p),
        y0 + (y1 - y0) * _fall(p),
        i.isEven ? bright : glint,
        0.7 * (1 - p * p),
      );
    }

    // The drops: a round bead setting off, stretching into a teardrop with
    // a fading streak over it as it speeds up.
    for (final d in dropsAt(t, foot, top, width, step)) {
      final (:x, :y, :speed) = d;
      final fast = speed >= 0.3;
      final above = y - (fast ? teardrop : bead).length;
      final trail = (speed * 14).round();
      for (var k = 0; k < trail; k++) {
        px(x + 1, above - k, k < 3 ? bright : water, 0.7 * (1 - k / trail), 2);
      }
      shape(fast ? teardrop : bead, x, y);
    }

    // Drips: once the shower's past, drops gather on the cap's rim, swell
    // and fall to the soil with a little splat.
    if (cap) {
      final drips = 2 + math.min(step, 2);
      for (var j = 0; j < drips; j++) {
        final side = j.isEven ? -1.0 : 1.0;
        final x = (foot.dx + side * capReach * (0.75 + 0.2 * _jitter(j, 16)))
            .floor();
        final rim = (top.dy + 4 + capReach * 0.35).floor();
        final since = t - dripFrom - j * dripEvery;
        if (since < 0) continue;
        if (since < dripGather) {
          // Swelling on the rim: a glint, then a bead hanging off it.
          px(x, rim, glint, 1, 2);
          if (since > dripGather * 0.4) px(x, rim + 1, water, 1, 2);
          if (since > dripGather * 0.75) px(x, rim + 2, dark, 1, 2);
        } else if (since < dripGather + dripFall) {
          final p = (since - dripGather) / dripFall;
          final y = (rim + 3 + (foot.dy - rim - 3) * p * p).floor();
          if (p > 0.3) px(x, y - 6, water, 0.5, 1, 3);
          shape(bead, x - 1, y);
        } else {
          final s = since - dripGather - dripFall;
          final y = foot.dy.floor();
          if (s < 0.1) shape(const ['.gb.', 'bmwd'], x - 1, y);
          for (final sd in [-1.0, 1.0]) {
            droplet(x + sd, y - 1.0, sd * 14, -30, s, 0.26, bright, y + 1);
          }
        }
      }
    }

    // Sparkles twinkling round the plant once it's soaked: a cream star,
    // its arms reaching out at its brightest.
    final sparkleFrom = shower + fallTime + 0.1;
    final n = WateringRun.sparkles(step);
    for (var i = 0; i < n; i++) {
      final s = (t - sparkleFrom - i * 0.08) / 0.55;
      if (s < 0 || s >= 1) continue;
      final x = (foot.dx + (_jitter(i, 4) - 0.5) * w * 0.95).floor();
      final y = (top.dy + (foot.dy - top.dy) * _jitter(i, 5) - 6).floor();
      final fade = math.sin(s * math.pi);
      final reach = fade > 0.85
          ? 4
          : fade > 0.55
          ? 3
          : fade > 0.25
          ? 2
          : 1;
      px(x, y, glint, fade + 0.3, 2, 2);
      for (var k = 1; k < reach; k++) {
        final a = k == reach - 1 ? 0.55 : 0.9;
        final c = k == reach - 1 ? bright : glint;
        px(x - k, y, c, a, 1, 2);
        px(x + 1 + k, y, c, a, 1, 2);
        px(x, y - k, c, a, 2);
        px(x, y + 1 + k, c, a, 2);
      }
    }
  }
}

/// A drop over each plant that wants water ([TerrariumGame.thirstyTops]),
/// always, not only while watering, so it's plain at a glance which want it.
/// It's sky blue, outlined in navy with a faint cream halo round that, so it reads over
/// the moss, a plant's leaves or the window's sky alike. It bobs up and down a
/// coarse pixel (still with Reduce Motion), on whole coarse pixels
/// ([TerrariumArt.coarse], as it was drawn before the art went fine).
class WateringGuide extends Component with HasGameReference<TerrariumGame> {
  WateringGuide() : super(priority: Depth.guide);

  /// Seconds for one bob.
  static const bob = 1.2;

  /// How far over a plant's top the drop's bottom is, in coarse pixels.
  static const gap = 2;

  /// The drop, as rows of coarse pixels: `.` clear, `o` its outline, `d`, `w`
  /// and `l` its water dark to light, `g` its glint.
  static const drop = [
    '..o..',
    '.olo.',
    '.owo.',
    'ogwwo',
    'olwwo',
    'owwdo',
    'owddo',
    '.ooo.',
  ];

  /// How strong the halo round its outline is.
  static const haloAlpha = 0.45;

  /// Sky blues from the window's view, so it reads as water at a glance, with
  /// a navy outline.
  static const colors = {
    'o': Palette.room4,
    'd': Palette.room46,
    'w': Palette.room80,
    'l': Palette.room94,
    'g': Palette.room103,
  };

  /// The clear cells touching the drop (its sides, not its corners): its halo.
  static final List<(int, int)> halo = () {
    bool inside(int r, int c) =>
        r >= 0 &&
        r < drop.length &&
        c >= 0 &&
        c < drop[r].length &&
        drop[r][c] != '.';
    return [
      for (var r = -1; r <= drop.length; r++)
        for (var c = -1; c <= drop.first.length; c++)
          if (!inside(r, c) &&
              (inside(r - 1, c) ||
                  inside(r + 1, c) ||
                  inside(r, c - 1) ||
                  inside(r, c + 1)))
            (r, c),
    ];
  }();

  double _time = 0;

  @override
  void update(double dt) => _time += dt;

  @override
  void render(ui.Canvas canvas) {
    final up = !game.reduceMotion && (_time / bob) % 1 < 0.5 ? 1 : 0;
    final paint = ui.Paint()..isAntiAlias = false;
    const k = TerrariumArt.coarse * 1.0;
    final width = drop.first.length;
    canvas
      ..save()
      ..scale(k);
    for (final at in game.thirstyTops()) {
      final top = at / k;
      final left = top.dx.round() - width ~/ 2;
      final y0 = top.dy.round() - gap - up - drop.length;
      void cell(int r, int c) => canvas.drawRect(
        ui.Rect.fromLTWH((left + c).toDouble(), (y0 + r).toDouble(), 1, 1),
        paint,
      );
      paint.color = WaterSplash.glint.withValues(alpha: haloAlpha);
      for (final (r, c) in halo) {
        cell(r, c);
      }
      for (var r = 0; r < drop.length; r++) {
        for (var c = 0; c < width; c++) {
          final color = colors[drop[r][c]];
          if (color == null) continue;
          paint.color = color;
          cell(r, c);
        }
      }
    }
    canvas.restore();
  }
}
