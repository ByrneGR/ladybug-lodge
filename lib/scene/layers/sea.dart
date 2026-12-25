import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../lighting.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// One pixel of the sea (coarse, or fine for the foam): its top-left, and
/// how far its nearest sea pixel is from the shore (art pixels).
typedef SeaCell = ({ui.Offset at, int shore});

/// The sea's pixels, read from [TerrariumArt.seaFile]'s bytes (RGBA, the
/// art's size): every [c]-pixel square with any sea in it, coarse ones
/// unless asked for fine ones (`c: 1`, the foam's).
List<SeaCell> seaCellsOf(
  Uint8List rgba,
  int width, {
  int c = TerrariumArt.coarse,
}) {
  final area = TerrariumArt.sea.area;
  final cells = <SeaCell>[];
  for (var y = area.top.toInt(); y < area.bottom; y += c) {
    for (var x = area.left.toInt(); x < area.right; x += c) {
      int? shore;
      for (var dy = 0; dy < c; dy++) {
        for (var dx = 0; dx < c; dx++) {
          final i = ((y + dy) * width + x + dx) * 4;
          if (rgba[i + 3] == 0) continue;
          shore = math.min(shore ?? 255, rgba[i]);
        }
      }
      if (shore != null) {
        cells.add((at: ui.Offset(x.toDouble(), y.toDouble()), shore: shore));
      }
    }
  }
  return cells;
}

/// The waves lapping up the shore: one every [SeaSky.lapEvery], rushing in
/// to its reach, drawing back and resting. Each rolls along the shore
/// from left to right ([SeaSky.lapRoll]), so the foam runs along the beach
/// and round the island rather than all of it at once.
class ShoreLap {
  ShoreLap(math.Random random) : _seed = random.nextInt(1 << 20);

  /// The same waves every time, [time] seconds in (the bug's card's).
  ShoreLap.at(this.time) : _seed = 0;

  final int _seed;

  /// Seconds the sea has been lapping.
  double time = 0;

  void update(double dt) => time += dt;

  /// Seconds into its wave the shore at [x] is now: later to the right.
  double phaseAt(double x) {
    final sea = TerrariumArt.sea;
    final local = time - (x - sea.area.left) * sea.lapRoll;
    return local - (local / sea.lapEvery).floor() * sea.lapEvery;
  }

  /// How far the wave reaching [x] now comes up (art pixels), each wave
  /// its own, anywhere in [SeaSky.lapReach].
  double _reachOf(double x) {
    final sea = TerrariumArt.sea;
    final local = time - (x - sea.area.left) * sea.lapRoll;
    final wave = (local / sea.lapEvery).floor();
    final h = ((wave + _seed) * 2654435761) & 0xffff;
    final (lo, hi) = sea.lapReach;
    return lo + h / 0xffff * (hi - lo);
  }

  /// How far out from the shore the foam is now at [x] (art pixels): out
  /// fast, easing to its reach, then back slower, easing in and out.
  double reachAt(double x) {
    final sea = TerrariumArt.sea;
    final t = phaseAt(x);
    final most = _reachOf(x);
    if (t < sea.lapIn) {
      final p = t / sea.lapIn;
      return most * (1 - (1 - p) * (1 - p));
    }
    final back = (t - sea.lapIn) / sea.lapOut;
    if (back >= 1) return 0;
    return most * (0.5 + 0.5 * math.cos(math.pi * back));
  }

  /// The foam's ragged offset at [at], so its edge isn't a smooth line:
  /// it wanders gently along the shore (smooth between knots
  /// [_jitterEvery] pixels apart, so the fine line stays unbroken), the
  /// same every wave.
  static double jitterOf(ui.Offset at) {
    double knot(int k) {
      final h = (k * 73856093) ^ (at.dy.toInt() ~/ 4 * 19349663);
      return (h & 0xff) / 255 * 1.5;
    }

    final u = at.dx / _jitterEvery;
    final k = u.floor();
    final f = u - k;
    final ease = f * f * (3 - 2 * f);
    return knot(k) + (knot(k + 1) - knot(k)) * ease;
  }

