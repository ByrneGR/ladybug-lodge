import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/rake.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The rake in the jar while the finger pulls it ([TerrariumGame.rake]): a
/// bamboo fan rake lying flat on the moss, like the tool bar's icon. Its
/// tines' tips are its head ([Rake.head]), [Rake.reach] either side,
/// fanning in toward the finger to its neck, and its handle runs from
/// there under the finger and a little past it, held. Drawn from data on
/// whole art pixels, over the ground and under the light ([Depth.guide]),
/// so it's always plain where it is; nothing when the finger is off the
/// moss.
class RakeSprite extends Component with HasGameReference<TerrariumGame> {
  RakeSprite() : super(priority: Depth.guide);

  /// How far from the tips its neck is, toward the finger.
  static const neck = 9;

  /// How far past the finger its handle runs.
  static const past = 10;

  /// Its pixels pulling right (its head left of the finger), relative to
  /// its head on whole art pixels: each a palette color ([drawing]).
  static Map<(int, int), ui.Color> get right => drawing(Rake.right);

  /// Its pixels pulling [direction] ([Rake.direction]), relative to its
  /// head on whole art pixels: each a palette color. Drawn afresh for each
  /// way rather than turned, so corner to corner its lines are clean
  /// stairs of pixels; its handle is lit along its top (its left side
  /// pulling up or down) whichever way it pulls.
  static Map<(int, int), ui.Color> drawing(int direction) =>
      _drawings[direction % 8] ??= _draw(direction % 8);
  static final _drawings = <int, Map<(int, int), ui.Color>>{};

  static Map<(int, int), ui.Color> _draw(int direction) {
    final way = Rake.wayOf(direction), across = Rake.acrossOf(direction);
    (int, int) at(double along, double side) {
      final p = way * along + across * side;
      return (p.dx.round(), p.dy.round());
    }

    final straight = !Rake.isDiagonal(direction);
    final px = <(int, int), ui.Color>{};
    // A line from (along, side) [a] to [b], a pixel per step either way.
    void line(
      (double, double) a,
      (double, double) b,
      ui.Color Function(double along, double side) color,
    ) {
      final (x0, y0) = at(a.$1, a.$2);
      final (x1, y1) = at(b.$1, b.$2);
      // Straight, a step per pixel along it (a tine leans a pixel at a
      // time); corner to corner, a pixel per step either way, so no gaps.
      final steps = straight && a.$1 != b.$1
          ? (b.$1 - a.$1).abs().round()
          : math.max((x1 - x0).abs(), (y1 - y0).abs());
      final n = math.max(1, steps);
      for (var i = 0; i <= n; i++) {
        final t = i / n;
        final along = a.$1 + (b.$1 - a.$1) * t, side = a.$2 + (b.$2 - a.$2) * t;
        px[at(along, side)] = color(along, side);
      }
    }

    final reach = Rake.reach.toInt();
    // The tines: from each tip (the middle one furthest back, the outer
    // ones curving a pixel in) to the neck.
    for (final dy in Rake.tines) {
      final tipX = (dy * dy) ~/ (reach * reach / 2).ceil();
      line(
        (tipX.toDouble(), dy.toDouble()),
        (neck.toDouble(), 0),
        (along, _) => along < neck ~/ 2 ? Palette.dirt5 : Palette.dirt3,
      );
    }
    // The binding across them.
    line(
      (3, -reach + 2.0),
      (3, reach - 2.0),
      (_, side) => side < 0 ? Palette.dirt2 : Palette.dirt1,
    );
    // The handle, two pixels thick, lit along its top: its second row is
    // a pixel down (a pixel right pulling up or down).
    final end = (neck + Rake.lift.toInt() + past).toDouble();
    final handle = <(int, int)>[];
    final (hx0, hy0) = at(neck.toDouble(), 0);
    final (hx1, hy1) = at(end, 0);
    final n = math.max((hx1 - hx0).abs(), (hy1 - hy0).abs());
    for (var i = 0; i <= n; i++) {
      handle.add(at(neck + (end - neck) * i / n, 0));
    }
    final vertical = way.dx == 0;
    for (final p in handle) {
      px[p] = Palette.wood9;
    }
    for (final (x, y) in handle) {
      final below = vertical ? (x + 1, y) : (x, y + 1);
      if (!handle.contains(below)) px[below] = Palette.wood6;
    }
    // Outlined all round, so it stands off the moss.
    final ring = <(int, int)>{};
    for (final (x, y) in px.keys) {
      for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final p = (x + dx, y + dy);
        if (!px.containsKey(p)) ring.add(p);
      }
    }
    return {...px, for (final p in ring) p: Palette.wood0};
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
