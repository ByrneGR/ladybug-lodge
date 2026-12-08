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
  /// (`art/pipeline/build_lodge.py`).
  static const normalFile = 'terrarium_normal.png';
  static const rampsFile = 'light_ramps.png';

  /// The art's contact shadows and ambient occlusion: how many light-ramp
  /// steps darker each pixel is where it meets a hill, rock or pebble
  /// (`build_lodge.py`, `SceneLight.shadeSteps`).
  static const occlusionFile = 'terrarium_occlusion.png';

  /// How far back each pixel of the ground is, for the haze over the far
  /// hills (aerial perspective): 0 at the front hills, 1 at the furthest
  /// back (`build_lodge.py`, `SceneLight.hazeStrength`).
  static const depthFile = 'terrarium_depth.png';

  /// The clouds, split from the painted sky so they can drift
  /// (`build_lodge.py`, `split_clouds`): the cloud pixels, clear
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

  /// The waterfall's moving water (`art/pipeline/build_water.py`): its
  /// frames, swapped into the art before it's lit. Keep in step with
  /// `RECT`, `FRAMES` and `FPS` there.
  static const water = WaterFrames(
    file: 'water_frames.png',
    rect: Rect.fromLTRB(208, 168, 304, 240),
    frames: 24,
    fps: 12,
  );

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

  /// The background's true pixel size.
  static const size = Size(352, 743);

  /// The room drawn around the art, and its top-left in art pixels.
  static const roomSize = Size(432, 1060);
  static const roomOrigin = Offset(-40, -160);

  static Rect get roomRect => roomOrigin & roomSize;

  /// The air over the planter, from under the window's sill down to its
  /// front board: where the sunbeams fall and dust floats.
  static final glass = RRect.fromLTRBR(4, 138, 348, 672, Radius.zero);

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

  /// The part of the planter that always stays on screen: its whole
  /// inside, rim to rim, and from the window's view down to its front
  /// board. The fit scales its width to the screen's and keeps it all on
  /// screen; the art's top and bottom rows (the window's head, the floor
  /// in front) may run off a short phone's edges.
  static const core = Rect.fromLTRB(8, 44, 344, 704);

  /// The planter's inside, where the moss grows: its back corners, then
  /// its front ones (wider, nearer the eye). Debris raked past its sides is
  /// swept off (`MossEdges`). Keep in step with `INSIDE` in
  /// `build_lodge.py`.
  static const mossInside = [
    Offset(35, 180),
    Offset(325, 180),
    Offset(338, 671),
    Offset(14, 671),
  ];

  /// Where the moss and paths are: the band critters and plants live in.
  static const groundBand = Rect.fromLTRB(0, 170, 352, 672);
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

/// The waterfall's water in motion: [frames] frames of the water alone,
/// each the size of [rect] (where it sits in the art), side by side in
/// [file], opaque only on the water's pixels, looping at [fps] frames a
/// second. Each is the painted water with some pixels stepped along its
/// blues: streaks down the falls, churning foam, rings on the pond.
class WaterFrames {
  const WaterFrames({
    required this.file,
    required this.rect,
    required this.frames,
    required this.fps,
  });

  final String file;
  final Rect rect;
  final int frames;
  final double fps;

  /// The frame showing [seconds] in.
  int frameAt(double seconds) => (seconds * fps).floor() % frames;

  /// Frame [n]'s cell in [file].
  Rect cell(int n) => Rect.fromLTWH(n * rect.width, 0, rect.width, rect.height);
}
