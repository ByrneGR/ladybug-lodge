import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';

/// A dew chain: misting a plant while others are still glowing with dew
/// (`PlantSprite.dewBright`) links it to them. Each link is a step up: a bolt
/// of dew lightning strikes from the last plant misted to the new one and
/// bursts on it, then stays, crackling between them while both glow
/// ([DewLightning]), every bolt in the chain thicker, wilder and more
/// forked the longer it grows; the glow ripples back through every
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

/// The dew chain's lightning ([DewChain]): a bolt crackling between each
/// plant of the chain and the next (`TerrariumGame.dewChain`), whole
/// coarse pixels in the dew glow's blues, flashing cream as it strikes, re-forking
/// every [flickerEvery] seconds, over the ground ([Depth.guide]). A link
/// joining [strike]s: its bolt shoots from the last plant to the new one
/// over [strikeTime], flashes cream, and bursts on it in a ring and a
/// spray of sparks. The whole chain's bolts grow with it ([levelOf]): one
/// pixel wide at first, then edged, then forking, with a soft glow and
/// sparks spitting off them, then twin strands. Each fades with its ends'
/// glow and surges as the glow ripples back through it (their
/// `PlantSprite.chainFlareGlow`). None with Reduce Motion.
class DewLightning extends Component with HasGameReference<TerrariumGame> {
  DewLightning({required this.random}) : super(priority: Depth.guide + 1);

  /// Where its seeds and sparks come from.
  final math.Random random;

  /// Seconds between re-forkings of every bolt; a surging one twice as
  /// often.
  static const flickerEvery = 0.07;

  /// Seconds a struck bolt takes to reach the new plant, and how long it
  /// flashes once there.
  static const strikeTime = 0.14, flashFor = 0.22;

  /// How far a bolt's kinks stray from its straight line (art pixels): at
  /// level 2, and more each level after, up to [jagMost].
  static const jagBase = 4.0, jagStep = 1.2, jagMost = 10.0;

  /// About how long each of a bolt's straight stretches is (art pixels).
  static const kinkEvery = 7.0;

  /// The level a chain [length] long draws its bolts at (2 the first
  /// link, at most [levelMost]): from [edgedFrom] edged, from [forkFrom]
  /// forking with sparks, from [glowFrom] glowing, from [twinFrom] twin.
  static int levelOf(int length) => math.min(length, levelMost);
  static const levelMost = 8;
  static const edgedFrom = 3, forkFrom = 4, glowFrom = 5, twinFrom = 6;

  /// Forks a bolt grows at [level].
  static int forksAt(int level) => level < forkFrom ? 0 : level - forkFrom + 1;

  /// Where a bolt meets a plant: down its top a share of the way to its
  /// foot, in its leaves.
  static const meetShare = 0.3;

  /// The burst on the plant struck: how long its sparks last, how hard
  /// they fall, and its ring's reach and life.
  static const sparkLife = 0.7, gravity = 70.0;
  static const ringReach = 20.0, ringLife = 0.45;

  static final burstColors = [
    PlantSprite.dewColors.inner,
    Palette.cream3,
    PlantSprite.dewColors.middle,
    Palette.cream3,
  ];

  double _time = 0;

  /// When each link's bolt was struck (the pair, oldest end first), and
  /// its own seed, so its kinks are its own.
  final _struck = <(PlantSprite, PlantSprite), ({double at, int seed})>{};

  final _bursts = <_Burst>[];

  /// The links crackling now: each plant of the chain and the next.
  List<(PlantSprite, PlantSprite)> get links {
    final chain = game.dewChain;
    return [for (var i = 1; i < chain.length; i++) (chain[i - 1], chain[i])];
  }

  /// A bolt strikes from [from] to [to], [link] of the chain.
  void strike(PlantSprite from, PlantSprite to, {required int link}) {
    _struck[(from, to)] = (at: _time, seed: random.nextInt(1 << 20));
    final n = DewChain.sparks(link);
    _bursts.add(
      _Burst(
        at: _meet(to),
        start: _time + strikeTime,
        sparks: [
          for (var i = 0; i < n; i++)
            (
              way: 2 * math.pi * (i + random.nextDouble() * 0.6) / n,
              speed:
                  DewChain.sparkSpeed(link) *
                  (0.45 + 0.55 * random.nextDouble()),
              color: burstColors[i % burstColors.length],
            ),
        ],
      ),
    );
  }

  ui.Offset _meet(PlantSprite s) =>
      ui.Offset.lerp(game.topOf(s), s.foot, meetShare)!;

  @override
  void update(double dt) {
    _time += dt;
    final now = links.toSet();
    _struck.removeWhere((pair, _) => !now.contains(pair));
    _bursts.removeWhere(
      (b) => _time - b.start >= math.max(sparkLife, ringLife),
    );
  }

  static ui.Offset _snap(ui.Offset p) =>
      ui.Offset(TerrariumArt.snapCoarse(p.dx), TerrariumArt.snapCoarse(p.dy));

