import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/day_palettes.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'layers/roof_bird.dart';
import 'lighting.dart';
import 'room_bulbs.dart';
import 'terrarium_game.dart';

/// A day through the window: the seaside town in its own light. The view is
/// the same town every day (the pipeline recolors the midday view for each,
/// `art/pipeline/build_days.py`), so it reads as a real window.
class WindowDay {
  const WindowDay({
    required this.name,
    required this.lighting,
    this.viewFile,
    this.cloudsFile,
    this.snowy = false,
    this.afterRain = false,
    this.starry = false,
    this.birds = true,
    this.lampRays = 1,
    this.beam = false,
    this.candle = false,
    this.robin = RobinColors.midday,
  });

  final String name;

  /// Its view over the window's opening ([TerrariumArt.view]), sky cleared
  /// of clouds, or null for the art's own (the painting's midday).
  final String? viewFile;

  /// Its clouds, the art's size (as [TerrariumArt.cloudsFile]), or null for
  /// the art's own.
  final String? cloudsFile;

  /// The light: the room's is the painting's midday by day and moonlit at
  /// night ([Lighting.night], its bulbs added by [WindowDays.lightingOf]); what moves in the view (the sea's foam and
  /// glints, the boat, the lamp, the birds) takes the day's own colors.
  final Lighting lighting;

  /// Whether snow falls in it (`Snowfall`).
  final bool snowy;

  /// Whether it's just after a shower: drips off the eaves, raindrops
  /// glinting in the trees and a kite on the breeze (`AfterRain`).
  final bool afterRain;

  /// Whether its stars twinkle (`StarTwinkle`, at [NightPalette.stars]).
  final bool starry;

  /// Whether birds cross it (`BirdLayer`): not at night.
  final bool birds;

  /// How many coarse pixels the lighthouse's ray reaches out either side
  /// at its brightest as it flashes (`LighthouseLamp`), on a day its beam
  /// doesn't sweep ([beam]).
  final int lampRays;

  /// Whether the lighthouse's beam sweeps it (`LighthouseLamp`,
  /// [TerrariumArt.beam]), rather than its lamp flashing: at night.
  final bool beam;

  /// Whether a candle burns on the sill by the cup of tea (`Teacup`): at
  /// night.
  final bool candle;

  /// The robin's colors, as it lands on the near roofs now and then
  /// (`RoofBird`), or null for a day it doesn't visit (the night).
  final RobinColors? robin;
}

/// The days through the window: a new one every [every], never the same
/// two running. Each time the jar opens (launched, or back from the
/// background) it starts on a day picked at random that isn't the one last
/// shown ([DayRun.start]), then they take turns in an order shuffled afresh
/// each time round ([indexOn]). A new day dissolves in over [fade].
abstract final class WindowDays {
  /// The painting's bright midday: the art's own view.
  static const midday = WindowDay(name: 'midday', lighting: Lighting.day);

  /// A crisp winter morning after a snowfall: snow on the roofs, the
  /// trees' crowns and the hills, the sea a cold deep blue, icicles under
  /// the eaves and a few windows lit, snow still drifting down
  /// (`Snowfall`).
  static final snow = WindowDay(
    name: 'snow',
    viewFile: 'days/snow_view.png',
    cloudsFile: 'days/snow_clouds.png',
    snowy: true,
    robin: const RobinColors(
      back: SnowPalette.robin,
      shade: SnowPalette.robinShade,
      light: SnowPalette.robinLight,
      breast: SnowPalette.robinBreast,
      breastShade: SnowPalette.robinBreastShade,
      belly: SnowPalette.robinBelly,
      eye: SnowPalette.robinEye,
      beak: SnowPalette.robinBeak,
    ),
    lighting: Lighting.day.withView(
      bird: SnowPalette.bird,
      sea: const SeaColors(
        foam: SnowPalette.foam,
        foamEdge: SnowPalette.foamEdge,
        glint: SnowPalette.glint,
        glintDim: SnowPalette.glintDim,
        glintPeak: SnowPalette.glintPeak,
        sail: SnowPalette.sail,
        sailShade: SnowPalette.sailShade,
        hull: SnowPalette.hull,
        lamp: SnowPalette.lamp,
        lampRay: SnowPalette.lampRay,
      ),
    ),
  );

