import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/egg_warmth.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'nectar_treat.dart';
import 'press_hint.dart';
import 'terrarium_game.dart';
import 'warm_tones.dart';

/// The ring of warmth round an egg being warmed ([EggWarmth]): a smooth
/// band [thickness] fine pixels wide ([RingPixels]), outlined in ink
/// inside and out by one unbroken line so it reads on the moss, filling
/// clockwise from the top. Its empty track is a soft peach
/// ([WarmTones.track], its inner row a step deeper); what's filled starts
/// amber and deepens with it through orange to a warm coral-red
/// ([fillStep], [WarmTones.heat]), its inner row a step deeper so it
/// reads as a rounded band and its leading edge a step hotter. Each
/// heartbeat ([EggWarmth.pulse]) warms it a step, barely at first and more
/// as it fills: near full it swells a pixel with a soft halo round it
/// ([haloAlpha]). Full, it holds red with its halo
/// ([EggWarmth.peaking]), then the warming lands: warmth rushes out in two
/// rings cooling to gold ([burstFor]) and hearts float up off the egg
/// ([hearts]), while the ring itself cools to gold and fades
/// ([WarmTones.afterglow]). Above it a round pip per warming ([pip],
/// [EggWarmth.warmingsToHatch]: done gold, the one being warmed glowing
/// its heat, the rest faint). All of it but the hearts is on fine pixels.
///
/// While the egg wants warming and isn't held ([hinting]) the ring shows
/// as a faint hint of itself: its empty track alone, breathing softly, so
/// it's plain what a finger on the egg will fill; on an egg's first
/// warming a finger ([PressHint]) presses on the egg over it, the track
/// brightening as it presses. That replaces a bubble over the egg.
///
/// It shows while the egg is held, its ring is still easing back, or it's
/// glowing cozy after a warming; over everything on the ground
/// ([Depth.guide]) so a plant in front never hides it. With Reduce Motion
/// it fills and deepens as ever, but doesn't pulse, swell, burst or blink.
class WarmRing extends PositionComponent with HasGameReference<TerrariumGame> {
  WarmRing({required this.critter}) : super(priority: Depth.guide);

  final CritterSprite critter;

  /// Its outer half width and height round the egg's middle, in art
  /// pixels, how far up from the egg's foot its middle is, and how wide its
  /// band is.
  static const radius = (19, 21), rise = 14.0, thickness = 3;

  /// The floating hearts' pixels: coarse, as [NectarTreat] draws them.
  static const double px = TerrariumArt.coarse * 1.0;

  /// How strong a heartbeat must be ([EggWarmth.beatStrength]) before it
  /// swells the ring a pixel, rather than only warming it a step.
  static const swellFrom = 0.55;

  /// The halo round the ring's outline: its most on a beat (times the
  /// beat's strength), and while it holds full.
  static const haloAlpha = 0.5, peakHalo = 0.55;

  /// A warming's burst: how long each ring rushes out, how far (whole
  /// pixels), and when the second, softer one follows.
  static const burstFor = 0.7, burstReach = 16, echoAfter = 0.14;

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

  /// How far above the ring's top its pips sit, and the gap between their
  /// middles, in art pixels.
  static const pipsAbove = 4, pipGap = 8;

  /// A pip, a row a string: `o` its outline, `c` its color.
  static const pip = ['.ooo.', 'occco', 'occco', 'occco', '.ooo.'];

  /// The [WarmTones.heat] step what's filled shows at [heat] (0 to 1):
  /// amber from the start, so it stands out from the peach track, deepening
  /// to coral-red; [lift] steps hotter.
  static int fillStep(double heat, {int lift = 0}) =>
      (2 + (heat.clamp(0.0, 1.0) * 3).round() + lift).clamp(
        0,
        WarmTones.heat.length - 1,
      );

  static const edge = Palette.ink0, done = Palette.glow3;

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

  /// Whether it shows as a hint now: the egg wants warming and the ring
  /// itself isn't showing.
  bool get hinting =>
      critter.isMounted && !showing && game.wantsWarming(critter);

  /// Whether the [PressHint] finger shows with the hint.
  bool get pressing => hinting && game.showsPressHint(critter);

  /// How far above the egg's foot the top of its shell is, where the
  /// finger's tip presses, in art pixels.
  static const shellTop = 26.0;

  double _time = 0, _hintTime = 0;

  @override
  void update(double dt) {
    _time += dt;
    // The finger starts each hint hovering, at the top of its cycle.
    _hintTime = hinting ? _hintTime + dt : 0;
  }

