import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/critters.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// A little bubble with a nectar drop over a hungry baby's head: its one
/// need, so it's plain it's waiting for nectar (it isn't growing). Over a
/// hungry grown bug with nothing to eat (`TerrariumGame.nothingToEat`) it
/// holds a little leaf instead ([leaf]): it wants a grown plant. Over an
/// egg that wants warming (`TerrariumGame.wantsWarming`) it holds a little
/// flame ([warm]): hold it to warm it. Pixel
/// art on whole art pixels, in palette colors ([pixels]), over everything
/// on the ground ([Depth.guide]) so it always reads. It bobs a pixel now
/// and then ([bobEvery]; held still with Reduce Motion), and shows only
/// while the critter is hungry and on the ground, not busy sipping or
/// beaming ([showing]).
class HungerBubble extends PositionComponent
    with HasGameReference<TerrariumGame> {
  HungerBubble({required this.critter}) : super(priority: Depth.guide) {
    size = Vector2(cols.toDouble(), rows.toDouble());
  }

  final CritterSprite critter;

  /// The bubble, a row a string: `o` its outline, `c` its fill, `g` the
  /// drop, `G` the drop's shade, `h` its highlight, space clear. Its tail
  /// (the bottom middle) points down at the critter's head.
  static const pixels = [
    ' ooooooo ',
    'occcgccco',
    'occgggcco',
    'occhggcco',
    'occgGGcco',
    'occcGccco',
    ' ooocooo ',
    '   oco   ',
    '    o    ',
  ];

  /// The bubble with a leaf in it: `L` the leaf, `l` its vein, `s` its
  /// stalk.
  static const leaf = [
    ' ooooooo ',
    'occccLLco',
    'occcLLlco',
    'occLLlLco',
    'occLlLLco',
    'ocsLLccco',
    ' ooocooo ',
    '   oco   ',
    '    o    ',
  ];

  /// The bubble with a flame in it: `f` its edge, `F` its body, `y` its
  /// bright heart.
  static const warm = [
    ' ooooooo ',
    'occfcccco',
    'occfFcfco',
    'ocfFFfFco',
    'ocfFyyFco',
    'occfFFfco',
    ' ooocooo ',
    '   oco   ',
    '    o    ',
  ];

  static const colors = {
    'f': Palette.shell3,
    'F': Palette.glow2,
    'y': Palette.cream3,
    'L': Palette.nerve4,
    'l': Palette.coral1,
    's': Palette.nerve1,
    'o': Palette.ink0,
    'c': Palette.cream3,
    'g': Palette.glow3,
    'G': Palette.glow1,
    'h': Palette.cream3,
  };

  static final cols = pixels.first.length;
  static final rows = pixels.length;

  /// How far right of the critter's feet (toward the way it faces) the
  /// tail's tip sits, and how far above the top of its canvas, in art
  /// pixels: by its head.
  static const side = 10.0, above = 2.0;

  /// Its pixels: coarse ones ([TerrariumArt.coarse]), as it was drawn
  /// before the art went fine.
  static const double px = TerrariumArt.coarse * 1.0;

  /// Seconds between its bobs up a pixel and back.
  static const bobEvery = 1.2;

  double _time = 0;

  /// Whether it holds a [leaf] now, not a drop.
  bool get wantsLeaf => game.nothingToEat(critter);

  /// Whether it holds a [warm] flame now: an egg that wants warming.
  bool get wantsWarmth => game.wantsWarming(critter);

  /// Whether it shows now.
  bool get showing {
    // An egg's bubble steps aside while its ring shows.
    if (wantsWarmth) return (critter.egg?.warmth.glow ?? 0) <= 0;
    if (!game.isHungry(critter) && !wantsLeaf) return false;
    final w = critter.wander;
    return !w.flying && w.fluttering == null && w.cheering == null;
  }

  /// How far up it's bobbed now, in whole coarse pixels.
  int get bob {
    if (game.reduceMotion) return 0;
    return math.sin(2 * math.pi * _time / bobEvery) > 0.6 ? 1 : 0;
  }

  /// Its top-left on the coarse grid: its tail's tip [above] the critter's
  /// canvas, [side] toward the way it faces.
  ui.Offset get topLeft {
    final stage = critter.stage;
    final foot = critter.at;
    final toward = critter.facing == Facing.right ? side : -side;
    final tipX = TerrariumArt.snapCoarse(foot.dx + toward);
    final tipY = TerrariumArt.snapCoarse(foot.dy - stage.foot.dy - above);
    return ui.Offset(tipX - (cols ~/ 2) * px, tipY - (rows - 1 + bob) * px);
  }

  @override
  void update(double dt) {
    _time += dt;
    final tl = topLeft;
    position = Vector2(tl.dx, tl.dy);
  }

  @override
  void render(ui.Canvas canvas) {
    if (!showing) return;
    final paint = ui.Paint()..isAntiAlias = false;
    final art = wantsWarmth ? warm : (wantsLeaf ? leaf : pixels);
    for (var y = 0; y < rows; y++) {
      final row = art[y];
      for (var x = 0; x < row.length; x++) {
        final color = colors[row[x]];
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(ui.Rect.fromLTWH(x * px, y * px, px, px), paint);
      }
    }
  }
}