  /// Just after a passing shower, the sun back out: a soft rainbow over
  /// the sea, the sky washed clear, wet roofs shining, rain-fresh greens,
  /// drips off the eaves and a kite on the breeze (`AfterRain`).
  static final rainbow = WindowDay(
    name: 'rainbow',
    viewFile: 'days/rainbow_view.png',
    cloudsFile: 'days/rainbow_clouds.png',
    afterRain: true,
    robin: const RobinColors(
      back: RainbowPalette.robin,
      shade: RainbowPalette.robinShade,
      light: RainbowPalette.robinLight,
      breast: RainbowPalette.robinBreast,
      breastShade: RainbowPalette.robinBreastShade,
      belly: RainbowPalette.robinBelly,
      eye: RainbowPalette.robinEye,
      beak: RainbowPalette.robinBeak,
    ),
    lighting: Lighting.day.withView(
      bird: RainbowPalette.bird,
      sea: const SeaColors(
        foam: RainbowPalette.foam,
        foamEdge: RainbowPalette.foamEdge,
        glint: RainbowPalette.glint,
        glintDim: RainbowPalette.glintDim,
        glintPeak: RainbowPalette.glintPeak,
        sail: RainbowPalette.sail,
        sailShade: RainbowPalette.sailShade,
        hull: RainbowPalette.hull,
        lamp: RainbowPalette.lamp,
        lampRay: RainbowPalette.lampRay,
      ),
    ),
  );

  /// A clear, calm night under a full moon: stars twinkling over the bay,
  /// the moon's road glittering on the dark sea, most of the town's
  /// windows lit warm and the lighthouse's beam sweeping round over the
  /// bay, flashing as it faces us. No birds.
  static final night = WindowDay(
    name: 'night',
    viewFile: 'days/night_view.png',
    cloudsFile: 'days/night_clouds.png',
    starry: true,
    birds: false,
    robin: null,
    beam: true,
    candle: true,
    lighting: Lighting.night.withView(
      bird: NightPalette.bird,
      sea: const SeaColors(
        foam: NightPalette.foam,
        foamEdge: NightPalette.foamEdge,
        glint: NightPalette.glint,
        glintDim: NightPalette.glintDim,
        glintPeak: NightPalette.glintPeak,
        sail: NightPalette.sail,
        sailShade: NightPalette.sailShade,
        hull: NightPalette.hull,
        lamp: NightPalette.lamp,
        lampRay: NightPalette.lampRay,
        beam: NightPalette.beam,
        beamDim: NightPalette.beamDim,
        beamFaint: NightPalette.beamFaint,
        beamSea: NightPalette.beamSea,
      ),
    ),
  );

  static final all = [midday, snow, rainbow, night];

  /// The light on [day] (of [all]) with the room's bulbs set to [bulbs]:
  /// they're only on at night. The same object each time.
  static Lighting lightingOf(int day, RoomBulbs bulbs) =>
      identical(all[day], night) ? _nights[bulbs.index] : all[day].lighting;

  static final _nights = [
    for (final b in RoomBulbs.values) night.lighting.withBulbs(b),
  ];

  /// How long each day shows before the next dissolves in.
  static const every = Duration(minutes: 10);

  /// Seconds the view takes to change into the next day: slow, so it's
  /// barely seen happening, like the weather.
  static const fade = 50.0;

  /// Off in tests (`test/flutter_test_config.dart`), so the view is the
  /// painting's midday whatever the time; tests of the days turn it on.
  static bool enabled = true;