  static const _jitterEvery = 5.0;

  /// Whether [cell] (a fine pixel) is foam now, and whether it's the
  /// wave's leading edge: a fine line of white out where the wave has
  /// reached, a pale trail [_trail] pixels behind it, and the painted
  /// shore inside that.
  (bool foam, bool edge) foamAt(SeaCell cell) {
    final r = reachAt(cell.at.dx);
    if (r <= 0) return (false, false);
    final d = cell.shore + jitterOf(cell.at);
    if (d > r || d <= r - 1 - _trail) return (false, false);
    return (true, d > r - 1);
  }

  static const _trail = 2;
}

/// A sun glint on the water: a coarse pixel that twinkles up a paler blue
/// and back. A [sparkle] flashes white at its peak, with a pixel's flare
/// either side.
class SeaGlint {
  SeaGlint({required this.at, required this.life, this.sparkle = false});

  final ui.Offset at;
  final double life;
  final bool sparkle;
  double time = 0;

  bool get done => time >= life;

  void update(double dt) => time += dt;

  /// 0: not showing; 1: a little paler than the sea; 2: pale; 3: white,
  /// flaring a pixel either side (a sparkle's peak).
  int get stage {
    if (done) return 0;
    final p = time / life;
    if (p < 0.3 || p >= 0.75) return 1;
    if (sparkle && p >= 0.4 && p < 0.6) return 3;
    return 2;
  }
}

/// A far sailboat crossing the sea along the horizon
/// ([SeaSky.boatLane]): in from behind the frame or the headland, out
/// behind the other.
class Sailboat {
  Sailboat({required this.rightward, required this.speed});

  final bool rightward;

  /// Art pixels a second.
  final double speed;

  /// How far it has sailed, art pixels.
  double sailed = 0;

  /// Seconds since it set off.
  double time = 0;

  /// The boat's pixels, rows top to bottom, facing right: 'S' sail lit,
  /// 's' sail shaded, 'H' hull (coarse pixels).
  static const shape = ['.S..', '.Ss.', 'SSss', 'HHHH'];

  static double get width => shape.first.length * TerrariumArt.coarse * 1.0;

  static final _lane = TerrariumArt.sea.boatLane;

  double get _length => _lane.width + width;

  bool get done => sailed >= _length;

  /// The boat's top-left now, whole coarse pixels. It starts wholly
  /// outside the lane and ends wholly outside it.
  ui.Offset get at {
    final x = rightward ? _lane.left - width + sailed : _lane.right - sailed;
    final top = _lane.bottom - shape.length * TerrariumArt.coarse;
    return ui.Offset(TerrariumArt.snapCoarse(x), top);
  }

  /// A wisp of wake behind it now and then (the hull's row, one pixel).
  bool get wake => (time * 1.5).floor().isEven;

  void update(double dt) {
    time += dt;
    sailed += speed * dt;
  }
}

/// What moves on the sea through the window: waves lapping foam up the
/// beach and round the island's rocks ([ShoreLap]), a sun glint
/// twinkling on the open water now and then ([SeaGlint]) and now and then a far sailboat on the
/// horizon ([Sailboat]), every 20 to 50 seconds.
///
/// All on whole coarse pixels in the view's own palette colors
/// ([SeaColors]): the view is unlit, like the birds. The foam and glints
/// are drawn only on the sea's pixels ([TerrariumArt.seaFile]); the boat
/// on the sea and the sky above the horizon, so it slips behind the
/// headland, the island and the frame. With Reduce Motion nothing moves:
/// the sea is as painted.
class SeaLayer extends Component with HasGameReference<TerrariumGame> {
  SeaLayer({
    required this.sea,
    required this.sky,
    required this.cells,
    required this.fine,
    math.Random? random,
  }) : _random = random ?? math.Random(),
       super(priority: Depth.sea) {
    lap = ShoreLap(_random);
    _openWater = [
      for (final c in cells)
        if (c.shore >= TerrariumArt.sea.glintFrom) c,
    ];
    _foamy = foamyOf(fine);
    _nextGlint = _between(TerrariumArt.sea.glintEvery);
    _wait = _between(TerrariumArt.sea.boatEvery);
  }

