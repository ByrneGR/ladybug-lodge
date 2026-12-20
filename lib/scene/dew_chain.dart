import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';

/// A dew chain: misting a plant while others are still glowing with dew
/// (`PlantSprite.dewBright`) links it to them. Each link is a step up: a thread
/// of dew leaps from the last plant misted to the new one and bursts on
/// it, bigger the longer the chain; the glow ripples back through every
/// plant in the chain, newest to oldest, each flaring and starting its
/// hold over (`PlantSprite.chainFlare`), so a quick run keeps the whole
/// chain glowing; the new one's glow blooms brighter ([bloomScale]); the
/// haptic firms ([tap]) and the shimmer rings louder ([volume]); and a
/// chain [cheerAt] long has the nearest bugs cheer.
abstract final class DewChain {
  /// A chain this long has the bugs nearest the plant cheer.
  static const cheerAt = 4;

  /// How many bugs cheer, nearest first.
  static const cheerers = 3;

  /// Seconds between each older plant's flare as the glow ripples back.
  static const rippleStagger = 0.12;

  /// How much brighter the new plant's glow blooms on [link] (1 the first).
  static double bloomScale(int link) => 1 + 0.18 * (math.min(link, 6) - 1);

  /// How much wider its bloom blurs on [link].
  static double blurScale(int link) => 1 + 0.12 * (math.min(link, 6) - 1);

  /// How hard the haptic tap is on [link]: 0 light, 1 medium, 2 heavy.
  static int tap(int link) => switch (link) {
    < 2 => 0,
    < 4 => 1,
    _ => 2,
  };

  /// How loud the shimmer is on [link].
  static double volume(int link) => 0.8 + 0.05 * (math.min(link, 5) - 1);

  /// How many sparks burst on the plant a thread lands on, on [link].
  static int sparks(int link) => 6 + 3 * math.min(link, 6);

  /// How far they fly (art pixels a second, at most) on [link].
  static double sparkSpeed(int link) => 34.0 + 6 * math.min(link, 6);

  /// A flare's extra glow [t] seconds after it fires: a quick rise and a
  /// slower fall, gone by [flareFor].
  static double flareAt(double t) {
    if (t < 0 || t >= flareFor) return 0;
    const rise = 0.08;
    if (t < rise) return flareHigh * t / rise;
    final k = (t - rise) / (flareFor - rise);
    return flareHigh * (1 - k) * (1 - k);
  }

  static const flareFor = 0.6, flareHigh = 0.55;

  /// What the hint adds on [link].
  static String? noteOf(int link) => link < 2 ? null : 'Dew chain ×$link';
}

/// A thread of dew leaping from [from] to [to] (the tops of the last plant
/// misted and the new one, art pixels) as a link of a [DewChain] joins:
/// a bright bead arcs over, trailing dew and shedding sparkles that drift
/// down, then bursts on [to] in a ring and a spray of sparks, more of them
/// the longer the chain ([link]). Whole coarse pixels in the dew glow's
/// blues with cream glints, over the ground ([Depth.guide]); gone once
/// played. None with Reduce Motion.
class DewThread extends Component with HasGameReference<TerrariumGame> {
  DewThread(
    this.from,
    this.to, {
    required this.link,
    required math.Random random,
  }) : travel = travelOf((to - from).distance),
       _sparks = [
         for (var i = 0; i < DewChain.sparks(link); i++)
           (
             way:
                 2 *
                 math.pi *
                 (i + random.nextDouble() * 0.6) /
                 DewChain.sparks(link),
             speed:
                 DewChain.sparkSpeed(link) *
                 (0.45 + 0.55 * random.nextDouble()),
             color: burstColors[i % burstColors.length],
           ),
       ],
       _shed = [
         for (var i = 0; i < shedCount; i++)
           (
             along: (i + random.nextDouble()) / shedCount,
             drift: (random.nextDouble() - 0.5) * 10,
             color: burstColors[(i * 2 + 1) % burstColors.length],
           ),
       ],
       super(priority: Depth.guide + 1);

  final ui.Offset from, to;

  /// Which link of the chain it makes (2 the first thread).
  final int link;

  /// Seconds the bead takes to arc over.
  final double travel;

  final List<({double way, double speed, ui.Color color})> _sparks;
  final List<({double along, double drift, ui.Color color})> _shed;

  /// How long the bead's arc takes for [distance] art pixels.
  static double travelOf(double distance) =>
      (0.28 + distance / 520).clamp(0.28, 0.6);

  /// How high it arcs over the straight line: a share of the distance, at
  /// least [arcLeast].
  static const arcShare = 0.35, arcLeast = 14.0;