  ui.Offset get _middle => ui.Offset(
    critter.at.dx.roundToDouble(),
    (critter.at.dy - rise).roundToDouble(),
  );

  @override
  void render(ui.Canvas canvas) {
    final w = critter.egg?.warmth;
    if (w == null || !critter.isMounted) return;
    final calm = game.reduceMotion;
    final mid = _middle;
    final burst = w.sinceWarmed;
    if (!calm && burst != null) _renderBurst(canvas, mid, burst);
    if (hinting) {
      _renderHint(canvas, mid, calm);
      return;
    }
    if (!showing) return;
    final full = w.peaking || w.cozy;
    final fill = full ? 1.0 : w.fill;
    final pulse = calm ? 0.0 : w.pulse;
    final strength = w.beatStrength;
    final grow = pulse > 0.3 && strength >= swellFrom ? 1 : 0;
    final ring = RingPixels.of(radius.$1 + grow, radius.$2 + grow, thickness);
    // Cooling after a warming, the ring fades out as it goes gold.
    final cooled = w.cooled;
    final fade = cooled < 0.4 ? 1.0 : 1 - (cooled - 0.4) / 0.6;
    final paint = ui.Paint()..isAntiAlias = false;
    // A soft halo round it on a strong beat, and while it holds full.
    final halo = w.peaking ? peakHalo : haloAlpha * pulse * strength * fade;
    if (halo > 0.02) {
      paint.color = WarmTones.of(w).withValues(alpha: halo);
      final round = RingPixels.of(
        radius.$1 + grow + 3,
        radius.$2 + grow + 3,
        2,
      );
      for (final b in round.band) {
        canvas.drawRect(_pixel(mid + b.at), paint);
      }
    }
    paint.color = edge.withValues(alpha: (0.6 + 0.4 * w.heat) * fade);
    for (final e in ring.edge) {
      canvas.drawRect(_pixel(mid + e), paint);
    }
    final lift = pulse > 0.4 ? 1 : 0;
    final step = fillStep(w.heat, lift: lift);
    final head = w.filling ? fillStep(w.heat, lift: lift + 1) : step;
    final inner = thickness - 1;
    for (final b in ring.band) {
      final ui.Color color;
      if (b.along >= fill) {
        color = b.row == inner ? WarmTones.heat[1] : WarmTones.track;
      } else if (cooled > 0) {
        color = WarmTones.coolingAt(cooled);
      } else {
        final lead = fill - b.along < leadShare ? head : step;
        color =
            WarmTones.heat[math.min(
              lead + (b.row == inner ? 1 : 0),
              WarmTones.heat.length - 1,
            )];
      }
      paint.color = color.withValues(alpha: fade);
      canvas.drawRect(_pixel(mid + b.at), paint);
    }
    _renderPips(canvas, mid, w, paint);
  }

  /// How much of the way round its leading edge is, drawn a step hotter.
  static const leadShare = 0.025;

  void _renderHint(ui.Canvas canvas, ui.Offset mid, bool calm) {
    final finger = pressing;
    final press = finger ? PressHint.pressAt(_hintTime, calm: calm) : 0.0;
    final alpha = PressHint.trackAlpha(_hintTime, press, calm: calm);
    final ring = RingPixels.of(radius.$1, radius.$2, thickness);
    final paint = ui.Paint()..isAntiAlias = false;
    paint.color = edge.withValues(alpha: alpha * 0.5);
    for (final e in ring.edge) {
      canvas.drawRect(_pixel(mid + e), paint);
    }
    final inner = thickness - 1;
    for (final b in ring.band) {
      paint.color = (b.row == inner ? WarmTones.heat[1] : WarmTones.track)
          .withValues(alpha: alpha);
      canvas.drawRect(_pixel(mid + b.at), paint);
    }
    if (finger) {
      final shell = ui.Offset(critter.at.dx, critter.at.dy - shellTop);
      PressHint.render(canvas, shell, press);
    }
  }

  ui.Rect _cell(ui.Offset at) => ui.Rect.fromLTWH(at.dx, at.dy, px, px);

  ui.Rect _pixel(ui.Offset at) => ui.Rect.fromLTWH(at.dx, at.dy, 1, 1);