  /// The sea's pixels ([TerrariumArt.seaFile]) and the sky's
  /// ([TerrariumArt.skyFile]), as masks.
  final ui.Image sea;
  final ui.Image sky;

  /// The sea's coarse pixels (the glints'), and its fine ones (the
  /// foam's, so the waves' edge is a crisp fine line).
  final List<SeaCell> cells;
  final List<SeaCell> fine;
  late final List<SeaCell> _openWater;
  late final List<SeaCell> _foamy;

  final math.Random _random;

  late final ShoreLap lap;

  /// The glints twinkling now.
  final glints = <SeaGlint>[];

  /// Seconds until the next glint.
  late double _nextGlint;

  /// The boat sailing now, if any.
  Sailboat? boat;

  /// Seconds until the next boat may set off.
  double get wait => _wait;
  late double _wait;

  double _between((double, double) range) =>
      range.$1 + _random.nextDouble() * (range.$2 - range.$1);

  /// A glint somewhere out at sea, likelier far out toward the horizon,
  /// where the water's at a low angle and glitters most.
  SeaGlint _newGlint() {
    SeaCell pick() => _openWater[_random.nextInt(_openWater.length)];
    final a = pick(), b = pick();
    final sea = TerrariumArt.sea;
    return SeaGlint(
      at: (a.at.dy <= b.at.dy ? a : b).at,
      life: _between(sea.glintLife),
      sparkle: _random.nextDouble() < sea.sparkleShare,
    );
  }

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      boat = null;
      return;
    }
    lap.update(dt);
    for (final g in glints) {
      g.update(dt);
    }
    glints.removeWhere((g) => g.done);
    _nextGlint -= dt;
    if (_nextGlint <= 0) {
      _nextGlint = _between(TerrariumArt.sea.glintEvery);
      if (glints.length < TerrariumArt.sea.glintsMost) glints.add(_newGlint());
    }
    final current = boat;
    if (current != null) {
      current.update(dt);
      if (current.done) boat = null;
      return;
    }
    _wait -= dt;
    if (_wait > 0) return;
    _wait = _between(TerrariumArt.sea.boatEvery);
    boat = Sailboat(
      rightward: _random.nextBool(),
      speed: _between(TerrariumArt.sea.boatSpeed),
    );
  }

  static const double _px = TerrariumArt.coarse * 1.0;
  static const _cell = ui.Size(_px, _px);

  static final _mask = ui.Paint()
    ..blendMode = ui.BlendMode.dstIn
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  static ui.Paint _fill(ui.Color c) => ui.Paint()
    ..color = c
    ..isAntiAlias = false;

  @override
  void render(ui.Canvas canvas) {
    if (game.reduceMotion) return;
    draw(
      canvas,
      colors: game.lighting.sea,
      sea: sea,
      sky: sky,
      lap: lap,
      foamy: _foamy,
      glints: glints,
      boat: boat,
    );
  }

  /// The pixels of [fine] a wave's foam may reach.
  static List<SeaCell> foamyOf(List<SeaCell> fine) => [
    for (final c in fine)
      if (c.shore <= TerrariumArt.sea.lapReach.$2 + 2 &&
          !TerrariumArt.sea.foamKeepOut.any((k) => k.contains(c.at)))
        c,
  ];

  /// Draws the sea's motion in art pixels: [lap]'s foam on [foamy], the
  /// [glints] and the [boat], masked to the [sea] and the [sky]. The
  /// bug's card draws its view with this too (`PortraitView`).
  static void draw(
    ui.Canvas canvas, {
    required SeaColors colors,
    required ui.Image sea,
    required ui.Image sky,
    required ShoreLap lap,
    required Iterable<SeaCell> foamy,
    required Iterable<SeaGlint> glints,
    Sailboat? boat,
  }) {
    final area = TerrariumArt.sea.area;
    canvas.saveLayer(area, ui.Paint());
    final foam = _fill(colors.foam), edge = _fill(colors.foamEdge);
    for (final c in foamy) {
      final (on, lead) = lap.foamAt(c);
      if (on) canvas.drawRect(c.at & const ui.Size(1, 1), lead ? edge : foam);
    }
    final dim = _fill(colors.glintDim), pale = _fill(colors.glint);
    final peak = _fill(colors.glintPeak);
    for (final g in glints) {
      switch (g.stage) {
        case 1:
          canvas.drawRect(g.at & _cell, dim);
        case 2:
          canvas.drawRect(g.at & _cell, pale);
        case 3:
          canvas.drawRect(g.at & _cell, peak);
          canvas.drawRect((g.at - const ui.Offset(_px, 0)) & _cell, dim);
          canvas.drawRect((g.at + const ui.Offset(_px, 0)) & _cell, dim);
      }
    }
    canvas.drawImageRect(sea, area, area, _mask);
    canvas.restore();

    final b = boat;
    if (b == null) return;
    final lane = TerrariumArt.sea.boatLane;
    final horizon = TerrariumArt.sea.horizon;
    canvas.saveLayer(lane, ui.Paint());
    final paints = {
      'S': _fill(colors.sail),
      's': _fill(colors.sailShade),
      'H': _fill(colors.hull),
    };
    final shape = Sailboat.shape;
    for (final (y, row) in shape.indexed) {
      for (var x = 0; x < row.length; x++) {
        final paint = paints[row[b.rightward ? x : row.length - 1 - x]];
        if (paint == null) continue;
        canvas.drawRect(b.at + ui.Offset(x * _px, y * _px) & _cell, paint);
      }
    }
    if (b.wake) {
      final behind = b.rightward ? -_px : Sailboat.width;
      canvas.drawRect(
        b.at + ui.Offset(behind, (shape.length - 1) * _px) & _cell,
        foam,
      );
    }
    // Only on the sky above the horizon and the sea below it: behind the
    // headland, the island, the lighthouse and the frame.
    final above = ui.Rect.fromLTRB(lane.left, lane.top, lane.right, horizon);
    final below = ui.Rect.fromLTRB(lane.left, horizon, lane.right, lane.bottom);
    canvas.drawImageRect(sky, above, above, _mask);
    canvas.drawImageRect(sea, below, below, _mask);
    canvas.restore();
  }
}

