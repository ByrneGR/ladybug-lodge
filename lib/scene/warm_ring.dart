import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/egg_warmth.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'nectar_treat.dart';
import 'terrarium_game.dart';
import 'warm_tones.dart';

/// The ring of warmth round an egg being warmed ([EggWarmth]): an unbroken
/// band of coarse pixels ([cellsFor]) with a fine-pixel ink edge so it
/// reads on the moss, clockwise from the top. It starts as a faint, soft
/// peach ([WarmTones.track]); what's filled deepens with it through amber
/// and orange to a warm coral-red ([WarmTones.heat]), its leading cell a
/// step hotter. Each heartbeat ([EggWarmth.pulse]) warms it a step, barely
/// at first and more as it fills: near full it swells a coarse pixel with
/// a soft halo round it ([haloAlpha]). Full, it holds red with its halo
/// ([EggWarmth.peaking]), then the warming lands: warmth rushes out in two
/// rings cooling to gold ([burstFor]) and hearts float up off the egg
/// ([hearts]), while the ring itself cools to gold and fades
/// ([WarmTones.afterglow]). Above it a pip per warming
/// ([EggWarmth.warmingsToHatch]: done gold, the one being warmed glowing
/// its heat, the rest faint).
///
/// It shows while the egg is held, its ring is still easing back, or it's
/// glowing cozy after a warming; over everything on the ground
/// ([Depth.guide]) so a plant in front never hides it. With Reduce Motion
/// it fills and deepens as ever, but doesn't pulse, swell, burst or blink.
class WarmRing extends PositionComponent with HasGameReference<TerrariumGame> {
  WarmRing({required this.critter}) : super(priority: Depth.guide);

  final CritterSprite critter;

  /// Its half width and height round the egg's middle, in art pixels, and
  /// how far up from the egg's foot its middle is.
  static const radius = ui.Offset(18, 20), rise = 14.0;

  static const double px = TerrariumArt.coarse * 1.0;

  /// How strong a heartbeat must be ([EggWarmth.beatStrength]) before it
  /// swells the ring a coarse pixel, rather than only warming it a step.
  static const swellFrom = 0.55;

  /// The halo a coarse pixel round the ring: its most on a beat (times the
  /// beat's strength), and while it holds full.
  static const haloAlpha = 0.5, peakHalo = 0.55;

  /// A warming's burst: how long each ring rushes out, how far, and when
  /// the second, softer one follows.
  static const burstFor = 0.7, burstReach = 16.0, echoAfter = 0.14;

  /// The hearts floating up off a warming: each one's start (seconds after
  /// it lands) and how far across from the egg's middle it rises.
  static const hearts = [
    (0.04, -2.0),
    (0.16, -12.0),
    (0.26, 10.0),
    (0.4, -6.0),
    (0.52, 4.0),
  ];
  static const heartLife = 1.1, heartRise = 22.0;

  /// How far above the ring's top its pips sit, and the gap between them.
  static const pipsAbove = 4.0, pipGap = 6.0;

  static const edge = Palette.ink0, done = Palette.glow3;

  static final _cells = <(double, double), List<ui.Offset>>{};

  /// The ring's cells for half sizes [rx] and [ry], as top-left offsets
  /// from its (snapped) middle on the coarse grid, in order clockwise from
  /// the top: unbroken (each touches the last, sideways or corner to
  /// corner), each once, and a clean line a pixel thick, as a pixel artist
  /// draws one: no corner doubled up where it steps diagonally.
  static List<ui.Offset> cellsFor(double rx, double ry) =>
      _cells.putIfAbsent((rx, ry), () {
        final cells = <ui.Offset>[];
        final seen = <ui.Offset>{};
        const steps = 720;
        for (var i = 0; i < steps; i++) {
          final a = -math.pi / 2 + 2 * math.pi * i / steps;
          final c = ui.Offset(
            TerrariumArt.snapCoarse(rx * math.cos(a)),
            TerrariumArt.snapCoarse(ry * math.sin(a)),
          );
          if (seen.add(c)) cells.add(c);
        }
        // Drop each cell that makes an L with its neighbors (a step across,
        // then one up or down): the two either side already touch corner
        // to corner.
        for (var i = 0; i < cells.length && cells.length > 8;) {
          final a = cells[(i - 1 + cells.length) % cells.length];
          final b = cells[i], c = cells[(i + 1) % cells.length];
          final ab = b - a, bc = c - b;
          final elbow =
              (ab.dx == 0) != (bc.dx == 0) && (ab.dy == 0) != (bc.dy == 0);
          final touch =
              (c - a).dx.abs() <= TerrariumArt.coarse &&
              (c - a).dy.abs() <= TerrariumArt.coarse;
          if (elbow && touch && !(b.dx == 0 || b.dy == 0)) {
            cells.removeAt(i);
          } else {
            i++;
          }
        }
        return cells;
      });

  EggWarmth? get _warmth {
    final egg = critter.egg;
    if (egg == null || egg.hatching) return null;
    return egg.warmth;
  }

  /// Whether the ring shows now.
  bool get showing {
    final w = _warmth;
    if (w == null || !critter.isMounted) return false;
    return w.holding || w.fill > 0 || w.cozy;
  }

  double _time = 0;

  @override
  void update(double dt) => _time += dt;

  ui.Offset get _middle => ui.Offset(
    TerrariumArt.snapCoarse(critter.at.dx),
    TerrariumArt.snapCoarse(critter.at.dy - rise),
  );

