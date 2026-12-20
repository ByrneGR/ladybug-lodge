import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/day_palettes.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'lighting.dart';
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
  });

  final String name;

  /// Its view over the window's opening ([TerrariumArt.view]), sky cleared
  /// of clouds, or null for the art's own (the painting's midday).
  final String? viewFile;

  /// Its clouds, the art's size (as [TerrariumArt.cloudsFile]), or null for
  /// the art's own.
  final String? cloudsFile;

  /// The light: the room's is the painting's midday whatever the day; what
  /// moves in the view (the sea's foam and glints, the boat, the lamp, the
  /// birds) takes the day's own colors.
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
  /// at its brightest (`LighthouseLamp`): little by day, far at night.
  final int lampRays;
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
  /// windows lit warm and the lighthouse's beam sweeping wide. No birds.
  static final night = WindowDay(
    name: 'night',
    viewFile: 'days/night_view.png',
    cloudsFile: 'days/night_clouds.png',
    starry: true,
    birds: false,
    lampRays: 4,
    lighting: Lighting.day.withView(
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
      ),
    ),
  );

  static final all = [midday, snow, rainbow, night];

  /// How long each day shows before the next dissolves in.
  static const every = Duration(minutes: 10);

  /// Seconds the view takes to dissolve into the next day.
  static const fade = 8.0;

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

  /// How many of [Dissolve]'s steps [to] covers.
  int get level => (share * Dissolve.levels).round().clamp(0, Dissolve.levels);

  /// Each day showing and which of the view's pixels it covers.
  List<DayPart> get parts {
    final l = level;
    if (from == to || l >= Dissolve.levels) return [(to, null)];
    if (l <= 0) return [(from, null)];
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

/// A day showing in the view, and which of its pixels: all of them (null),
/// or a dissolve's: the [Dissolve] cells under its level, or the rest.
typedef DayPart = (int day, ({int level, bool covered})? mask);

/// A dissolve from one day to the next on the coarse grid: each coarse
/// pixel turns over at its own moment, in a scattered order that repeats
/// every [side] of them, so the new day speckles in like the light
/// settling, crisp and on both days' colors.
class Dissolve {
  Dissolve._(this._cells);

  /// The order's tile, in coarse pixels each way: wider than half the
  /// window, so it hardly shows repeating.
  static const side = 64;

  /// Its steps (an alpha's).
  static const levels = 256;

  /// Each cell's step, row by row: every step as often as the others,
  /// shuffled (seeded).
  static final List<int> order = [
    for (var i = 0; i < side * side; i++) i % levels,
  ]..shuffle(math.Random(7));

  /// The order as an image: each pixel's alpha its cell's step.
  final ui.Image _cells;

  static Future<Dissolve> load() async {
    final px = Uint8List(4 * order.length);
    for (var i = 0; i < order.length; i++) {
      px.setAll(i * 4, [255, 255, 255, order[i]]);
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(px);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: side,
      height: side,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return Dissolve._(image);
  }

  /// Whether the cell at [x], [y] (whole coarse pixels) is covered at
  /// [level]: its step is under it.
  static bool covers(int x, int y, int level) =>
      order[(y % side) * side + (x % side)] < level;

  /// Keeps (dstIn) the pixels of [part]'s mask: a threshold of the order's
  /// steps, so a step under [level] is covered and the rest aren't.
  ui.Paint keep(({int level, bool covered}) part) {
    // Alpha k for step k. Covered keeps k < level: 512 (level - k) - 256,
    // at least 256 there and at most -256 past it, a hard edge; the rest
    // is its opposite.
    final sign = part.covered ? -512.0 : 512.0;
    return ui.Paint()
      ..blendMode = ui.BlendMode.dstIn
      ..isAntiAlias = false
      ..shader = ui.ImageShader(
        _cells,
        ui.TileMode.repeated,
        ui.TileMode.repeated,
        Float64List.fromList([
          TerrariumArt.coarse * 1.0, 0, 0, 0, //
          0, TerrariumArt.coarse * 1.0, 0, 0,
          0, 0, 1, 0,
          0, 0, 0, 1,
        ]),
        filterQuality: ui.FilterQuality.none,
      )
      ..colorFilter = ui.ColorFilter.matrix([
        0, 0, 0, 0, 255, //
        0, 0, 0, 0, 255,
        0, 0, 0, 0, 255,
        0, 0, 0, sign, -sign * part.level + (part.covered ? -256 : 256),
      ]);
  }

  /// Draws [paint] into [bounds] showing only [mask]'s pixels (all of them
  /// with none).
  void draw(
    ui.Canvas canvas,
    ui.Rect bounds,
    ({int level, bool covered})? mask,
    void Function() paint,
  ) {
    if (mask == null) return paint();
    canvas.saveLayer(bounds, ui.Paint());
    paint();
    canvas.drawRect(bounds, keep(mask));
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
    for (final (day, mask) in game.windowDay.parts) {
      final view = views[day];
      if (view == null) continue;
      dissolve.draw(
        canvas,
        TerrariumArt.view,
        mask,
        () => canvas.drawImage(
          view,
          TerrariumArt.view.topLeft,
          TerrariumGame.crisp,
        ),
      );
    }
  }
}
