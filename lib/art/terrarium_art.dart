import 'dart:ui';

/// The background's geometry, in art pixels: a glazed ceramic planter of
/// moss in three flat terraces, held by low pebble walls with a stair in
/// each, on tatami under a window onto a seaside town
/// (`art/pipeline/build_planter.py`).
///
/// The scene's world coordinates are art pixels, the art's own pixels, with
/// its top-left at (0, 0). One is one pixel of every shipped image: the
/// game's only pixel size (the fine pixel). Keep these in step with
/// `art/pipeline/build_planter.py`.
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
  /// (`art/pipeline/build_planter.py`).
  static const normalFile = 'terrarium_normal.png';
  static const rampsFile = 'light_ramps.png';

  /// The art's contact shadows and ambient occlusion: how many light-ramp
  /// steps darker each pixel is where it meets a hill, rock or pebble
  /// (`build_planter.py`, `SceneLight.shadeSteps`).
  static const occlusionFile = 'terrarium_occlusion.png';

  /// How far back each pixel of the ground is, for the haze over the far
  /// hills (aerial perspective): 0 at the front hills, 1 at the furthest
  /// back (`build_planter.py`, `SceneLight.hazeStrength`).
  static const depthFile = 'terrarium_depth.png';

  /// The clouds, split from the painted sky so they can drift
  /// (`build_planter.py`, `split_clouds`): the cloud pixels, clear
  /// elsewhere, the same size as the art.
  static const cloudsFile = 'terrarium_clouds.png';

  /// The sky the clouds may drift over (`split_clouds`): opaque on every
  /// pixel of [cloudBands]' panes that's sky, clear on the frame, the
  /// hills and the lighthouse.
  static const skyFile = 'terrarium_sky.png';

  /// Each row of panes the clouds drift along. Keep in step with
  /// `CLOUD_ROWS` in `build_planter.py`.
  static const cloudBands = [
    CloudBand(panes: [0], top: 0, bottom: 64, speed: 1.4),
  ];

  /// The sea through the window (`sea_mask` in `build_planter.py`):
  /// opaque on each of its pixels, its red how many pixels that one is
  /// from the beach's sand or the island's rocks. The art's size.
  static const seaFile = 'terrarium_sea.png';

  /// What moves on the sea ([SeaLayer]): the foam lapping the shore, sun
  /// glints and now and then a sailboat on the horizon.
  static const sea = SeaSky(
    area: Rect.fromLTRB(40, 64, 312, 114),
    horizon: 64,
    lapEvery: 6.5,
    lapIn: 1.6,
    lapOut: 3.2,
    lapReach: (3, 5),
    lapRoll: 0.012,
    foamKeepOut: [Rect.fromLTRB(176, 64, 206, 74)],
    glintEvery: (0.5, 2.2),
    glintsMost: 3,
    glintLife: (0.25, 0.6),
    sparkleShare: 0.2,
    glintFrom: 7,
    boatEvery: (20, 50),
    boatSpeed: (1.6, 2.6),
    boatLane: Rect.fromLTRB(176, 60, 312, 70),
  );

  /// The lighthouse's lamp, its lantern's middle (a coarse pixel's
  /// top-left), and how it flashes ([LighthouseLamp]).
  static const lamp = LampFlash(
    at: Offset(260, 58),
    every: 9,
    rise: 0.15,
    hold: 0.2,
    fade: 0.5,
    rays: 1,
  );

  /// The lighthouse's beam sweeping the night ([LampSweep]).
  static const beam = LampSweep(
    turn: 14,
    reach: 128,
    near: 2,
    far: 13,
    facingWiden: 1.2,
    dip: 6,
    dimAway: 0.6,
    facingFrom: 0.8,
    glare: 22,
    halo: 12,
    bloom: 44,
    road: (6, 26),
    hole: Rect.fromLTRB(250, 52, 270, 64),
    tower: Rect.fromLTRB(256, 52, 265, 64),
  );

  /// The far birds crossing the view, over the sea.
  static const birds = BirdSky(
    area: Rect.fromLTRB(40, 14, 312, 58),
    every: (8, 24),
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

  /// The robin that now and then lands on a near roof's ridge (`RoofBird`).
  static const robin = RobinSky(
    perches: [
      (left: 100, right: 132, row: 120),
      (left: 189, right: 204, row: 103),
      (left: 222, right: 242, row: 115),
      (left: 296, right: 306, row: 110),
    ],
    firstVisit: (6, 30),
    every: (30, 80),
    stay: (10, 22),
    speed: 46,
    flap: 0.07,
    actEvery: (0.5, 1.6),
  );

  /// The robin's poses, facing right, on fine pixels: each the same size,
  /// its feet at [robinFeet]. B its back, b its back's shade, L its light,
  /// R its breast, r the breast's shade, W its belly, E its eye, K its beak
  /// and legs (`RobinColors`).
  static const robinFrames = {
    'sit': [
      '.........',
      '....LBB..',
      '...BBEBK.',
      '...RRRRr.',
      'bBLBRRRr.',
      'bbBBRRWW.',
      '.bbbWWW..',
      '....K.K..',
    ],
    'blink': [
      '.........',
      '....LBB..',
      '...BBBBK.',
      '...RRRRr.',
      'bBLBRRRr.',
      'bbBBRRWW.',
      '.bbbWWW..',
      '....K.K..',
    ],
    'peck': [
      '.........',
      '.........',
      '.........',
      'b..LBB...',
      'bBLBBEB..',
      'bbBBRRRrK',
      '.bbbRWW..',
      '....K.K..',
    ],
    'flick': [
      '.........',
      'b...LBB..',
      'b..BBEBK.',
      '.B.RRRRr.',
      '.BLBRRRr.',
      '.bBBRRWW.',
      '..bbWWW..',
      '....K.K..',
    ],
    'hop': [
      '....LBB..',
      '...BBEBK.',
      '...RRRRr.',
      'bBLBRRRr.',
      'bbBBRRWW.',
      '.bbbWWW..',
      '....K.K..',
      '.........',
    ],
    'up': [
      '..LL.....',
      '..BLL....',
      '...BBL.B.',
      'bbBBBBEBK',
      '.bbbRRRr.',
      '...bWW...',
      '.........',
      '.........',
    ],
    'down': [
      '.........',
      '.........',
      '.......B.',
      'bbBBBBEBK',
      '.bbBRRRr.',
      '...BLW...',
      '...LL....',
      '..LL.....',
    ],
  };

  /// Where the robin's feet are in each pose (facing right).
  static const robinFeet = Offset(5, 7);

  /// The background's true pixel size.
  static const size = Size(352, 734);

  /// The room drawn around the art, and its top-left in art pixels.
  static const roomSize = Size(432, 1060);
  static const roomOrigin = Offset(-40, -160);

  static Rect get roomRect => roomOrigin & roomSize;

  /// The air over the planter, from under the window's sill down to its
  /// front rim: where the sunbeams fall and dust floats.
  static final glass = RRect.fromLTRBR(4, 152, 348, 610, Radius.zero);

  /// The window's view, one wide opening in its frame (the shoji panels
  /// either side are paper), in the art. It runs on up into the room
  /// (`WINDOW_GROW` rows of sky, in [roomFile]), where its frame's top is.
  /// Keep in step with `VIEW` in `build_planter.py`.
  static const windowPanes = [Rect.fromLTRB(40, 0, 312, 150)];

  /// The whole view through the window's opening, its sky run up into the
  /// room ([roomFile]) to under its frame's top rail: where each day's view
  /// is drawn (`WindowView`). Keep in step with `VIEW` in `build_days.py`.
  static const view = Rect.fromLTRB(40, -19, 312, 150);

  /// The window's middle, sideways: where critters glance up to.
  static double get windowMiddleX =>
      (windowPanes.first.left + windowPanes.last.right) / 2;

  /// The part of the planter that always stays on screen: its whole
  /// inside, rim to rim, and from the window's view down to its painted
  /// front. The fit scales its width to the screen's and keeps it all on
  /// screen; the art's top and bottom rows (the window's head, the tatami
  /// in front) may run off a short phone's edges. Its middle row is where
  /// the fit centers the screen, so on an iPhone 17 the window's frame sits
  /// just under the status bar and the planter's front just over the
  /// buttons; it's never taller than an iPhone SE shows at its scale (667).
  static const core = Rect.fromLTRB(8, 27, 344, 687);

  /// The planter's inside, where the moss grows: its back corners, then
  /// its front ones (wider, nearer the eye). Debris raked past its sides is
  /// swept off (`MossEdges`). Roughly where `inside_mask` in
  /// `build_planter.py` finds the moss.
  static const mossInside = [
    Offset(20, 176),
    Offset(331, 176),
    Offset(345, 590),
    Offset(6, 590),
  ];

  /// Where the moss is: the band critters and plants live in.
  static const groundBand = Rect.fromLTRB(0, 170, 352, 610);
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

/// A near roof's ridge the robin may land on: its top row (the robin's feet
/// rest just above it) and how far along it its feet may go, in art pixels.
typedef Perch = ({double left, double right, double row});

/// Where and how often the robin visits the near roofs, in art pixels and
/// seconds.
class RobinSky {
  const RobinSky({
    required this.perches,
    required this.firstVisit,
    required this.every,
    required this.stay,
    required this.speed,
    required this.flap,
    required this.actEvery,
  });

  /// The ridges it lands on.
  final List<Perch> perches;

  /// Seconds till its first visit, and from one visit's end to the next.
  final (double, double) firstVisit;
  final (double, double) every;

  /// Seconds it stays on its ridge.
  final (double, double) stay;

  /// How fast it flies, art pixels a second.
  final double speed;

  /// Seconds each wingbeat's frame shows.
  final double flap;

  /// Seconds between one thing it does on the ridge (a blink, a peck, a
  /// flick of its tail, a hop, a turn) and the next.
  final (double, double) actEvery;
}

/// What moves on the sea through the window, in art pixels and seconds.
/// Its pixels are [TerrariumArt.seaFile]'s.
class SeaSky {
  const SeaSky({
    required this.area,
    required this.horizon,
    required this.lapEvery,
    required this.lapIn,
    required this.lapOut,
    required this.lapReach,
    required this.lapRoll,
    required this.foamKeepOut,
    required this.glintEvery,
    required this.glintsMost,
    required this.glintLife,
    required this.sparkleShare,
    required this.glintFrom,
    required this.boatEvery,
    required this.boatSpeed,
    required this.boatLane,
  });

  /// Every sea pixel is in here.
  final Rect area;

  /// The sea's first row: the sky ([TerrariumArt.skyFile]) is above it.
  final double horizon;

  /// Seconds from one wave lapping up the shore to the next; it rushes in
  /// over [lapIn], draws back over [lapOut] and the shore rests till the
  /// next.
  final double lapEvery;
  final double lapIn;
  final double lapOut;

  /// How far out from the shore a wave's foam reaches at its height, in
  /// art pixels: each wave anywhere in this range.
  final (double, double) lapReach;

  /// Seconds a wave takes to roll one art pixel along the shore, left to
  /// right: so the foam runs along the beach and round the island rather
  /// than every shore flashing white at once.
  final double lapRoll;

  /// Where no foam laps: the headland's far tip, a speck of sand on the
  /// horizon that a wave would ring in white.
  final List<Rect> foamKeepOut;

  /// Sun glints on the water: one every [glintEvery] seconds (anywhere in
  /// that range), never more than [glintsMost] at once, each a brief
  /// twinkle of [glintLife]. Most are only a paler blue; [sparkleShare] of
  /// them flash white with a pixel's flare either side at their peak. They
  /// keep [glintFrom] art pixels out from the shore.
  final (double, double) glintEvery;
  final int glintsMost;
  final (double, double) glintLife;
  final double sparkleShare;
  final double glintFrom;

  /// Seconds between one boat and the next, and how fast one sails (art
  /// pixels a second): anywhere in these ranges.
  final (double, double) boatEvery;
  final (double, double) boatSpeed;

  /// Where a boat sails, sail and all: from behind the headland on the
  /// left to behind the window's frame on the right, along the horizon.
  final Rect boatLane;
}

/// The lighthouse's lamp flashing as its light turns, in art pixels and
/// seconds: a flash every [every], brightening over [rise], held [hold],
/// dimming over [fade].
class LampFlash {
  const LampFlash({
    required this.at,
    required this.every,
    required this.rise,
    required this.hold,
    required this.fade,
    required this.rays,
  });

  /// The lantern's middle: a coarse pixel's top-left.
  final Offset at;
  final double every;
  final double rise;
  final double hold;
  final double fade;

  /// How many coarse pixels its ray reaches out either side at its
  /// brightest: little, by day.
  final int rays;
}

/// The lighthouse's beam at night, in art pixels and seconds: its lens
/// turns once every [turn], throwing two beams opposite each other, so one
/// faces us every half turn. A beam reaches up to [reach] out sideways
/// (foreshortened as it turns toward or away from us), [near] either side
/// of its middle at the lantern widening to [far] at its end (and
/// [facingWiden] times that turned toward us, seen down its length). Turned
/// away it dips up to [dip] toward the horizon and dims to [dimAway]. From
/// [facingFrom] (the cosine of its angle to us) it flashes: a glare
/// [glare] out either side, a halo [halo] round the lantern, a soft
/// bloom [bloom] round it, and a warm
/// road of glitter on the sea under it, [road] wide at the island and
/// nearest us. [hole] is the sky round the lighthouse's top that the sky
/// mask leaves out; the beam is drawn there, but not on its [tower].
class LampSweep {
  const LampSweep({
    required this.turn,
    required this.reach,
    required this.near,
    required this.far,
    required this.facingWiden,
    required this.dip,
    required this.dimAway,
    required this.facingFrom,
    required this.glare,
    required this.halo,
    required this.bloom,
    required this.road,
    required this.hole,
    required this.tower,
  });

  final double turn;
  final double reach;
  final double near;
  final double far;
  final double facingWiden;
  final double dip;
  final double dimAway;
  final double facingFrom;
  final double glare;
  final double halo;
  final double bloom;
  final (double, double) road;
  final Rect hole;
  final Rect tower;
}