  /// The day shown in turn [date]: the days in an order shuffled each time
  /// round (seeded by the round), its first swapped with its second if it's
  /// the round before's last, so no day comes twice running. (With only two
  /// they just alternate.) [count] is how many days there are, for tests.
  static int indexOn(int date, {int? count}) {
    final n = count ?? all.length;
    if (n < 3) return date % n;
    return _order(date ~/ n, n)[date % n];
  }

  static List<int> _order(int round, int n) {
    List<int> raw(int r) =>
        [for (var i = 0; i < n; i++) i]..shuffle(math.Random(r * 7919 + 17));
    final order = raw(round);
    final last = raw(round - 1).last;
    if (order.first == last) {
      order[0] = order[1];
      order[1] = last;
    }
    return order;
  }

  /// What the window shows at [time] in [run]: the day, and while it's
  /// dissolving into the next, how far. [shift] steps that many days on
  /// (debug: the sun button), [shiftedAt] when it last did, so it dissolves
  /// too. With [cut] (Reduce Motion) a new day shows at once.
  static DayShown at(
    DateTime time,
    DayRun run, {
    bool cut = false,
    int shift = 0,
    DateTime? shiftedAt,
  }) {
    if (!enabled) return const DayShown(0, 0, 1);
    final ms = time.difference(run.from).inMilliseconds;
    final turn = ms <= 0 ? 0 : ms ~/ every.inMilliseconds;
    int on(int k, int s) => (run.dayOf(k) + s) % all.length;
    final to = on(turn, shift);
    if (cut) return DayShown(to, to, 1);
    if (shiftedAt != null) {
      final into = time.difference(shiftedAt).inMilliseconds / 1000;
      if (into >= 0 && into < fade) {
        return DayShown(on(turn, shift - 1), to, into / fade);
      }
    }
    final into = (ms - turn * every.inMilliseconds) / 1000;
    if (turn == 0 || into >= fade) return DayShown(to, to, 1);
    return DayShown(on(turn - 1, shift), to, into / fade);
  }
}

/// One run of days through the window, from the jar opening: [first] from
/// [from], then the next every [WindowDays.every], in the shuffled order
/// from turn [seed] on, its days relabelled so it starts on [first].
class DayRun {
  const DayRun({required this.first, required this.from, this.seed = 0});

  /// A run starting at [at] on a day picked by [random], never [last] (the
  /// day last shown, if known).
  factory DayRun.start(DateTime at, {int? last, math.Random? random}) {
    final r = random ?? math.Random();
    final n = WindowDays.all.length;
    final others = [
      for (var i = 0; i < n; i++)
        if (i != last) i,
    ];
    return DayRun(
      first: others[r.nextInt(others.length)],
      from: at,
      seed: r.nextInt(1 << 20),
    );
  }

  final int first;
  final DateTime from;
  final int seed;

  /// The day shown in its turn [k] (0 is [first]).
  int dayOf(int k) {
    final n = WindowDays.all.length;
    return (WindowDays.indexOn(seed + k) - WindowDays.indexOn(seed) + first) %
        n;
  }
}

/// The days the window shows: [from] dissolving into [to], [share] of the
/// way (1 once it has).
class DayShown {
  const DayShown(this.from, this.to, this.share);

  final int from;
  final int to;
  final double share;

  /// The day more of the view shows: what moves in it takes its colors.
  int get shown => share < 0.5 ? from : to;

  /// How much of the view [day] covers, 0 to 1.
  double showing(int day) {
    if (from == to) return day == to ? 1 : 0;
    if (day == to) return share;
    if (day == from) return 1 - share;
    return 0;
  }

  /// Where the change has got to in [Dissolve]'s steps: a cell of step k
  /// is [to] by [Dissolve.shareOf]. It runs [Dissolve.blend] past either
  /// end, so the first and last cells fade all the way.
  int get level =>
      (share * (Dissolve.levels + Dissolve.blend) - Dissolve.blend / 2).round();

