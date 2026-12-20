import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// One coarse pixel of the sea: its top-left, and how far its nearest sea
/// pixel is from the shore (art pixels).
typedef SeaCell = ({ui.Offset at, int shore});

/// The sea's coarse pixels, read from [TerrariumArt.seaFile]'s bytes
/// (RGBA, the art's size): every coarse pixel with any sea in it.
List<SeaCell> seaCellsOf(Uint8List rgba, int width) {
  const c = TerrariumArt.coarse;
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

  /// A cell's ragged offset, so the foam's edge isn't a smooth line: the
  /// same for a cell every wave.
  static double jitterOf(ui.Offset at) {
    final h = (at.dx * 73856093).toInt() ^ (at.dy * 19349663).toInt();
    return (h & 0xff) / 255 * 1.5;
  }

  /// Whether [cell] is foam now, and whether it's the wave's leading
  /// edge: a thin line of white out where the wave has reached, a pale
  /// trail a pixel behind it, and the painted shore inside that.
  (bool foam, bool edge) foamAt(SeaCell cell) {
    final r = reachAt(cell.at.dx);
    if (r <= 0) return (false, false);
    final d = cell.shore + jitterOf(cell.at);
    const c = TerrariumArt.coarse;
    if (d > r || d <= r - 2 * c) return (false, false);
    return (true, d > r - c);
  }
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
    math.Random? random,
  }) : _random = random ?? math.Random(),
       super(priority: Depth.sea) {
    lap = ShoreLap(_random);
    _openWater = [
      for (final c in cells)
        if (c.shore >= TerrariumArt.sea.glintFrom) c,
    ];
    _foamy = [
      for (final c in cells)
        if (c.shore <= TerrariumArt.sea.lapReach.$2 + 2 &&
            !TerrariumArt.sea.foamKeepOut.any((k) => k.contains(c.at)))
          c,
    ];
    _nextGlint = _between(TerrariumArt.sea.glintEvery);
    _wait = _between(TerrariumArt.sea.boatEvery);
  }

  /// The sea's pixels ([TerrariumArt.seaFile]) and the sky's
  /// ([TerrariumArt.skyFile]), as masks.
  final ui.Image sea;
  final ui.Image sky;

  /// The sea's coarse pixels.
  final List<SeaCell> cells;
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

  ui.Paint _fill(ui.Color c) => ui.Paint()
    ..color = c
    ..isAntiAlias = false;

  @override
  void render(ui.Canvas canvas) {
    if (game.reduceMotion) return;
    final colors = game.lighting.sea;
    final area = TerrariumArt.sea.area;

    canvas.saveLayer(area, ui.Paint());
    final foam = _fill(colors.foam), edge = _fill(colors.foamEdge);
    for (final c in _foamy) {
      final (on, lead) = lap.foamAt(c);
      if (on) canvas.drawRect(c.at & _cell, lead ? edge : foam);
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

/// The lighthouse's lamp flashing as its light turns
/// ([TerrariumArt.lamp]): every so often its lantern lights up and throws
/// a ray out either side ([rays]: short by day, long at night), then dims. On whole
/// coarse pixels, in [SeaColors.lamp] and [SeaColors.lampRay]. With
/// Reduce Motion it doesn't flash.
class LighthouseLamp extends Component with HasGameReference<TerrariumGame> {
  LighthouseLamp() : super(priority: Depth.sea);

  /// Seconds into the light's turn.
  double time = 0;

  @override
  void update(double dt) {
    if (game.reduceMotion) return;
    time = (time + dt) % TerrariumArt.lamp.every;
  }

  /// How bright the flash is now: 0 dark, 1 the lantern lit, and above
  /// that a ray `stage - 1` pixels out either side, up to
  /// [rays].
  int get stage {
    final l = TerrariumArt.lamp;
    final rays = this.rays;
    final top = rays + 1;
    final t = time;
    if (t < l.rise) return 1 + (rays * t / l.rise).floor();
    if (t < l.rise + l.hold) return top;
    if (t < l.rise + l.hold + l.fade) {
      final down = (top * (t - l.rise - l.hold) / l.fade).floor();
      return top - down.clamp(0, rays);
    }
    return 0;
  }

  /// How far its ray reaches either side today ([WindowDay.lampRays]):
  /// far at night.
  int get rays => isMounted
      ? WindowDays.all[game.windowDay.shown].lampRays
      : TerrariumArt.lamp.rays;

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

  @override
  void render(ui.Canvas canvas) {
    if (game.reduceMotion) return;
    final colors = game.lighting.sea;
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
}