  void _renderPips(ui.Canvas canvas, ui.Offset mid, EggWarmth w, ui.Paint p) {
    const n = EggWarmth.warmingsToHatch;
    final size = pip.length;
    final top = -radius.$2 - pipsAbove - size;
    final left = -((n - 1) * pipGap) ~/ 2 - size ~/ 2;
    // The pip being warmed breathes softly a step hotter and back, not a
    // blink.
    final breath = !game.reduceMotion && math.sin(_time * math.pi * 2 / 1.2) > 0
        ? 1
        : 0;
    for (var i = 0; i < n; i++) {
      final at = mid + ui.Offset((left + i * pipGap) * 1.0, top * 1.0);
      final warming = i == w.done && (w.filling || w.peaking);
      final faint = i >= w.done && !warming;
      final fill = i < w.done
          ? done
          : warming
          ? WarmTones.heat[fillStep(w.heat, lift: w.peaking ? 0 : breath)]
          : WarmTones.track;
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final ch = pip[y][x];
          if (ch == '.') continue;
          p.color = ch == 'o' ? edge.withValues(alpha: faint ? 0.6 : 1) : fill;
          canvas.drawRect(_pixel(at + ui.Offset(x * 1.0, y * 1.0)), p);
        }
      }
    }
  }

  void _renderBurst(ui.Canvas canvas, ui.Offset mid, double t) {
    final p = ui.Paint()..isAntiAlias = false;
    // Two rings of warmth rushing out, easing as they go, cooling from
    // coral-red to gold and fading; the second softer, just behind.
    for (final (after, reach, strength) in [
      (0.0, burstReach * 1.0, 1.0),
      (echoAfter, burstReach * 0.75, 0.55),
    ]) {
      final k = (t - after) / burstFor;
      if (k < 0 || k >= 1) continue;
      final out = (reach * (1 - (1 - k) * (1 - k))).round();
      final a = strength * (1 - k) * (1 - k * 0.5);
      p.color = WarmTones.coolingAt(k * 1.2).withValues(alpha: a);
      final ring = RingPixels.of(radius.$1 + out, radius.$2 + out, 2);
      for (final b in ring.band) {
        canvas.drawRect(_pixel(mid + b.at), p);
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
      final y = TerrariumArt.snapCoarse(-radius.$2 * 0.6 - rise);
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

/// A pixel of a [RingPixels] band: where it is from the ring's middle, how
/// far round it is clockwise from the top ([along], 0 to 1) and its row
/// across the band ([row]: 0 its outside, up to its thickness less one).
typedef RingPixel = ({ui.Offset at, double along, int row});

/// A ring drawn as a pixel artist would, on whole fine pixels: an
/// elliptical [band] (outer half sizes `rx` and `ry`, `thickness` wide),
/// in order clockwise from the top, and its [edge], the pixels just
/// outside it either side: one unbroken line round its outside and one
/// round its inside, with nothing drawn between its pixels.
class RingPixels {
  RingPixels._(this.band, this.edge);

  final List<RingPixel> band;
  final List<ui.Offset> edge;

  static final _cache = <(int, int, int), RingPixels>{};

  static RingPixels of(int rx, int ry, int thickness) =>
      _cache.putIfAbsent((rx, ry, thickness), () {
        final band = <RingPixel>[];
        final inBand = <(int, int)>{};
        final ix = rx - thickness, iy = ry - thickness;
        for (var y = -ry - 1; y <= ry; y++) {
          for (var x = -rx - 1; x <= rx; x++) {
            final cx = x + 0.5, cy = y + 0.5;
            final d = math.sqrt((cx / rx) * (cx / rx) + (cy / ry) * (cy / ry));
            if (d > 1) continue;
            if (ix > 0 &&
                iy > 0 &&
                (cx / ix) * (cx / ix) + (cy / iy) * (cy / iy) <= 1) {
              continue;
            }
            final along = (math.atan2(cx, -cy) / (2 * math.pi)) % 1;
            final row = math.min(
              thickness - 1,
              ((1 - d) * math.min(rx, ry)).floor(),
            );
            band.add((at: ui.Offset(x * 1.0, y * 1.0), along: along, row: row));
            inBand.add((x, y));
          }
        }
        band.sort((a, b) => a.along.compareTo(b.along));
        final edge = <(int, int)>{};
        for (final (x, y) in inBand) {
          for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            final n = (x + dx, y + dy);
            if (!inBand.contains(n)) edge.add(n);
          }
        }
        return RingPixels._(band, [
          for (final (x, y) in edge) ui.Offset(x * 1.0, y * 1.0),
        ]);
      });
}