  /// The trail: how far back along its arc (a share of the way) it reaches,
  /// in how many beads.
  static const trailShare = 0.32, trailBeads = 9;

  /// Sparkles shed along the arc: how many, how long each lingers and how
  /// fast it sinks.
  static const shedCount = 8, shedLife = 0.55, shedSink = 14.0;

  /// The burst on [to]: how long its sparks last, how hard they fall, and
  /// its ring's reach and life.
  static const sparkLife = 0.7, gravity = 70.0;
  static const ringReach = 20.0, ringLife = 0.45;

  static final burstColors = [
    PlantSprite.dewColors.inner,
    Palette.cream3,
    PlantSprite.dewColors.middle,
    Palette.cream3,
  ];

  /// When the whole of it is done.
  double get lasts => travel + math.max(sparkLife, ringLife) + 0.05;

  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    if (_time >= lasts) removeFromParent();
  }

  /// Seconds since it set off.
  double get time => _time;

  /// Whether the bead has landed on [to].
  bool get landed => _time >= travel;

  /// The point [k] (0 to 1) of the way along its arc.
  ui.Offset arcAt(double k) {
    final d = to - from;
    final lift = math.max(arcLeast, d.distance * arcShare);
    return ui.Offset(
      from.dx + d.dx * k,
      from.dy + d.dy * k - lift * 4 * k * (1 - k),
    );
  }

  static ui.Offset _snap(ui.Offset p) =>
      ui.Offset(TerrariumArt.snapCoarse(p.dx), TerrariumArt.snapCoarse(p.dy));

  /// Every coarse pixel drawn now: its top-left, color and how opaque.
  List<(ui.Offset, ui.Color, double)> get pixelsNow {
    final out = <(ui.Offset, ui.Color, double)>[];
    final t = _time;
    if (t < travel) {
      // Eased: quick off, quicker in.
      final k = t / travel;
      final head = k * k * (3 - 2 * k) * 0.4 + k * 0.6;
      for (var i = trailBeads; i >= 1; i--) {
        final back = head - trailShare * i / trailBeads;
        if (back <= 0) continue;
        final fade = 1 - i / (trailBeads + 1);
        out.add((
          _snap(arcAt(back)),
          i.isEven ? PlantSprite.dewColors.middle : PlantSprite.dewColors.inner,
          fade * 0.85,
        ));
      }
      final p = _snap(arcAt(head));
      const px = TerrariumArt.coarse * 1.0;
      out
        ..add((p, Palette.cream3, 1))
        ..add((p.translate(-px, 0), PlantSprite.dewColors.inner, 0.9))
        ..add((p.translate(px, 0), PlantSprite.dewColors.inner, 0.9))
        ..add((p.translate(0, -px), PlantSprite.dewColors.inner, 0.9))
        ..add((p.translate(0, px), PlantSprite.dewColors.inner, 0.9));
      // Sparkles shed where it's been.
      for (final s in _shed) {
        if (s.along > head) continue;
        final age = (head - s.along) * travel;
        if (age >= shedLife) continue;
        final at = arcAt(s.along).translate(s.drift * age, shedSink * age);
        out.add((_snap(at), s.color, 1 - age / shedLife));
      }
      return out;
    }
    final since = t - travel;
    // Sparkles shed late along the arc still fading.
    for (final s in _shed) {
      final age = since + (1 - s.along) * travel;
      if (age >= shedLife) continue;
      final at = arcAt(s.along).translate(s.drift * age, shedSink * age);
      out.add((_snap(at), s.color, 1 - age / shedLife));
    }
    // The ring.
    if (since < ringLife) {
      final k = since / ringLife;
      final r = 4 + (ringReach - 4) * (1 - (1 - k) * (1 - k));
      final n = (2 * math.pi * r / (TerrariumArt.coarse * 1.5)).ceil();
      final seen = <ui.Offset>{};
      for (var i = 0; i < n; i++) {
        final a = 2 * math.pi * i / n;
        final p = _snap(to.translate(math.cos(a) * r, math.sin(a) * r * 0.6));
        if (seen.add(p)) {
          out.add((p, PlantSprite.dewColors.inner, (1 - k) * 0.9));
        }
      }
    }
    // The sparks.
    if (since < sparkLife) {
      final fade = 1 - since / sparkLife;
      for (final s in _sparks) {
        final at = to.translate(
          math.cos(s.way) * s.speed * since,
          math.sin(s.way) * s.speed * since + gravity * since * since / 2,
        );
        out.add((_snap(at), s.color, fade));
      }
    }
    return out;
  }

  @override
  void render(ui.Canvas canvas) {
    const px = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint();
    for (final (p, color, alpha) in pixelsNow) {
      paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawRect(p & const ui.Size(px, px), paint);
    }
  }
}
