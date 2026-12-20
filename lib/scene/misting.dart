import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The mister's rules, in art pixels and seconds: how it sprays while a
/// finger is down (`TerrariumGame.mistStart`, `mistMove`, `mistEnd`).
abstract final class Mister {
  /// Seconds between the trigger's squeezes while the finger is down: each
  /// a puff of mist, a soft "psst" and a light tap.
  static const puffEvery = 0.24;

  /// How near the finger a plant's painted pixels must be for the mist to
  /// reach it.
  static const reach = 9.0;

  /// A plant is misted all the way round: its outline is split into
  /// [sides] wedges about its middle (the first at its top, going round
  /// clockwise), and the mist must reach [sidesToMist] of them, so one
  /// lap round it does it and the side by the soil can be missed.
  static const sides = 6, sidesToMist = 5;

  /// Mist this near a plant's middle (a share of the way out to its
  /// painted edge) reaches no side: holding still on it isn't round it.
  static const innerShare = 0.3;

  /// Seconds with no mist on a plant before the sides it's had are
  /// forgotten, so a lap can be finished over two presses.
  static const forgetAfter = 3.0;

  /// The side of a plant painted in [bounds] (art pixels) that mist at
  /// [at] reaches, 0 to [sides] - 1, or null if it's on the middle.
  /// Measured as if the plant were round, so a low wide plant's sides are
  /// as easy to reach as a tall one's.
  static int? sideOf(ui.Rect bounds, ui.Offset at) {
    final c = bounds.center;
    final dx = (at.dx - c.dx) / math.max(1.0, bounds.width / 2);
    final dy = (at.dy - c.dy) / math.max(1.0, bounds.height / 2);
    if (dx * dx + dy * dy < innerShare * innerShare) return null;
    const turn = 2 * math.pi;
    // 0 straight up, growing clockwise (y is down), each side centered.
    final a = (math.atan2(dx, -dy) + math.pi / sides) % turn;
    return (a / (turn / sides)).floor() % sides;
  }

  /// Where the mist settles from the finger: just over its tip, so the
  /// finger never hides it.
  static const target = ui.Offset(0, -22);

  /// Where the bottle's nozzle sits from the finger: up and to the right
  /// of where the mist settles, so it drifts down onto it and the bottle
  /// stays clear of both.
  static const nozzle = ui.Offset(16, -46);

  /// The bottle (`art/source/draw_mister.py`), and its nozzle's tip in it
  /// (`NOZZLE`).
  static const bottleFile = 'icons/mister.png';
  static const nozzleAt = ui.Offset(1, 6);
}

/// A droplet of mist resting on a plant: a pixel ([size] 1) or a bead two
/// pixels square, at ([x], [y]) on its canvas. It dries off once the
/// plant's glisten falls under [dryAt] (0 to 1), so they go one by one,
/// and it twinkles at its own [phase].
class MistBead {
  MistBead(this.x, this.y, {required this.dryAt, required this.phase});
  final int x, y;
  final double dryAt, phase;

  /// 1, a fleck; 2, a bead that's gathered more mist.
  int size = 1;
}

/// The mist on one plant ([PlantSprite.mist]): the droplets gathering on
/// its foliage while the mister's over it, and how much it glistens: up
/// to 1 as it's misted, held for [holdFor] once the mist moves off, then
/// fading over [fadeFor], the droplets drying off as it does.
class PlantMist {
  PlantMist(this.spots, {math.Random? random})
    : _random = random ?? math.Random();

  /// Where droplets may rest on its canvas: its foliage's pixels, inside
  /// its outline (`TerrariumGame.mistSpots`).
  final List<math.Point<int>> spots;
  final math.Random _random;

  /// Its droplets, first gathered first.
  final beads = <MistBead>[];

  /// How much it glistens, 0 to 1.
  double get glisten => _glisten;
  double _glisten = 0;

  /// Seconds since the mist was last on it.
  double _since = double.infinity;

