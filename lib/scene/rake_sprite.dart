import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/rake.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The rake in the jar while the finger pulls it ([TerrariumGame.rake]): a
/// bamboo fan rake lying flat on the moss, after
/// `art/source/rake_reference.webp` (`art/studies/rake/study.py` drew it
/// first). Its tines' tips are its head ([Rake.head]), [Rake.reach] either
/// side, the outer ones curving [setback] back; its teeth fan in toward
/// the finger to a brace lashed across them ([braceAt]), then a woven
/// plate tapers in to its [neck], bound by a wrapped [ferrule], and its
/// bamboo cane runs from there under the finger and [past] it, held. Drawn from data on
/// whole art pixels, over the ground and under the light ([Depth.guide]),
/// so it's always plain where it is; nothing when the finger is off the
/// moss.
class RakeSprite extends Component with HasGameReference<TerrariumGame> {
  RakeSprite() : super(priority: Depth.guide);

  /// How far from the tips its neck is, toward the finger: a little less
  /// than [Rake.lift], so the finger holds its handle just past the
  /// ferrule, and its fan spreads a little wider than it's long.
  static const neck = 12;

  /// How long its ferrule is, along its way.
  static const ferrule = 3;

  /// How far the outer tines' tips curve back from the middle one's.
  static const setback = 3.0;

  /// How far past the finger its handle runs.
  static const past = 22;

  /// How far apart its cane's nodes are, in pixels along it.
  static const node = 7;

  /// How far in from its tips its cross brace is lashed across the tines.
  static const braceAt = 7.0;

  /// How much shorter it looks pulling straight up or down: the floor is
  /// seen a little from the front. Corner to corner it isn't, so its
  /// handle stays a clean stair of pixels.
  static const foreshorten = 0.8;

  /// Its pixels pulling right (its head left of the finger), relative to
  /// its head on whole art pixels: each a palette color ([drawing]).
  static Map<(int, int), ui.Color> get right => drawing(Rake.right);

  /// Its pixels pulling [direction] ([Rake.direction]), relative to its
  /// head on whole art pixels: each a palette color. Drawn afresh for each
  /// way rather than turned, so corner to corner its lines are clean
  /// stairs of pixels; its cane is lit along its top (its left side
  /// pulling up or down) whichever way it pulls, and it's outlined all
  /// round, so its teeth stay apart with the moss between them.
  static Map<(int, int), ui.Color> drawing(int direction) =>
      _drawings[direction % 8] ??= _draw(direction % 8);
  static final _drawings = <int, Map<(int, int), ui.Color>>{};

  /// How far [along] its way and [side] across it lies from its head,
  /// pulling [direction], on a whole art pixel.
  static (int, int) at(int direction, double along, double side) {
    final way = Rake.wayOf(direction), across = Rake.acrossOf(direction);
    final short = way.dx == 0 ? foreshorten : 1.0;
    return (
      (way.dx * along + across.dx * side).round(),
      (way.dy * along * short + across.dy * side).round(),
    );
  }

  /// Every pixel from [a] to [b], a step at a time (Bresenham's).
  static List<(int, int)> _line((int, int) a, (int, int) b) {
    var (x, y) = a;
    final (x1, y1) = b;
    final dx = (x1 - x).abs(), dy = -(y1 - y).abs();
    final sx = x1 > x ? 1 : -1, sy = y1 > y ? 1 : -1;
    var err = dx + dy;
    final out = <(int, int)>[];
    while (true) {
      out.add((x, y));
      if (x == x1 && y == y1) return out;
      final e2 = 2 * err;
      if (e2 >= dy) {
        err += dy;
        x += sx;
      }
      if (e2 <= dx) {
        err += dx;
        y += sy;
      }
    }
  }