  @override
  void render(ui.Canvas canvas) {
    final w = critter.egg?.warmth;
    if (w == null || !critter.isMounted) return;
    final calm = game.reduceMotion;
    final mid = _middle;
    final burst = w.sinceWarmed;
    if (!calm && burst != null) _renderBurst(canvas, mid, burst);
    if (!showing) return;
    final full = w.peaking || w.cozy;
    final fill = full ? 1.0 : w.fill;
    final pulse = calm ? 0.0 : w.pulse;
    final strength = w.beatStrength;
    final grow = pulse > 0.3 && strength >= swellFrom ? px : 0.0;
    final cells = cellsFor(radius.dx + grow, radius.dy + grow);
    final on = (fill * cells.length).floor();
    // Cooling after a warming, the ring fades out as it goes gold.
    final cooled = w.cooled;
    final fade = cooled < 0.4 ? 1.0 : 1 - (cooled - 0.4) / 0.6;
    final paint = ui.Paint()..isAntiAlias = false;
    // A soft halo round it on a strong beat, and while it holds full.
    final halo = w.peaking ? peakHalo : haloAlpha * pulse * strength * fade;
    if (halo > 0.02) {
      paint.color = WarmTones.of(w).withValues(alpha: halo);
      for (final c in cellsFor(radius.dx + grow + px, radius.dy + grow + px)) {
        canvas.drawRect(_cell(mid + c), paint);
      }
    }
    // The ink edge first, a fine pixel round every cell, so the colors
    // drawn over it leave it only on the outside; faint while it is.
    paint.color = edge.withValues(alpha: (0.3 + 0.7 * w.heat) * fade);
    for (final c in cells) {
      canvas.drawRect(_cell(mid + c).inflate(1), paint);
    }
    final lift = pulse > 0.4 ? 1 : 0;
    final lit = cooled > 0
        ? WarmTones.coolingAt(cooled)
        : WarmTones.heatAt(w.heat, lift: lift);
    final lead = WarmTones.heatAt(w.heat, lift: 1);
    final track = WarmTones.track.withValues(
      alpha: (0.85 + 0.15 * w.heat) * fade,
    );
    for (final (i, c) in cells.indexed) {
      paint.color = i >= on
          ? track
          : (i == on - 1 && w.filling)
          ? lead.withValues(alpha: fade)
          : lit.withValues(alpha: fade);
      canvas.drawRect(_cell(mid + c), paint);
    }
    _renderPips(canvas, mid, w, paint);
  }

  ui.Rect _cell(ui.Offset at) => ui.Rect.fromLTWH(at.dx, at.dy, px, px);

  void _renderPips(ui.Canvas canvas, ui.Offset mid, EggWarmth w, ui.Paint p) {
    const n = EggWarmth.warmingsToHatch;
    final y = TerrariumArt.snapCoarse(-radius.dy - pipsAbove - px);
    final left = -(n - 1) * pipGap / 2;
    // The pip being warmed breathes softly a step hotter and back, not a
    // blink.
    final breath = !game.reduceMotion && math.sin(_time * math.pi * 2 / 1.2) > 0
        ? 1
        : 0;
    for (var i = 0; i < n; i++) {
      final at = mid + ui.Offset(TerrariumArt.snapCoarse(left + i * pipGap), y);
      final warming = i == w.done && (w.filling || w.peaking);
      final faint = i >= w.done && !warming;
      p.color = edge.withValues(alpha: faint ? 0.6 : 1);
      canvas.drawRect(_cell(at).inflate(1), p);
      p.color = i < w.done
          ? done
          : warming
          ? WarmTones.heatAt(
              math.max(w.heat, 0.4),
              lift: w.peaking ? 0 : breath,
            )
          : WarmTones.track;
      canvas.drawRect(_cell(at), p);
    }
  }

  void _renderBurst(ui.Canvas canvas, ui.Offset mid, double t) {
    final p = ui.Paint()..isAntiAlias = false;
    // Two rings of warmth rushing out, easing as they go, cooling from
    // coral-red to gold and fading; the second softer, just behind.
    for (final (after, reach, strength) in [
      (0.0, burstReach, 1.0),
      (echoAfter, burstReach * 0.75, 0.55),
    ]) {
      final k = (t - after) / burstFor;
      if (k < 0 || k >= 1) continue;
      final out = TerrariumArt.snapCoarse(reach * (1 - (1 - k) * (1 - k)));
      final a = strength * (1 - k) * (1 - k * 0.5);
      p.color = WarmTones.coolingAt(k * 1.2).withValues(alpha: a);
      for (final c in cellsFor(radius.dx + out, radius.dy + out)) {
        canvas.drawRect(_cell(mid + c), p);
      }
    }
    final heart = NectarTreat.heartPixels;
    for (final (i, (start, across)) in hearts.indexed) {
      final age = t - start;
      if (age < 0 || age > heartLife) continue;
      final k = age / heartLife;
      // Each drifts up, slowing, and sways a coarse pixel side to side.
      final sway = math.sin(age * 5 + i * 1.7) * px;
      final x = TerrariumArt.snapCoarse(
        across + sway - heart.first.length * px / 2,
      );
      final rise = heartRise * (1 - (1 - k) * (1 - k));
      final y = TerrariumArt.snapCoarse(-radius.dy * 0.6 - rise);
      final top = mid + ui.Offset(x, y);
      final fade = k < 0.12
          ? k / 0.12
          : (k < 0.65 ? 1.0 : 1 - (k - 0.65) / 0.35);
      for (var r = 0; r < heart.length; r++) {
        for (var c = 0; c < heart[r].length; c++) {
          final color = NectarTreat.colors[heart[r][c]];
          if (color == null) continue;
          p.color = color.withValues(alpha: fade);
          canvas.drawRect(_cell(top + ui.Offset(c * px, r * px)), p);
        }
      }
    }
  }
}