  /// Its own clock, for the twinkles.
  double time = 0;

  /// How fast it comes to glisten under the mist, a second.
  static const riseRate = 4.0;

  /// How long it glistens fully once the mist moves off, then how long it
  /// takes to dry.
  static const holdFor = 5.0, fadeFor = 7.0;

  /// The most droplets a plant gathers, and how many settle a second
  /// under the mist.
  static const most = 34, perSecond = 70.0;

  /// The share of droplets that gather into beads.
  static const beadShare = 0.35;

  /// How often each droplet twinkles (a second), and for how long.
  static const twinkleRate = 0.32, twinkleFor = 0.11;

  double _owed = 0;

  /// Whether there's anything to draw.
  bool get showing => _glisten > 0 && beads.isNotEmpty;

  /// The mist is on it for [dt] seconds: it glistens, droplets settle,
  /// and once it has [most], some gather into beads.
  void spray(double dt) {
    _since = 0;
    _glisten = math.min(1, _glisten + dt * riseRate);
    if (spots.isEmpty) return;
    _owed += dt * perSecond;
    while (_owed >= 1) {
      _owed -= 1;
      if (beads.length < most) {
        final p = spots[_random.nextInt(spots.length)];
        if (beads.any((b) => (b.x - p.x).abs() < 2 && (b.y - p.y).abs() < 2)) {
          continue;
        }
        beads.add(
          MistBead(
            p.x,
            p.y,
            dryAt: _random.nextDouble() * 0.95,
            phase: _random.nextDouble(),
          ),
        );
      } else {
        final small = beads.where((b) => b.size == 1).toList();
        final beadsNow = beads.length - small.length;
        if (small.isNotEmpty && beadsNow < most * beadShare) {
          small[_random.nextInt(small.length)].size = 2;
        }
      }
    }
  }

  void update(double dt) {
    time += dt;
    _since += dt;
    if (_since > holdFor && _glisten > 0) {
      // Only the part of [dt] past the hold dries it.
      final drying = math.min(dt, _since - holdFor);
      _glisten = math.max(0, _glisten - drying / fadeFor);
      if (_glisten == 0) beads.clear();
    }
  }

  /// Whether [bead] is still there (it dries as the glisten falls).
  bool shows(MistBead bead) => _glisten > bead.dryAt;

  /// How brightly [bead] twinkles now, 0 to 1: a brief flash now and then,
  /// at its own phase. None with [still].
  double twinkle(MistBead bead, {bool still = false}) {
    if (still) return 0;
    final p = (time * twinkleRate + bead.phase) % 1.0;
    if (p >= twinkleFor) return 0;
    return math.sin(math.pi * p / twinkleFor) * _glisten;
  }

  /// Draws the droplets on [canvas] in the plant's canvas pixels, each
  /// row slid aside by [asideOf] as the plant leans.
  void render(
    ui.Canvas canvas,
    double Function(int row) asideOf, {
    bool still = false,
  }) {
    if (!showing) return;
    final paint = ui.Paint()..isAntiAlias = false;
    void px(double x, double y, ui.Color c, double alpha) {
      if (alpha <= 0) return;
      canvas.drawRect(
        ui.Rect.fromLTWH(x, y, 1, 1),
        paint..color = c.withValues(alpha: alpha.clamp(0.0, 1.0)),
      );
    }

    // Fully there while it glistens, fading in its last moments.
    final a = math.min(1.0, _glisten * 3);
    for (final b in beads) {
      if (!shows(b)) continue;
      final x = b.x + asideOf(b.y), y = b.y.toDouble();
      if (b.size == 1) {
        px(x, y, Palette.cream2, 0.85 * a);
      } else {
        // A bead of water lit from the upper left: a glint, the sky's
        // lavender through it, a darker underside so it sits on the leaf.
        px(x, y, Palette.cream3, a);
        px(x + 1, y, Palette.dusk4, 0.9 * a);
        px(x, y + 1, Palette.dusk3, 0.9 * a);
        px(x + 1, y + 1, Palette.dusk1, 0.75 * a);
      }
      final t = twinkle(b, still: still);
      if (t > 0.05) {
        // A star of light, longer at its peak.
        px(x, y, Palette.cream3, 1);
        for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          px(x + dx, y + dy, Palette.cream3, t);
        }
        if (t > 0.6) {
          for (final (dx, dy) in const [(2, 0), (-2, 0), (0, 2), (0, -2)]) {
            px(x + dx, y + dy, Palette.cream2, t * 0.6);
          }
        }
      }
    }
  }
}

