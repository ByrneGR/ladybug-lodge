import 'dart:ui';

/// The terrarium background's geometry, in native art pixels.
///
/// The scene's world coordinates are art pixels with the art's top-left at
/// (0, 0). Keep these in step with `art/pipeline/build_background.py`.
abstract final class TerrariumArt {
  static const artFile = 'terrarium.png';

  /// The finest pixels anything in the jar is drawn in, per art pixel each
  /// way: fine-pixel sprites (a manifest's `density`), and the art itself
  /// when its [densityOf] is 2. `PixelFit` scales by a whole multiple of
  /// it, so every pixel of every density is a whole number of physical
  /// pixels.
  static const finest = 2;

  /// How many of the art's own pixels make an art pixel each way, from an
  /// image of it ([artFile], or its normal, occlusion or depth map), [width]
  /// pixels wide: 1, or 2 for fine pixels. Its geometry here stays in art
  /// pixels either way. The clouds, sky, haze and room are at art pixels.
  static int densityOf(int width) {
    final d = width ~/ size.width;
    if (d * size.width != width || d < 1 || d > finest) {
      throw ArgumentError.value(width, 'width', 'not the art at 1 or 2x');
    }
    return d;
  }

  static const roomFile = 'room.png';

  /// The art's normal map and the palette's light ramps
  /// (`art/pipeline/build_lighting.py`).
  static const normalFile = 'terrarium_normal.png';
  static const rampsFile = 'light_ramps.png';

  /// The art's contact shadows and ambient occlusion: how many light-ramp
  /// steps darker each pixel is where it meets a hill, rock or pebble
  /// (`build_lighting.py`, `SceneLight.shadeSteps`).
  static const occlusionFile = 'terrarium_occlusion.png';

  /// How far back each pixel of the ground is, for the haze over the far
  /// hills (aerial perspective): 0 at the front hills, 1 at the furthest
  /// back (`build_lighting.py`, `SceneLight.hazeStrength`).
  static const depthFile = 'terrarium_depth.png';

  /// The clouds, split from the painted sky so they can drift
  /// (`build_background.py`, `split_clouds`): the cloud pixels, clear
  /// elsewhere, the same size as the art.
  static const cloudsFile = 'terrarium_clouds.png';

  /// The sky the clouds may drift over (`split_clouds`): opaque on every
  /// pixel of [cloudBands]' panes that's sky, clear on the frame, the
  /// glass's outline, the steeple and the far hills.
  static const skyFile = 'terrarium_sky.png';

  /// Each row of panes the clouds drift along. Keep in step with
  /// `CLOUD_BANDS` in `build_background.py`.
  static const cloudBands = [
    CloudBand(panes: [0, 1], top: 0, bottom: 42, speed: 0.28),
    // Lower, nearer the horizon and so further off: a little slower.
    CloudBand(panes: [2, 3], top: 57, bottom: 99, speed: 0.2),
  ];

  /// The far birds crossing the lower panes, above the town.
  static const birds = BirdSky(
    area: Rect.fromLTRB(17, 68, 160, 90),
    every: (20, 60),
    speed: (3.5, 5.5),
    climb: 0.04,
    flap: 0.2,
    flock: 3,
  );

  /// A far bird's two flapping frames, '#' its pixels, its body at
  /// [birdBody] in both: wings up (a 'v'), then down.
  static const birdFrames = [
    ['#.#', '.#.'],
    ['...', '###'],
  ];
  static const birdBody = Offset(1, 1);

  /// Chimneys in the town that smoke: the pixel just above each one's top
  /// (a thin stack at x 35 in the left pane, a dark one at x 103 in the
  /// right), where its wisp starts.
  static const chimneys = [Offset(35, 101), Offset(103, 104)];

  /// How the chimneys' smoke rises.
  static const smoke = SmokeWisp(
    every: 0.75,
    rise: 1.3,
    wind: 0.3,
    sway: 0.6,
    swayRate: 0.9,
    life: (3.5, 6.5),
    thin: 0.45,
  );

  /// The far hills' ridge and the sky just above it, cut from the art to
  /// shimmer (`build_background.py`, `cut_haze`): those pixels, clear
  /// elsewhere (the town, the steeple), the art's size.
  static const hazeFile = 'terrarium_haze.png';

  /// How the haze over the far hills shimmers. Keep its rows in step with
  /// `HAZE_ROWS` in `build_background.py`.
  static const hazeShimmer = ShimmerWave(
    top: 99,
    bottom: 107,
    reach: 0.75,
    period: 9,
    rowPhase: 0.8,
  );

  /// The background's true pixel size.
  static const size = Size(176, 264);

  /// The room drawn around the jar, and its top-left in art pixels.
  static const roomSize = Size(216, 480);
  static const roomOrigin = Offset(-20, -108);

  static Rect get roomRect => roomOrigin & roomSize;

  /// The inside of the glass jar (its outline runs along this shape).
  static final glass = RRect.fromLTRBAndCorners(
    1.5,
    -1,
    174.5,
    257.5,
    topLeft: const Radius.elliptical(18, 31),
    topRight: const Radius.elliptical(19, 31),
    bottomLeft: const Radius.elliptical(26, 21),
    bottomRight: const Radius.elliptical(26, 21),
  );