/// A coarse pixel of the lighthouse's beam at night: its top-left and how
/// bright it is ([BeamLevel]).
typedef BeamCell = ({ui.Offset at, BeamLevel level});

/// How bright a coarse pixel of the beam is, each its own palette color
/// ([SeaColors.beamFaint], [SeaColors.beamDim], [SeaColors.beam],
/// [SeaColors.lamp], [SeaColors.beamSea]).
enum BeamLevel { faint, dim, core, lamp, sea }

/// The lighthouse's lamp. By day it flashes as its light turns
/// ([TerrariumArt.lamp]): every so often its lantern lights up and throws
/// a ray out either side ([rays]), then dims. At night ([WindowDay.beam])
/// its lens turns ([TerrariumArt.beam], [beamCells]): two beams opposite
/// each other sweep round over the bay, each a long cone of light out over
/// the sky, foreshortened as it turns toward or away from us, dipping to
/// the horizon turned away; as one faces us the lantern flares, a glare
/// spikes out from it and its light glitters on the sea in a warm road
/// toward us; the lantern glows softly all the while. On whole coarse
/// pixels in the day's palette colors, its edges an ordered dither, a
/// pixel artist's, drawn only on the sky and the sea (behind the hills,
/// the island and the clouds). With Reduce Motion it doesn't flash or
/// sweep: at night the lantern just glows.
class LighthouseLamp extends Component with HasGameReference<TerrariumGame> {
  LighthouseLamp({this.sea, this.sky}) : super(priority: Depth.sea);

  /// The sea's and the sky's pixels, as masks for the beam (none in tests
  /// of the flash alone).
  final ui.Image? sea;
  final ui.Image? sky;