  /// A bolt's kinks from [from] to [to]: a jagged line straying up to
  /// [jag] either side, the middle most, the same for one [seed].
  static List<ui.Offset> kinksOf(
    ui.Offset from,
    ui.Offset to, {
    required double jag,
    required int seed,
  }) {
    final d = to - from;
    final length = d.distance;
    if (length < 1) return [from, to];
    final across = ui.Offset(-d.dy / length, d.dx / length);
    final r = math.Random(seed);
    final n = math.max(2, (length / kinkEvery).round());
    return [
      for (var i = 0; i <= n; i++)
        if (i == 0 || i == n)
          i == 0 ? from : to
        else
          from +
              d * ((i + (r.nextDouble() - 0.5) * 0.6) / n) +
              across *
                  (jag *
                      (r.nextDouble() * 2 - 1) *
                      math.sin(math.pi * i / n).clamp(0.35, 1.0)),
    ];
  }

  /// The coarse pixels along [line] (top-lefts), in order, none twice.
  static List<ui.Offset> pixelsAlong(List<ui.Offset> line) {
    const px = TerrariumArt.coarse * 1.0;
    final out = <ui.Offset>[];
    final seen = <ui.Offset>{};
    for (var i = 1; i < line.length; i++) {
      final a = _snap(line[i - 1]), b = _snap(line[i]);
      final steps = math
          .max(((b.dx - a.dx) / px).abs(), ((b.dy - a.dy) / px).abs())
          .round();
      for (var k = 0; k <= steps; k++) {
        final p = _snap(
          ui.Offset.lerp(a, b, steps == 0 ? 0 : k / steps)! +
              const ui.Offset(px / 2, px / 2),
        );
        if (seen.add(p)) out.add(p);
      }
    }
    return out;
  }

  /// A whole bolt from [from] to [to] at [level] (see [levelOf]), the
  /// share [reach] of it drawn so far: each coarse pixel, its color and
  /// how opaque. [surge] (0 to 1) thickens and brightens it a level's
  /// worth; [flash] turns it all cream.
  static List<(ui.Offset, ui.Color, double)> boltPixels(
    ui.Offset from,
    ui.Offset to, {
    required int level,
    required int seed,
    double reach = 1,
    double surge = 0,
    bool flash = false,
  }) {
    const px = TerrariumArt.coarse * 1.0;
    final lv = level + (surge > 0.4 ? 1 : 0);
    final jag = math.min(jagMost, jagBase + jagStep * (lv - 2));
    final dew = PlantSprite.dewColors;
    final out = <(ui.Offset, ui.Color, double)>[];
    final r = math.Random(seed * 31 + 7);

    void strand(List<ui.Offset> line, {required double alpha}) {
      final all = pixelsAlong(line);
      final shown = all.take((all.length * reach).ceil()).toList();
      final d = line.last - line.first;
      // Edges go across its way: beside it if it runs up and down.
      final side = d.dx.abs() >= d.dy.abs()
          ? const ui.Offset(0, px)
          : const ui.Offset(px, 0);
      for (final p in shown) {
        if (lv >= edgedFrom) {
          out
            ..add((p - side, flash ? Palette.cream3 : dew.middle, alpha * 0.85))
            ..add((
              p + side,
              flash ? Palette.cream3 : dew.middle,
              alpha * 0.85,
            ));
        }
        out.add((p, flash ? Palette.cream3 : dew.inner, alpha));
      }
      // The tip, while it strikes, a bright cross.
      if (reach < 1 && shown.isNotEmpty) {
        final tip = shown.last;
        for (final o in const [
          ui.Offset(px, 0),
          ui.Offset(-px, 0),
          ui.Offset(0, px),
          ui.Offset(0, -px),
        ]) {
          out.add((tip + o, Palette.cream3, 0.9));
        }
      }
    }

    final main = kinksOf(from, to, jag: jag, seed: seed);
    strand(main, alpha: 1);
    if (lv >= twinFrom) {
      strand(kinksOf(from, to, jag: jag * 1.4, seed: seed + 101), alpha: 0.8);
    }
    // Forks off its kinks, reaching out and dying away.
    for (var f = 0; f < forksAt(lv); f++) {
      final k = 1 + r.nextInt(math.max(1, main.length - 2));
      if (k / main.length > reach) continue;
      final at = main[k];
      final way = (main[math.min(k + 1, main.length - 1)] - main[k - 1]);
      final turn = (r.nextBool() ? 1 : -1) * (0.5 + r.nextDouble() * 0.6);
      final c = math.cos(turn), s = math.sin(turn);
      final dir = ui.Offset(way.dx * c - way.dy * s, way.dx * s + way.dy * c);
      final length = 6 + r.nextDouble() * (4 + 2.0 * lv);
      final end = at + dir / math.max(dir.distance, 0.01) * length;
      final fork = pixelsAlong(kinksOf(at, end, jag: 2.5, seed: seed + f + 7));
      for (var i = 1; i < fork.length; i++) {
        out.add((fork[i], dew.inner, 1 - 0.7 * i / fork.length));
      }
    }
    // Sparks spitting off it.
    if (lv >= forkFrom && reach >= 1) {
      for (var i = 0; i < lv - forkFrom + 2; i++) {
        final along = ui.Offset.lerp(from, to, r.nextDouble())!;
        out.add((
          _snap(
            along +
                ui.Offset(
                  (r.nextDouble() - 0.5) * 4 * jag,
                  (r.nextDouble() - 0.5) * 4 * jag,
                ),
          ),
          i.isEven ? Palette.cream3 : dew.inner,
          0.5 + 0.5 * r.nextDouble(),
        ));
      }
    }
    return out;
  }

