import 'dart:ui';

/// The background's geometry, in art pixels: the Ladybug Lodge, a wooden
/// planter of moss in a Japanese room, its window above
/// (`art/pipeline/build_lodge.py`).
///
/// The scene's world coordinates are art pixels, the art's own pixels, with
/// its top-left at (0, 0). One is one pixel of every shipped image: the
/// game's only pixel size (the fine pixel). Keep these in step with
/// `art/pipeline/build_lodge.py`.
abstract final class TerrariumArt {
  static const artFile = 'terrarium.png';

  /// The old, coarse pixel, in art pixels: the game's pixel used to be
  /// twice as big. Things not yet redrawn at fine pixels still move and draw
  /// on its grid, so they look as they did (the ladybug's sheets, doubled by
  /// the pipeline, step and bounce by it; the dust, glass shine, birds and
  /// smoke are drawn in coarse pixels). It goes away as they're redrawn.
  static const coarse = 2;

  /// [v] to the nearest whole coarse pixel ([coarse]).
  static double snapCoarse(double v) => (v / coarse).roundToDouble() * coarse;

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
  /// `CLOUD_ROWS` in `build_lodge.py`.
  static const cloudBands = [
    CloudBand(panes: [0, 1, 2, 3], top: 20, bottom: 74, speed: 0.5),
  ];

  /// The far birds crossing the lower panes, above the town.
  static const birds = BirdSky(
    area: Rect.fromLTRB(47, 24, 302, 64),
    every: (20, 60),
    speed: (7, 11),
    climb: 0.04,
    flap: 0.2,
    flock: 3,
  );

  /// A far bird's two flapping frames, '#' its pixels (coarse ones,
  /// [coarse] art pixels across), its body at [birdBody] in both (in its
  /// frame's pixels): wings up (a 'v'), then down.
  static const birdFrames = [
    ['#.#', '.#.'],
    ['...', '###'],
  ];
  static const birdBody = Offset(1, 1);

  /// Chimneys in the town that smoke: none in the day's town.
  static const chimneys = <Offset>[];

  /// How the chimneys' smoke rises.
  static const smoke = SmokeWisp(
    every: 0.75,
    rise: 2.6,
    wind: 0.6,
    sway: 1.2,
    swayRate: 0.9,
    life: (3.5, 6.5),
    thin: 0.45,
  );

  /// The far hills' ridge and the sky just above it, cut from the art to
  /// shimmer (`build_background.py`, `cut_haze`): those pixels, clear
  /// elsewhere (the town, the steeple), the art's size.
  static const hazeFile = 'terrarium_haze.png';

  /// How the haze over the far hills shimmers (the lodge's haze cut is
  /// empty for now, so nothing does).
  static const hazeShimmer = ShimmerWave(
    top: 74,
    bottom: 90,
    reach: 1.5,
    period: 9,
    rowPhase: 0.8,
  );

  /// The background's true pixel size.
  static const size = Size(352, 643);

  /// The room drawn around the art, and its top-left in art pixels.
  static const roomSize = Size(432, 960);
  static const roomOrigin = Offset(-40, -160);

  static Rect get roomRect => roomOrigin & roomSize;

  /// The air over the planter, from under the window's sill down to its
  /// front board: where the sunbeams fall and dust floats.
  static final glass = RRect.fromLTRBR(4, 138, 348, 572, Radius.zero);

  /// The window's four panes (the view), below the transom. Keep in step
  /// with `PANES` in `build_lodge.py`.
  static const windowPanes = [
    Rect.fromLTRB(47, 20, 87, 127),
    Rect.fromLTRB(94, 20, 173, 127),
    Rect.fromLTRB(180, 20, 260, 127),
    Rect.fromLTRB(267, 20, 302, 127),
  ];

  /// The window's middle, sideways: where critters glance up to.
  static double get windowMiddleX =>
      (windowPanes.first.left + windowPanes.last.right) / 2;

  /// Lit windows in the town: none by day.
  static const townWindows = <Offset>[];

  /// The part of the planter that always stays on screen: its whole
  /// inside, rim to rim. The fit scales this to the screen's width.
  static const core = Rect.fromLTRB(8, 0, 344, 643);

  /// Where the moss and paths are: the band critters and plants live in.
  static const groundBand = Rect.fromLTRB(0, 170, 352, 572);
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