  /// Seconds into the light's turn.
  double time = 0;

  @override
  void update(double dt) {
    if (game.reduceMotion) return;
    // Long enough to hold a whole number of both the day's flash and the
    // night's turn, so neither jumps as it wraps.
    final round = TerrariumArt.lamp.every * TerrariumArt.beam.turn * 2;
    time = (time + dt) % round;
  }

  /// How bright the flash is now: 0 dark, 1 the lantern lit, and above
  /// that a ray `stage - 1` pixels out either side, up to
  /// [rays].
  int get stage {
    final l = TerrariumArt.lamp;
    final rays = this.rays;
    final top = rays + 1;
    final t = time % l.every;
    if (t < l.rise) return 1 + (rays * t / l.rise).floor();
    if (t < l.rise + l.hold) return top;
    if (t < l.rise + l.hold + l.fade) {
      final down = (top * (t - l.rise - l.hold) / l.fade).floor();
      return top - down.clamp(0, rays);
    }
    return 0;
  }

  /// How far its ray reaches either side today ([WindowDay.lampRays]).
  int get rays => isMounted
      ? WindowDays.all[game.windowDay.shown].lampRays
      : TerrariumArt.lamp.rays;

  /// Whether its beam sweeps today ([WindowDay.beam]).
  bool get sweeping => isMounted && WindowDays.all[game.windowDay.shown].beam;

  /// Every pixel of the flash now (top-lefts of coarse pixels) and whether
  /// it's the lamp itself (else a ray).
  List<(ui.Offset, bool)> get pixels {
    final s = stage;
    if (s == 0) return const [];
    const px = TerrariumArt.coarse * 1.0;
    final at = TerrariumArt.lamp.at;
    return [
      (at, true),
      for (var k = 1; k < s; k++) ...[
        (at - ui.Offset(k * px, 0), false),
        (at + ui.Offset(k * px, 0), false),
      ],
    ];
  }

  /// The lantern's middle.
  static ui.Offset get middle =>
      TerrariumArt.lamp.at +
      const ui.Offset(TerrariumArt.coarse / 2, TerrariumArt.coarse / 2);

  /// The beams' angles now (radians, 0 facing us), the lens's two sides.
  static List<double> anglesAt(double time) {
    final a = 2 * math.pi * time / TerrariumArt.beam.turn;
    return [a, a + math.pi];
  }

  /// How much a beam turned [angle] from us faces us: 0 until
  /// [LampSweep.facingFrom], 1 dead on.
  static double facingOf(double angle) {
    final from = TerrariumArt.beam.facingFrom;
    final f = ((math.cos(angle) - from) / (1 - from)).clamp(0.0, 1.0);
    return f * f;
  }

  /// How much the lamp faces us at [time]: its nearer beam's [facingOf].
  static double flareAt(double time) =>
      anglesAt(time).map(facingOf).reduce(math.max);

  static const _bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

  /// The beam's light at the middle of the coarse pixel at [p], 0 to 1.
  static double lightAt(ui.Offset p, List<double> angles, double flare) {
    final b = TerrariumArt.beam;
    final m = middle;
    var light = 0.0;
    for (final angle in angles) {
      final side = math.sin(angle), toward = math.cos(angle);
      final length = b.reach * side.abs();
      if (length < TerrariumArt.coarse) continue;
      final u = (p.dx - m.dx) * side.sign;
      if (u <= 0 || u >= length) continue;
      final middleY = m.dy - u * toward * b.dip / b.reach;
      final half =
          b.near +
          (b.far - b.near) *
              (u / b.reach) *
              (1 + b.facingWiden * math.max(0.0, toward));
      final v = (p.dy - middleY).abs();
      if (v >= half) continue;
      final bright = toward >= 0
          ? 0.75 + 0.35 * toward
          : 0.75 * (1 - (1 - b.dimAway) * -toward);
      final along = math.pow(1 - u / length, 0.6);
      final across = math.pow(1 - (v / half) * (v / half), 0.5);
      light = math.max(light, bright * along * across);
    }
    // The lantern's glow, wider and brighter as a beam faces us.
    final r = (p - m).distance;
    final reach = 3 + b.halo * flare;
    if (r < reach) {
      light = math.max(
        light,
        (0.45 + 0.75 * flare) * math.pow(1 - r / reach, 1.1),
      );
    }
    // The glare: spikes out from the lantern as it faces us, long across
    // and short up and down.
    if (flare > 0) {
      final dx = (p.dx - m.dx).abs(), dy = (p.dy - m.dy).abs();
      final across = b.glare * flare, up = b.glare * 0.4 * flare;
      // Each spike tapers from three rows thick at the lantern to one.
      if (dx < across && dy < 1 + 2.5 * (1 - dx / across)) {
        light = math.max(light, flare * 1.15 * math.pow(1 - dx / across, 0.7));
      }
      if (dy < up && dx < 1 + 1.5 * (1 - dy / up)) {
        light = math.max(light, flare * 1.05 * (1 - dy / up));
      }
    }
    return light;
  }

