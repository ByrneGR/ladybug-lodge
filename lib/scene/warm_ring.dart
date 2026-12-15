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

/// The ring of warmth round an egg being warmed ([EggWarmth]): an unbroken
/// band of coarse pixels ([cellsFor]) with a fine-pixel ink edge so it
/// reads on the moss, pale where it's empty and gold where it's filled,
/// clockwise from the top, a cream spark at the leading edge. On each
/// heartbeat it swells a coarse pixel and flashes ([swellFor]); above it a
/// pip per warming ([EggWarmth.warmingsToHatch]: done gold, the one being
/// warmed blinking, the rest pale). A warming bursts: a cream ring rushes
/// out and fades ([burstFor]) and hearts float up off the egg ([hearts]).
///
/// It shows while the egg is held, its ring is still easing back, or it's
/// glowing cozy after a warming; over everything on the ground
/// ([Depth.guide]) so a plant in front never hides it. With Reduce Motion
/// it fills as ever, but doesn't swell, burst or blink.
class WarmRing extends PositionComponent with HasGameReference<TerrariumGame> {
  WarmRing({required this.critter}) : super(priority: Depth.guide);

  final CritterSprite critter;

  /// Its half width and height round the egg's middle, in art pixels, and
  /// how far up from the egg's foot its middle is.
  static const radius = ui.Offset(18, 20), rise = 14.0;

  static const double px = TerrariumArt.coarse * 1.0;

  /// How long a heartbeat's swell and flash last, in seconds.
  static const swellFor = 0.14;

  /// A warming's burst: how long the ring rushes out, and how far.
  static const burstFor = 0.6, burstReach = 14.0;

  /// The hearts floating up off a warming: each one's start (seconds after
  /// it lands) and how far across from the egg's middle it rises.
  static const hearts = [(0.0, -9.0), (0.12, 1.0), (0.24, 10.0)];
  static const heartLife = 0.8, heartRise = 18.0;

  /// How far above the ring's top its pips sit, and the gap between them.
  static const pipsAbove = 4.0, pipGap = 6.0;

  static const track = Palette.cream1,
      lit = Palette.glow3,
      flash = Palette.cream2,
      spark = Palette.cream3,
      edge = Palette.ink0;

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
    final beat = !calm && w.sinceBeat < swellFor;
    final grow = beat ? px : 0.0;
    final cells = cellsFor(radius.dx + grow, radius.dy + grow);
    final fill = w.cozy ? 1.0 : w.fill;
    final on = (fill * cells.length).floor();
    final paint = ui.Paint()..isAntiAlias = false;
    // The ink edge first, a fine pixel round every cell, so the colors
    // drawn over it leave it only on the outside.
    paint.color = edge;
    for (final c in cells) {
      canvas.drawRect(_cell(mid + c).inflate(1), paint);
    }
    for (final (i, c) in cells.indexed) {
      paint.color = i >= on
          ? track
          : (i == on - 1 && fill < 1)
          ? spark
          : (beat || w.cozy && !calm && _blink(4))
          ? flash
          : lit;
      canvas.drawRect(_cell(mid + c), paint);
    }
    _renderPips(canvas, mid, w, paint);
  }

  ui.Rect _cell(ui.Offset at) => ui.Rect.fromLTWH(at.dx, at.dy, px, px);

  bool _blink(double perSecond) => (_time * perSecond).floor().isEven;

  void _renderPips(ui.Canvas canvas, ui.Offset mid, EggWarmth w, ui.Paint p) {
    const n = EggWarmth.warmingsToHatch;
    final y = TerrariumArt.snapCoarse(-radius.dy - pipsAbove - px);
    final left = -(n - 1) * pipGap / 2;
    for (var i = 0; i < n; i++) {
      final at = mid + ui.Offset(TerrariumArt.snapCoarse(left + i * pipGap), y);
      p.color = edge;
      canvas.drawRect(_cell(at).inflate(1), p);
      final warming = i == w.done && w.filling;
      p.color = i < w.done
          ? lit
          : warming
          ? (game.reduceMotion || _blink(3) ? Palette.glow1 : spark)
          : track;
      canvas.drawRect(_cell(at), p);
    }
  }

  void _renderBurst(ui.Canvas canvas, ui.Offset mid, double t) {
    final p = ui.Paint()..isAntiAlias = false;
    if (t < burstFor) {
      final k = t / burstFor;
      final out = TerrariumArt.snapCoarse(burstReach * (1 - (1 - k) * (1 - k)));
      p.color = spark.withValues(alpha: 1 - k);
      for (final c in cellsFor(radius.dx + out, radius.dy + out)) {
        canvas.drawRect(_cell(mid + c), p);
      }
    }
    final heart = NectarTreat.heartPixels;
    for (final (start, across) in hearts) {
      final age = t - start;
      if (age < 0 || age > heartLife) continue;
      final k = age / heartLife;
      final x = TerrariumArt.snapCoarse(across - heart.first.length * px / 2);
      final y = TerrariumArt.snapCoarse(-radius.dy * 0.6 - heartRise * k);
      final top = mid + ui.Offset(x, y);
      final fade = k < 0.7 ? 1.0 : 1 - (k - 0.7) / 0.3;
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