  /// Every coarse pixel drawn now, bolts and bursts: its top-left, color
  /// and how opaque; and each bolt's kinks, for its glow.
  ({
    List<(ui.Offset, ui.Color, double)> pixels,
    List<(List<ui.Offset>, double)> glows,
  })
  get drawnNow {
    final pixels = <(ui.Offset, ui.Color, double)>[];
    final glows = <(List<ui.Offset>, double)>[];
    final all = links;
    final level = levelOf(all.length + 1);
    for (final (a, b) in all) {
      final struck = _struck[(a, b)] ??= (
        at: _time - strikeTime - flashFor,
        seed: random.nextInt(1 << 20),
      );
      final since = _time - struck.at;
      final strength = math
          .min(a.dewGlow - a.chainFlareGlow, b.dewGlow - b.chainFlareGlow)
          .clamp(0.0, 1.0);
      final surge =
          math.max(a.chainFlareGlow, b.chainFlareGlow) / DewChain.flareHigh;
      final alpha = math.min(1.0, strength / PlantSprite.dewLow) + 0.3 * surge;
      if (alpha <= 0.02) continue;
      final tick = (_time / (flickerEvery / (surge > 0.2 ? 2 : 1))).floor();
      final from = _meet(a), to = _meet(b);
      final reach = (since / strikeTime).clamp(0.0, 1.0);
      final flash = since >= strikeTime && since < strikeTime + flashFor;
      final seed = struck.seed + tick * 977;
      for (final (p, c, o) in boltPixels(
        from,
        to,
        level: level,
        seed: seed,
        reach: reach,
        surge: surge,
        flash: flash,
      )) {
        pixels.add((p, c, (o * alpha).clamp(0.0, 1.0)));
      }
      if (level >= glowFrom || flash || surge > 0.2) {
        final jag = math.min(jagMost, jagBase + jagStep * (level - 2));
        glows.add((
          kinksOf(from, to, jag: jag, seed: seed),
          (alpha * (flash ? 1 : 0.6 + 0.4 * surge)).clamp(0.0, 1.0),
        ));
      }
    }
    for (final b in _bursts) {
      final since = _time - b.start;
      if (since < 0) continue;
      if (since < ringLife) {
        final k = since / ringLife;
        final r = 4 + (ringReach - 4) * (1 - (1 - k) * (1 - k));
        final n = (2 * math.pi * r / (TerrariumArt.coarse * 1.5)).ceil();
        final seen = <ui.Offset>{};
        for (var i = 0; i < n; i++) {
          final a = 2 * math.pi * i / n;
          final p = _snap(
            b.at.translate(math.cos(a) * r, math.sin(a) * r * 0.6),
          );
          if (seen.add(p)) {
            pixels.add((p, PlantSprite.dewColors.inner, (1 - k) * 0.9));
          }
        }
      }
      if (since < sparkLife) {
        final fade = 1 - since / sparkLife;
        for (final s in b.sparks) {
          final at = b.at.translate(
            math.cos(s.way) * s.speed * since,
            math.sin(s.way) * s.speed * since + gravity * since * since / 2,
          );
          pixels.add((_snap(at), s.color, fade));
        }
      }
    }
    return (pixels: pixels, glows: glows);
  }

  /// The soft glow behind a bolt: wider the longer the chain (soft light,
  /// so smooth).
  static double glowWidth(int level) => 3.0 + 1.5 * (level - glowFrom + 1);

  final _paint = ui.Paint();
  final _glowPaint = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeJoin = ui.StrokeJoin.round
    ..strokeCap = ui.StrokeCap.round
    ..blendMode = ui.BlendMode.screen
    ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3);

  @override
  void render(ui.Canvas canvas) {
    if (game.reduceMotion) return;
    const px = TerrariumArt.coarse * 1.0;
    final (:pixels, :glows) = drawnNow;
    if (glows.isNotEmpty) {
      final level = levelOf(links.length + 1);
      _glowPaint.strokeWidth = glowWidth(math.max(level, glowFrom));
      for (final (line, alpha) in glows) {
        _glowPaint.color = PlantSprite.dewColors.middle.withValues(
          alpha: 0.45 * alpha,
        );
        final path = ui.Path()..moveTo(line.first.dx, line.first.dy);
        for (final p in line.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, _glowPaint);
      }
    }
    for (final (p, color, alpha) in pixels) {
      _paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawRect(p & const ui.Size(px, px), _paint);
    }
  }
}

class _Burst {
  _Burst({required this.at, required this.start, required this.sparks});

  final ui.Offset at;
  final double start;
  final List<({double way, double speed, ui.Color color})> sparks;
}
