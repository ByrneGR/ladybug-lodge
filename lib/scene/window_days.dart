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
}

/// The days the window cycles through, one after another, each [length]
/// seconds of the calendar (so the debug clock moves it too), dissolving
/// into the next over [fade].
abstract final class WindowDays {
  /// The painting's bright midday: the art's own view.
  static const midday = WindowDay(name: 'midday', lighting: Lighting.day);

  /// Dusk: a violet sky going orange at the horizon, pink clouds, the sea
  /// deep blue with the sun's glitter on it, the town's windows lit.
  static final dusk = WindowDay(
    name: 'dusk',
    viewFile: 'days/dusk_view.png',
    cloudsFile: 'days/dusk_clouds.png',
    lighting: Lighting.day.withView(
      bird: DuskPalette.bird,
      sea: const SeaColors(
        foam: DuskPalette.foam,
        foamEdge: DuskPalette.foamEdge,
        glint: DuskPalette.glint,
        glintDim: DuskPalette.glintDim,
        glintPeak: DuskPalette.glintPeak,
        sail: DuskPalette.sail,
        sailShade: DuskPalette.sailShade,
        hull: DuskPalette.hull,
        lamp: DuskPalette.lamp,
        lampRay: DuskPalette.lampRay,
      ),
    ),
  );

  static final all = [midday, dusk];

  /// Seconds each day shows. An hour is an odd number of them, so the
  /// debug clock's hour skip always turns the day.
  static const length = 240.0;

  /// Seconds the view takes to dissolve into the next day.
  static const fade = 8.0;

  /// Off in tests (`test/flutter_test_config.dart`), so the view is the
  /// painting's midday whatever the time; tests of the days turn it on.
  static bool enabled = true;

  /// What the window shows at [time]: the day, and while it's dissolving
  /// into the next, how far. With [cut] (Reduce Motion) a new day shows at
  /// once.
  static DayShown at(DateTime time, {bool cut = false}) {
    if (!enabled) return const DayShown(0, 0, 1);
    final s = time.millisecondsSinceEpoch / 1000;
    final n = (s / length).floor();
    final to = n % all.length;
    final into = s - n * length;
    if (cut || into >= fade) return DayShown(to, to, 1);
    return DayShown((to - 1) % all.length, to, into / fade);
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
