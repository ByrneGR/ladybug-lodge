import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/rake.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The rake in the jar while the finger pulls it ([TerrariumGame.rake]): a
/// bamboo fan rake lying flat on the moss, like the tool bar's icon. Its
/// tines' tips are its head ([Rake.head]), [Rake.reach] rows up and down,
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

  /// Its pixels, pulling right (its head left of the finger), relative to
  /// its head on whole art pixels: each a palette color. Pulling left is
  /// the same mirrored.
  static final Map<(int, int), ui.Color> right = _draw();

  static Map<(int, int), ui.Color> _draw() {
    final px = <(int, int), ui.Color>{};
    final reach = Rake.reach.toInt();
    // The tines: from each tip (the middle one furthest back, the outer
    // ones curving a pixel in) to the neck.
    for (final dy in Rake.tines) {
      final tipX = (dy * dy) ~/ (reach * reach / 2).ceil();
      for (var x = tipX; x <= neck; x++) {
        final t = (x - tipX) / (neck - tipX);
        final y = (dy * (1 - t)).round();
        px[(x, y)] = x < neck ~/ 2 ? Palette.dirt5 : Palette.dirt3;
      }
    }
    // The binding across them.
    for (var y = -reach + 2; y <= reach - 2; y++) {
      px[(3, y)] = y < 0 ? Palette.dirt2 : Palette.dirt1;
    }
    // The handle, two rows, lit along its top.
    for (var x = neck; x <= neck + Rake.lift.toInt() + past; x++) {
      px[(x, 0)] = Palette.wood9;
      px[(x, 1)] = Palette.wood6;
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
    final lag = (game.pileLag * game.rake.facing).round();
    final hx = head.dx.round() - lag, hy = head.dy.round() - hop;
    final mirror = game.rake.facing < 0;
    for (final MapEntry(key: (x, y), value: color) in right.entries) {
      final px = hx + (mirror ? -x : x);
      canvas.drawRect(
        ui.Rect.fromLTWH(px.toDouble(), (hy + y).toDouble(), 1, 1),
        _paints[color] ??= ui.Paint()..color = color,
      );
    }
  }
}