/// A speck of mist in the air ([MistCloud]): fine, a pixel; or soft, a
/// pale dithered puff that grows as it fades.
class MistParticle {
  MistParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.color,
    this.soft = false,
  });
  double x, y, vx, vy;
  final double life;
  final ui.Color color;
  final bool soft;
  double age = 0;

  bool get gone => age >= life;
}

/// The mister in the jar: the spray bottle under the finger while it's
/// down, and the soft cloud of fine mist it puffs, drifting down and out,
/// slowing, fading. On whole art pixels, over the ground band.
class MistCloud extends Component with HasGameReference<TerrariumGame> {
  MistCloud({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.guide + 2);

  final math.Random _random;

  /// The specks in the air.
  final particles = <MistParticle>[];

  /// Where the finger is, art pixels, while it's down; null otherwise.
  ui.Offset? finger;

  /// Seconds since the last squeeze, for the bottle's recoil.
  double _sinceSqueeze = double.infinity;

  /// The most specks in the air at once.
  static const most = 700;

  /// Fine specks and soft puffs a squeeze sends out.
  static const finePerPuff = 64, softPerPuff = 9;

  /// Fine specks a second that drift out between squeezes.
  static const trickle = 90.0;

  /// How quickly the air slows a speck, a second.
  static const drag = 5.5;

  /// How much a fine speck sinks, and a soft puff rises, art pixels a
  /// second squared.
  static const sink = 22.0, rise = 5.0;

  /// How long the bottle recoils after a squeeze.
  static const recoilFor = 0.08;

  double _owed = 0;

  static const _fine = [
    Palette.cream3,
    Palette.cream3,
    Palette.cream2,
    Palette.cream2,
    Palette.dusk4,
    Palette.dusk3,
  ];

  /// The nozzle's tip, art pixels, for a finger at [at].
  static ui.Offset nozzleFor(ui.Offset at) => at + Mister.nozzle;

  /// The bottle's image, once loaded.
  ui.Image? _bottle;

  @override
  Future<void> onLoad() async {
    _bottle = await game.images.load(Mister.bottleFile);
  }

  /// A squeeze of the trigger: a burst of mist from the nozzle toward the
  /// finger, fanning out. With [still] (Reduce Motion), the mist just
  /// shows round the finger and fades, not drifting.
  void puff({bool still = false}) {
    final at = finger;
    if (at == null) return;
    _sinceSqueeze = 0;
    for (var i = 0; i < finePerPuff; i++) {
      _spawn(at, soft: false, still: still, burst: true);
    }
    for (var i = 0; i < softPerPuff; i++) {
      _spawn(at, soft: true, still: still, burst: true);
    }
  }

  void _spawn(
    ui.Offset at, {
    required bool soft,
    required bool still,
    bool burst = false,
  }) {
    if (particles.length >= most) particles.removeAt(0);
    final r = _random;
    final from = nozzleFor(at);
    // Where it'd come to rest: round the mist's middle, in a soft spread.
    final angle = r.nextDouble() * math.pi * 2;
    final spread = (soft ? 7.0 : 10.0) * math.sqrt(r.nextDouble());
    final land =
        at + ui.Offset(math.cos(angle), math.sin(angle) * 0.6) * spread;
    final life =
        (soft ? 0.9 : 0.55) +
        r.nextDouble() * (soft ? 0.7 : 0.9) * (burst ? 1 : 0.7);
    if (still) {
      particles.add(
        MistParticle(
          x: land.dx,
          y: land.dy,
          vx: 0,
          vy: 0,
          life: life,
          color: soft ? Palette.cream3 : _fine[r.nextInt(_fine.length)],
          soft: soft,
        ),
      );
      return;
    }
    // Thrown so the air's drag brings it to rest about there.
    final go = (land - from) * drag * (0.8 + r.nextDouble() * 0.35);
    particles.add(
      MistParticle(
        x: from.dx + r.nextDouble() - 0.5,
        y: from.dy + r.nextDouble() - 0.5,
        vx: go.dx,
        vy: go.dy,
        life: life,
        color: soft ? Palette.cream3 : _fine[r.nextInt(_fine.length)],
        soft: soft,
      ),
    );
  }

  @override
  void update(double dt) {
    _sinceSqueeze += dt;
    final still = game.reduceMotion;
    if (finger case final at? when !still) {
      _owed += dt * trickle;
      while (_owed >= 1) {
        _owed -= 1;
        _spawn(at, soft: false, still: false);
      }
    }
    final slow = math.exp(-drag * dt);
    for (final p in particles) {
      p.age += dt;
      if (still) continue;
      p.vx *= slow;
      p.vy *= slow;
      p.vy += (p.soft ? -rise : sink) * dt;
      // A little shimmer, as mist hangs in the air.
      p.vx += (_random.nextDouble() - 0.5) * 30 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
    }
    particles.removeWhere((p) => p.gone);
  }

  /// Steps a speck's fading is drawn in, so the cloud is a few batches
  /// of points, not a draw a pixel.
  static const alphaSteps = 12;

  @override
  void render(ui.Canvas canvas) {
    // Each pixel's middle, by alpha step (the top byte) and color.
    final batches = <int, List<double>>{};
    void px(int x, int y, ui.Color c, double alpha) {
      final step = (alpha.clamp(0.0, 1.0) * alphaSteps).round();
      if (step <= 0) return;
      final key = (step << 24) | (c.toARGB32() & 0xFFFFFF);
      (batches[key] ??= []).addAll([x + 0.5, y + 0.5]);
    }

    for (final p in particles) {
      final k = p.age / p.life;
      final x = p.x.floor(), y = p.y.floor();
      if (!p.soft) {
        // In fast, it's a bright fleck; then it hangs, fading.
        px(x, y, p.color, (1 - k * k) * (k < 0.15 ? 1 : 0.9));
        continue;
      }
      // A soft puff: a dithered disc, growing as it fades.
      final radius = 2 + k * 5;
      final alpha = 0.38 * (1 - k) * math.min(1, k * 6 + 0.3);
      final r = radius.ceil();
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          if (dx * dx + dy * dy > radius * radius) continue;
          if ((x + dx + y + dy).isOdd) continue;
          px(x + dx, y + dy, p.color, alpha);
        }
      }
    }
    final paint = ui.Paint()
      ..isAntiAlias = false
      ..strokeWidth = 1
      ..strokeCap = ui.StrokeCap.square;
    for (final MapEntry(key: key, value: points) in batches.entries) {
      final rgb = ui.Color(0xFF000000 | (key & 0xFFFFFF));
      paint.color = rgb.withValues(alpha: (key >> 24) / alphaSteps);
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(points),
        paint,
      );
    }
    final at = finger;
    final bottle = _bottle;
    if (at == null || bottle == null) return;
    // The bottle, its nozzle up and to the right of the finger, recoiling
    // a pixel as it's squeezed.
    final recoil = _sinceSqueeze < recoilFor ? 1.0 : 0.0;
    final origin = nozzleFor(at) - Mister.nozzleAt;
    canvas.drawImage(
      bottle,
      ui.Offset(origin.dx.roundToDouble() + recoil, origin.dy.roundToDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.none,
    );
  }
}