  /// Every coarse pixel of the beam at [time], and of its light on the
  /// sea. [still] (Reduce Motion): only the lantern's steady glow.
  static List<BeamCell> beamCells(double time, {bool still = false}) {
    const c = TerrariumArt.coarse;
    final b = TerrariumArt.beam;
    final angles = still ? const <double>[] : anglesAt(time);
    final flare = still ? 0.0 : flareAt(time);
    final at = TerrariumArt.lamp.at;
    final cells = <BeamCell>[];
    BeamLevel? levelOf(double light, int x, int y) {
      final i = ((y ~/ c) % 4) * 4 + (x ~/ c) % 4;
      final step = light * 3.6 + (_bayer[i] + 0.5) / 16 - 0.5;
      if (light > 0.92) return BeamLevel.lamp;
      if (step < 1) return null;
      if (step < 2) return BeamLevel.faint;
      if (step < 3) return BeamLevel.dim;
      return BeamLevel.core;
    }

    final left = (at.dx - b.reach).toInt(), right = (at.dx + b.reach).toInt();
    final top = (at.dy - 16).toInt(), bottom = (at.dy + 12).toInt();
    for (var y = top; y < bottom; y += c) {
      for (var x = left; x < right; x += c) {
        final p = ui.Offset(x + c / 2, y + c / 2);
        final light = lightAt(p, angles, flare);
        if (light <= 0) continue;
        final level = levelOf(light, x, y);
        if (level == null) continue;
        cells.add((at: ui.Offset(x.toDouble(), y.toDouble()), level: level));
      }
    }
    if (flare <= 0) return cells;
    // Its light on the sea: a road of warm glitter toward us under the
    // lantern, along every other row (the wave crests), shimmering.
    final sea = TerrariumArt.sea;
    final m = middle;
    final shimmer = (time * 8).floor();
    final first = sea.horizon.toInt() + (sea.horizon.toInt() % c);
    for (var y = first; y < sea.area.bottom; y += c) {
      final near = (y - sea.horizon) / (sea.area.bottom - sea.horizon);
      final wide = b.road.$1 + (b.road.$2 - b.road.$1) * near;
      final crest = (y ~/ c).isEven;
      for (var x = (m.dx - wide).floor() ~/ c * c; x < m.dx + wide; x += c) {
        final off = ((x + c / 2) - m.dx).abs() / wide;
        if (off >= 1) continue;
        final chance =
            flare *
            math.pow(1 - off, 1.5) *
            (crest ? 0.75 : 0.2) *
            (1 - near * 0.5);
        final h =
            ((x * 73856093) ^ (y * 19349663) ^ (shimmer * 83492791)) & 0xffff;
        final roll = h / 0xffff;
        if (roll >= chance) continue;
        cells.add((
          at: ui.Offset(x.toDouble(), y.toDouble()),
          level: roll < chance * 0.25 ? BeamLevel.core : BeamLevel.sea,
        ));
      }
    }
    return cells;
  }

