import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/debris.dart';
import '../world/litter.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The shooting line for the balloon (`Litter.shootLine`), like a darts
/// throw line: the litter piled behind the front wall can't be flung, so
/// while it lies there ([showing]) a dashed cream and gold line glows
/// across the moss just in front of the wall, and a trail of chevrons
/// lights up in a wave from the pile toward it, pointing the way to pull.
/// Pulled over it, the line flashes and is gone ([crossed]), and the pile
/// turns gold. On whole coarse pixels, over the ground band, under the
/// light. With Reduce Motion there's no line (no balloon comes), and if
/// shown it holds still.
class ShootingLine extends Component with HasGameReference<TerrariumGame> {
  ShootingLine() : super(priority: Depth.guide - 3);

  /// Whether the pile lies behind the line, so the line shows.
  bool showing = false;

  /// How shown it is, 0 to 1, fading in and out over [fadeFor] seconds.
  double get shown => _shown;
  double _shown = 0;
  static const fadeFor = 0.3;

  /// Its clock, for the breathing and the chevrons' wave.
  double _clock = 0;

  /// Seconds since the pile crossed it ([crossed]), while it flashes.
  double? _flash;

  /// How long it flashes once crossed.
  static const flashFor = 0.6;

  /// A dash and the gap after it, and how far in from the moss's sides it
  /// runs, in art pixels.
  static const dash = 8.0, gap = 4.0, inset = 6.0;

  /// How bright it is, dimmest to brightest over a breath of [breathEvery]
  /// seconds.
  static const breath = (low: 0.55, high: 1.0), breathEvery = 1.4;

  /// The chevrons: [chevronEvery] apart along the way from the pile to the
  /// line, at most [chevronsMost] of them (the nearest the line), lighting
  /// up one after another toward it, a wave every [waveEvery] seconds.
  static const chevronEvery = 14.0, chevronsMost = 5, waveEvery = 1.1;

  /// The pile was pulled over it: it flashes bright and fades.
  void crossed() {
    showing = false;
    if (!game.reduceMotion) _flash = 0;
  }

  /// The row it's drawn on.
  static double get row => TerrariumArt.snapCoarse(Litter.frontLine);

  @override
  void update(double dt) {
    if (!game.reduceMotion) _clock += dt;
    final to = showing ? 1.0 : 0.0;
    final step = dt / fadeFor;
    _shown = _shown < to
        ? math.min(to, _shown + step)
        : math.max(to, _shown - step);
    if (_flash case final f?) {
      _flash = f + dt < flashFor ? f + dt : null;
    }
  }

  @override
  void render(ui.Canvas canvas) {
    if (_flash case final f?) {
      _renderLine(canvas, 1 - f / flashFor, solid: true);
    }
    if (_shown <= 0) return;
    final breathe = game.reduceMotion
        ? 1.0
        : 0.5 - 0.5 * math.cos(_clock / breathEvery * 2 * math.pi);
    final a = _shown * (breath.low + (breath.high - breath.low) * breathe);
    _renderLine(canvas, a);
    final pile = game.litter.pile;
    if (pile != null) _renderChevrons(canvas, Litter.pileMiddle(pile), _shown);
  }

  /// The line, dashed (or [solid], flashing), at [alpha].
  void _renderLine(ui.Canvas canvas, double alpha, {bool solid = false}) {
    if (alpha <= 0) return;
    const c = TerrariumArt.coarse * 1.0;
    final y = row;
    final left = TerrariumArt.snapCoarse(MossEdges.leftAt(y) + inset);
    final right = TerrariumArt.snapCoarse(MossEdges.rightAt(y) - inset);
    final shade = ui.Paint()
      ..color = Palette.ink0.withValues(alpha: 0.35 * alpha);
    final lit = ui.Paint()
      ..color = (solid ? Palette.cream3 : Palette.glow3).withValues(
        alpha: alpha,
      );
    final rim = ui.Paint()..color = Palette.cream3.withValues(alpha: alpha);
    for (var x = left; x < right; x += solid ? right - left : dash + gap) {
      final w = solid ? right - left : math.min(dash, right - x);
      // Two coarse rows, cream over gold, with a shadow under them.
      canvas
        ..drawRect(ui.Rect.fromLTWH(x, y + 2 * c, w, c), shade)
        ..drawRect(ui.Rect.fromLTWH(x, y + c, w, c), lit)
        ..drawRect(ui.Rect.fromLTWH(x, y, w, c), rim);
    }
  }

  /// The chevrons from the pile at [from] down to the line, lighting up in
  /// a wave toward it, at [alpha].
  void _renderChevrons(ui.Canvas canvas, ui.Offset from, double alpha) {
    const c = TerrariumArt.coarse * 1.0;
    final x = TerrariumArt.snapCoarse(from.dx);
    final end = row - 3 * c;
    final ys = <double>[];
    for (
      var y = end;
      y > from.dy + 10 && ys.length < chevronsMost;
      y -= chevronEvery
    ) {
      ys.add(y);
    }
    if (ys.isEmpty) return;
    final wave = game.reduceMotion ? 1.0 : (_clock % waveEvery) / waveEvery;
    for (final (i, y) in ys.reversed.indexed) {
      // Lit as the wave passes it, top to bottom.
      final at = (i + 0.5) / ys.length;
      final near = 1 - ((wave - at).abs() * ys.length).clamp(0.0, 1.0);
      final a = alpha * (game.reduceMotion ? 0.9 : 0.55 + 0.45 * near);
      final top = TerrariumArt.snapCoarse(y - 2 * c);
      final paint = ui.Paint()..color = Palette.cream3.withValues(alpha: a);
      final shade = ui.Paint()..color = Palette.ink0.withValues(alpha: 0.3 * a);
      // A "v": two pixels out each side, closing to its point.
      for (final (dx, dy) in const [(-2, 0), (2, 0), (-1, 1), (1, 1), (0, 2)]) {
        final r = ui.Rect.fromLTWH(x + dx * c, top + dy * c, c, c);
        canvas
          ..drawRect(r.shift(const ui.Offset(0, c)), shade)
          ..drawRect(r, paint);
      }
    }
  }
}