  static Map<(int, int), ui.Color> _draw(int direction) {
    (int, int) p(double along, double side) => at(direction, along, side);
    final px = <(int, int), ui.Color>{};
    final vertical = Rake.wayOf(direction).dx == 0;
    (int, int) under((int, int) q) =>
        vertical ? (q.$1 + 1, q.$2) : (q.$1, q.$2 + 1);

    // The handle, a bamboo cane two pixels thick, lit along its top (its
    // left side pulling up or down), a darker node every [node] pixels,
    // its end cut square.
    final from = (neck + ferrule).toDouble();
    final spine = _line(p(from, 0), p(Rake.lift + past, 0));
    for (final (i, q) in spine.indexed) {
      final knot = i > 1 && i % node == 0 && i < spine.length - 2;
      px[q] = knot ? Palette.dirt2 : Palette.dirt5;
      px.putIfAbsent(under(q), () => knot ? Palette.dirt0 : Palette.dirt2);
    }
    px[spine.last] = Palette.dirt3;
    px[under(spine.last)] = Palette.dirt1;

    // The fan: its teeth, one from each tip in to the [braceAt] row, then
    // a woven plate from there in to the neck, where they're bound.
    final reach = Rake.reach;
    double backOf(double s) => setback * (s / reach) * (s / reach);
    // How far across a tooth lying [s] across at its tip is at [along]:
    // straight in toward the neck's middle.
    double sideAt(double s, double along) {
      final back = backOf(s);
      return s * (neck - along) / (neck - back);
    }

    final braceSide = sideAt(reach, braceAt);
    // The plate, a wedge from the brace's width in to the ferrule's.
    for (var a = braceAt; a < neck; a += 0.5) {
      final t = (a - braceAt) / (neck - braceAt);
      final w = braceSide + (1.5 - braceSide) * t;
      for (var side = -w; side <= w; side += 0.5) {
        final q = p(a, side);
        px[q] = side > 0 ? Palette.dirt3 : Palette.dirt5;
      }
    }
    // Its ribs, the teeth running on in to the neck, a step darker.
    for (final t in Rake.tines) {
      final s = t.toDouble();
      for (final q in _line(p(braceAt, sideAt(s, braceAt)), p(neck - 1.0, 0))) {
        if (px[q] == Palette.dirt5) px[q] = Palette.dirt3;
        if (px[q] == Palette.dirt3 && t > 0) px[q] = Palette.dirt1;
      }
    }
    // The brace lashed along the plate's outer edge.
    for (final q in _line(p(braceAt, -braceSide), p(braceAt, braceSide))) {
      px[q] = Palette.bark4;
    }
    // The teeth, lighter at the tip.
    for (final s in Rake.tines) {
      final tip = p(backOf(s.toDouble()), s.toDouble());
      for (final q in _line(
        tip,
        p(braceAt - 1, sideAt(s.toDouble(), braceAt - 1)),
      )) {
        px.putIfAbsent(q, () => Palette.dirt4);
      }
      px[tip] = Palette.dirt6;
    }

    // The ferrule: a short wrapped band binding the tines to the handle, a
    // pixel wider than it either side, its wraps alternating.
    final sides = direction.isOdd
        ? const [-1.0, 0.0, 1.0]
        : const [-1.0, 0.0, 1.0, 2.0];
    for (var k = 0; k < ferrule; k++) {
      for (final side in sides) {
        px[p((neck + k).toDouble(), side)] = k.isEven
            ? Palette.bark7
            : Palette.bark4;
      }
    }

    // Outlined all round, so it reads clean on any moss.
    final ring = <(int, int)>{};
    for (final (x, y) in px.keys) {
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final q = (x + dx, y + dy);
        if (!px.containsKey(q)) ring.add(q);
      }
    }
    return {...px, for (final q in ring) q: Palette.bark2};
  }

  static final _paints = <ui.Color, ui.Paint>{};

  /// How long its little hop lasts when it turns round, in seconds, and
  /// how high it goes (art pixels). None with Reduce Motion.
  static const hopTime = 0.3, hopHeight = 2.0;

  /// How high it's hopping [since] seconds after it turned round.
  static int hopAt(double since) => since < 0 || since >= hopTime
      ? 0
      : (hopHeight * math.sin(math.pi * since / hopTime)).round();

  @override
  void render(ui.Canvas canvas) {
    final head = game.rake.head;
    if (head == null) return;
    final turned = game.rake.turnedAt;
    final hop = game.reduceMotion || turned == null
        ? 0
        : hopAt(game.seconds - turned);
    // The head drags back with the heap it carries ([TerrariumGame.pileLag]).
    final way = game.rake.way;
    final lag = way * game.pileLag;
    final hx = (head.dx - lag.dx).round(),
        hy = (head.dy - lag.dy).round() - hop;
    final pixels = drawing(game.rake.direction);
    for (final MapEntry(key: (px, py), value: color) in pixels.entries) {
      canvas.drawRect(
        ui.Rect.fromLTWH((hx + px).toDouble(), (hy + py).toDouble(), 1, 1),
        _paints[color] ??= ui.Paint()..color = color,
      );
    }
  }
}