  /// The four window panes (the sky). The pipeline moves the window to be
  /// centered over the jar (`WINDOW_SHIFT`).
  static const windowPanes = [
    Rect.fromLTRB(17, 0, 79, 42),
    Rect.fromLTRB(93, 0, 160, 42),
    Rect.fromLTRB(17, 57, 79, 119),
    Rect.fromLTRB(93, 57, 160, 119),
  ];

  /// The window's middle, sideways: where critters glance up to.
  static double get windowMiddleX =>
      (windowPanes.first.left + windowPanes.last.right) / 2;

  /// Lit windows in the town through the glass, centered on each. The
  /// pipeline snaps the town at its own grid offset (`resnap_town`), which
  /// sets it half a pixel left of the rest of the art.
  static const townWindows = [
    Offset(27.5, 115.5),
    Offset(37.5, 111.5),
    Offset(49, 113.5),
    Offset(65.5, 114),
    Offset(72, 116),
    Offset(108.5, 111.5),
    Offset(116.5, 117),
    Offset(141, 112.5),
    Offset(143, 116),
    Offset(156.5, 111.5),
    Offset(124.5, 105), // the church steeple's (`STEEPLE`)
  ];

  /// The part of the jar that always stays on screen: every planting spot
  /// and almost every path. The fit scales this to the screen's width; the
  /// jar's sides beyond it may run off-screen.
  static const core = Rect.fromLTRB(14, 0, 162, 264);

  /// Where the moss and paths are: the band critters and plants live in.
  static const groundBand = Rect.fromLTRB(0, 125, 176, 214);
}

/// A row of window panes the clouds drift along, left to right, and the
/// rows of sky they drift in (from the top to just above the far hills).
///
/// The band's panes are one strip of sky, side by side as if the frame
/// between them had no width, so a cloud slides out of one pane straight
/// into the next and the strip wraps from the last pane's right side to
/// the first's left: the frame hides every seam.
class CloudBand {
  const CloudBand({
    required this.panes,
    required this.top,
    required this.bottom,
    required this.speed,
  });

  /// Indexes into [TerrariumArt.windowPanes], left to right.
  final List<int> panes;
  final double top;
  final double bottom;

  /// How fast the clouds drift right, in art pixels a second.
  final double speed;

  /// The sky of the band's [i]th pane.
  Rect rect(int i) {
    final p = TerrariumArt.windowPanes[panes[i]];
    return Rect.fromLTRB(p.left, top, p.right, bottom);
  }

  /// Where the [i]th pane starts along the strip.
  double start(int i) {
    var x = 0.0;
    for (var k = 0; k < i; k++) {
      x += rect(k).width;
    }
    return x;
  }

  /// The strip's length: every pane's width, end to end.
  double get period => start(panes.length);

  /// The whole band, frame between the panes and all.
  Rect get bounds => rect(0).expandToInclude(rect(panes.length - 1));
}

/// Where and how often far birds cross the window, in art pixels and
/// seconds. They're seen only through the glass, over the sky
/// ([TerrariumArt.skyFile]).
class BirdSky {
  const BirdSky({
    required this.area,
    required this.every,
    required this.speed,
    required this.climb,
    required this.flap,
    required this.flock,
  });

  /// The rows they fly in, and the window's sides they cross between
  /// (from just outside one to just outside the other).
  final Rect area;

  /// Seconds between one flight and the next: anywhere in this range.
  final (double, double) every;

  /// How fast a flight goes, art pixels a second: anywhere in this range.
  final (double, double) speed;

  /// How much a flight rises or sinks, at most, per pixel it crosses.
  final double climb;

  /// Seconds each flapping frame shows.
  final double flap;

  /// The most birds in one flight.
  final int flock;
}

/// How a chimney's smoke rises, in art pixels and seconds: a thin wisp of
/// one-pixel puffs, each rising, drifting with the wind and swaying, and
/// gone after its own [life], so the wisp frays out as it rises.
class SmokeWisp {
  const SmokeWisp({
    required this.every,
    required this.rise,
    required this.wind,
    required this.sway,
    required this.swayRate,
    required this.life,
    required this.thin,
  });

  /// Seconds between one puff and the next.
  final double every;

  /// How fast a puff rises, pixels a second.
  final double rise;

  /// How fast it drifts right, pixels a second (the clouds' way).
  final double wind;

  /// How far it sways either side, pixels, and how fast (radians a second).
  final double sway;
  final double swayRate;

  /// Each puff lasts anywhere in this range, seconds.
  final (double, double) life;

  /// The share of its life after which a puff thins to its paler color.
  final double thin;
}

/// A slow sideways ripple through rows of the art, like heat haze: each
/// row slides along a sine, its phase a little on from the row below, so
/// the ripple climbs. In art pixels and seconds.
class ShimmerWave {
  const ShimmerWave({
    required this.top,
    required this.bottom,
    required this.reach,
    required this.period,
    required this.rowPhase,
  });

  /// The rows it ripples.
  final int top;
  final int bottom;

  /// How far a row slides either way at most, art pixels (under one, so
  /// only edges waver).
  final double reach;

  /// Seconds for one ripple.
  final double period;

  /// How far on each row's ripple is from the one below (radians).
  final double rowPhase;
}