  /// Each day showing and which of the view's pixels it covers.
  List<DayPart> get parts {
    if (from == to || share >= 1) return [(to, null)];
    if (share <= 0) return [(from, null)];
    final l = level;
    return [
      (from, (level: l, covered: false)),
      (to, (level: l, covered: true)),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is DayShown &&
      other.from == from &&
      other.to == to &&
      other.share == share;

  @override
  int get hashCode => Object.hash(from, to, share);

  @override
  String toString() => 'DayShown($from -> $to, $share)';
}

/// A day showing in the view, and how much of each of its pixels: all of
/// them (null), or a change's: [Dissolve.shareOf] each cell (covered, the
/// day coming in) or the rest (the day going).
typedef DayPart = (int day, ({int level, bool covered})? mask);

/// A change from one day to the next on the coarse grid: each coarse pixel
/// of the view turns at its own step, in the order the pipeline draws from
/// the view (`build_days.py`'s `turns`, `days/turns.png`): the sky from its
/// top down, the sea from the horizon toward us, the town far to near, each
/// window on its own, the fronts uneven. Each cell fades from one day to the
/// other over [blend] steps about its own, so the new day comes in like the
/// weather changing, with no grain: crisp pixels, though a fading one is
/// between the two days' colors for a moment.
class Dissolve {
  Dissolve(this._cells, this.steps, this.columns);

  /// The order's file.
  static const file = 'days/turns.png';

  /// Its steps (an alpha's).
  static const levels = 256;

  /// How many steps a cell takes to fade from one day to the next, about
  /// its own: about a quarter of the change, some 12 s of it.
  static const blend = 64;

  /// How much a cell of [step] has turned at [level], 0 to 1.
  static double shareOf(int step, int level) =>
      ((level - step) / blend + 0.5).clamp(0.0, 1.0);

  /// Where its first cell sits: the coarse pixel at or over the view's
  /// top left.
  static final origin = ui.Offset(
    (TerrariumArt.view.left / TerrariumArt.coarse).floorToDouble() *
        TerrariumArt.coarse,
    (TerrariumArt.view.top / TerrariumArt.coarse).floorToDouble() *
        TerrariumArt.coarse,
  );

  /// The order as an image: each pixel's alpha its cell's step.
  final ui.Image _cells;

  /// Each cell's step, row by row, [columns] to a row.
  final Uint8List steps;
  final int columns;

  int get rows => steps.length ~/ columns;

  /// Reads the order from [image] (each pixel's alpha its step).
  static Future<Dissolve> of(ui.Image image) async {
    final px = (await image.toByteData())!.buffer.asUint8List();
    final steps = Uint8List(px.length ~/ 4);
    for (var i = 0; i < steps.length; i++) {
      steps[i] = px[i * 4 + 3];
    }
    return Dissolve(image, steps, image.width);
  }

  /// The step of the cell at [x], [y] (whole coarse pixels of the art),
  /// the nearest edge's past the order's.
  int stepAt(int x, int y) {
    final c = TerrariumArt.coarse;
    final cx = (x - origin.dx ~/ c).clamp(0, columns - 1);
    final cy = (y - origin.dy ~/ c).clamp(0, rows - 1);
    return steps[cy * columns + cx];
  }

  /// How much the cell at [x], [y] (whole coarse pixels) has turned at
  /// [level], 0 to 1.
  double coverAt(int x, int y, int level) => shareOf(stepAt(x, y), level);

  /// The step at the middle of the art pixel at [x], [y], smoothed between
  /// the cells' middles as [keep] draws it.
  double smoothStepAt(int x, int y) {
    final c = TerrariumArt.coarse;
    final u = (x + 0.5 - origin.dx) / c - 0.5;
    final v = (y + 0.5 - origin.dy) / c - 0.5;
    final u0 = u.floor(), v0 = v.floor();
    final fu = u - u0, fv = v - v0;
    double at(int cx, int cy) =>
        steps[cy.clamp(0, rows - 1) * columns + cx.clamp(0, columns - 1)]
            .toDouble();
    final top = at(u0, v0) * (1 - fu) + at(u0 + 1, v0) * fu;
    final bottom = at(u0, v0 + 1) * (1 - fu) + at(u0 + 1, v0 + 1) * fu;
    return top * (1 - fv) + bottom * fv;
  }

  /// How much the art pixel at [x], [y] has turned at [level], 0 to 1, as
  /// it's drawn: smoothed between the cells.
  double shownAt(int x, int y, int level) =>
      ((level - smoothStepAt(x, y)) / blend + 0.5).clamp(0.0, 1.0);

  /// Keeps (dstIn) each pixel by [part]'s share of it: [shareOf] its cell
  /// for the day coming in (covered), the rest for the day going.
  ui.Paint keep(({int level, bool covered}) part) {
    // Alpha k for step k. Covered: 255 ((level - k) / blend + 0.5), which
    // the color filter clamps; the rest is its opposite.
    final m = 255.0 / blend;
    final covered = m * part.level + 127.5;
    final sign = part.covered ? -m : m;
    final bias = part.covered ? covered : 255 - covered;
    final c = TerrariumArt.coarse * 1.0;
    return ui.Paint()
      ..blendMode = ui.BlendMode.dstIn
      ..isAntiAlias = false
      ..shader = ui.ImageShader(
        _cells,
        ui.TileMode.clamp,
        ui.TileMode.clamp,
        Float64List.fromList([
          c, 0, 0, 0, //
          0, c, 0, 0,
          0, 0, 1, 0,
          origin.dx, origin.dy, 0, 1,
        ]),
        // Smoothed between cells, so the front between the days is a soft
        // gradient over the crisp pixels of both rather than a stepping
        // edge of coarse squares, each a moment apart.
        filterQuality: ui.FilterQuality.low,
      )
      ..colorFilter = ui.ColorFilter.matrix([
        0, 0, 0, 0, 255, //
        0, 0, 0, 0, 255,
        0, 0, 0, 0, 255,
        0, 0, 0, sign, bias,
      ]);
  }

  /// Draws the days [shown] into [bounds], each by [paint] (which may
  /// draw nothing, for a day that's the art's own): while it's changing,
  /// the day going faded out and the day coming in faded in over it, each
  /// pixel by its cell's share, added, so the two always make a whole.
  void drawDays(
    ui.Canvas canvas,
    ui.Rect bounds,
    DayShown shown,
    void Function(int day) paint,
  ) {
    final parts = shown.parts;
    if (parts.length == 1) return paint(parts.single.$1);
    canvas.saveLayer(bounds, ui.Paint());
    for (final (day, mask) in parts) {
      canvas.saveLayer(
        bounds,
        ui.Paint()
          ..blendMode = mask!.covered
              ? ui.BlendMode.plus
              : ui.BlendMode.srcOver,
      );
      paint(day);
      canvas.drawRect(bounds, keep(mask));
      canvas.restore();
    }
    canvas.restore();
  }
}

/// The window's view as the day has it, over the art's own (the midday's),
/// under what moves on the sea and the clouds. Drawn as painted, like the
/// midday's view: it's outside the light.
class WindowView extends Component with HasGameReference<TerrariumGame> {
  WindowView({required this.views, required this.dissolve})
    : super(priority: Depth.view);

  /// Each day's view ([WindowDays.all]), null for the art's own.
  final List<ui.Image?> views;
  final Dissolve dissolve;

  @override
  void render(ui.Canvas canvas) {
    dissolve.drawDays(canvas, TerrariumArt.view, game.windowDay, (day) {
      final view = views[day];
      if (view == null) return;
      canvas.drawImage(view, TerrariumArt.view.topLeft, TerrariumGame.crisp);
    });
  }
}