  static final _mask = ui.Paint()
    ..blendMode = ui.BlendMode.dstIn
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  void render(ui.Canvas canvas) {
    if (sweeping) {
      _renderBeam(canvas);
      return;
    }
    if (game.reduceMotion) return;
    drawFlash(canvas, game.lighting.sea);
  }

  /// Draws the day's flash as it is now, in art pixels (the bug's card
  /// draws its lighthouse with this too, `PortraitView`).
  void drawFlash(ui.Canvas canvas, SeaColors colors) {
    const px = TerrariumArt.coarse * 1.0;
    final lamp = ui.Paint()
      ..color = colors.lamp
      ..isAntiAlias = false;
    final ray = ui.Paint()
      ..color = colors.lampRay
      ..isAntiAlias = false;
    for (final (p, isLamp) in pixels) {
      canvas.drawRect(p & const ui.Size(px, px), isLamp ? lamp : ray);
    }
  }

  void _renderBeam(ui.Canvas canvas) {
    final colors = game.lighting.sea;
    final cells = beamCells(time, still: game.reduceMotion);
    if (cells.isEmpty) return;
    const px = TerrariumArt.coarse * 1.0;
    final paths = {for (final l in BeamLevel.values) l: ui.Path()};
    final hole = TerrariumArt.beam.hole, tower = TerrariumArt.beam.tower;
    final open = {for (final l in BeamLevel.values) l: ui.Path()};
    var bounds = ui.Rect.zero;
    // Past the art's side the masks have no pixels to keep it off the
    // wall, so it's held to the window's opening too.
    canvas.save();
    canvas.clipRect(TerrariumArt.view);
    for (final cell in cells) {
      final r = cell.at & const ui.Size(px, px);
      if (!r.overlaps(TerrariumArt.view)) continue;
      paths[cell.level]!.addRect(r);
      bounds = bounds.isEmpty ? r : bounds.expandToInclude(r);
      // The sky round the lighthouse's top is out of the sky mask: drawn
      // there as it is, off the tower.
      if (hole.overlaps(r) && !tower.overlaps(r)) open[cell.level]!.addRect(r);
    }
    final paints = {
      BeamLevel.faint: colors.beamFaint,
      BeamLevel.dim: colors.beamDim,
      BeamLevel.core: colors.beam,
      BeamLevel.lamp: colors.lamp,
      BeamLevel.sea: colors.beamSea,
    };
    void fill(Map<BeamLevel, ui.Path> of) {
      for (final MapEntry(:key, :value) in of.entries) {
        canvas.drawPath(
          value,
          ui.Paint()
            ..color = paints[key]!
            ..isAntiAlias = false,
        );
      }
    }

    for (final mask in [sky, sea]) {
      if (mask == null) continue;
      if (bounds.isEmpty) break;
      canvas.saveLayer(bounds, ui.Paint());
      fill(paths);
      canvas.drawImage(mask, ui.Offset.zero, _mask);
      canvas.restore();
    }
    fill(open);
    canvas.restore();
    // As a beam faces us, a soft bloom of its light round the lantern
    // (soft light, so smooth), over the view.
    final flare = game.reduceMotion ? 0.0 : flareAt(time);
    if (flare > 0) {
      final reach = TerrariumArt.beam.bloom;
      canvas.save();
      canvas.clipRect(TerrariumArt.view);
      canvas.drawCircle(
        middle,
        reach,
        ui.Paint()
          ..blendMode = ui.BlendMode.screen
          ..shader = ui.Gradient.radial(
            middle,
            reach,
            [
              colors.lampRay.withValues(alpha: 0.45 * flare),
              colors.lampRay.withValues(alpha: 0.12 * flare),
              colors.lampRay.withValues(alpha: 0),
            ],
            const [0, 0.35, 1],
          ),
      );
      canvas.restore();
    }
    // The lantern itself, lit through its glass, never masked.
    canvas.drawRect(
      TerrariumArt.lamp.at & const ui.Size(px, px),
      ui.Paint()
        ..color = colors.lamp
        ..isAntiAlias = false,
    );
  }
}
