import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// What you see around a critter eating nectar ([Cheer.sip]): the drop
/// falling into its open mouth, and then hearts popping up over its head
/// as it hops for joy. Pixel art on whole art pixels, in palette colors,
/// over everything on the ground ([Depth.guide]); nothing with Reduce
/// Motion ([Cheer.drop] and [Cheer.hearts] are null then).
class NectarTreat extends Component with HasGameReference<TerrariumGame> {
  NectarTreat({required this.critter}) : super(priority: Depth.guide);

  final CritterSprite critter;

  /// The drop, a row a string (`g` nectar, `G` its shade, `h` its shine).
  static const dropPixels = ['.g.', 'ggg', 'hgG', '.G.'];

  /// A heart (`r` its fill, `R` its shade, `h` its shine).
  static const heartPixels = ['rr.rr', 'hrrrR', '.rrR.', '..R..'];

  static const colors = {
    'g': Palette.glow3,
    'G': Palette.glow1,
    'h': Palette.cream3,
    'r': Palette.rose8,
    'R': Palette.coral1,
  };

  /// How far above its mouth the drop is let go, in art pixels.
  static const dropFall = 12.0;

  /// The hearts: each one's start (a share of [Cheer.heartsFor]) and where
  /// it starts, from just over the critter's head (art pixels, sideways
  /// and up), and how far it rises over its life.
  static const hearts = [
    (0.0, -7.0, 0.0),
    (0.12, 2.0, -2.0),
    (0.24, -2.0, -5.0),
  ];
  static const heartLife = 0.7, heartRise = 9.0;

  /// How far above its mouth the hearts start (over its head).
  static const heartsAbove = 16.0;

  /// Where its mouth is drawn now, in art pixels.
  ui.Offset get mouth =>
      critter.topLeft + critter.stage.mouthFacing(critter.facing);

  /// Where the drop's top-left is now (on the art's grid), or null.
  ui.Offset? get dropAt {
    final k = critter.wander.cheering?.drop;
    if (k == null) return null;
    final m = mouth;
    final w = dropPixels.first.length, h = dropPixels.length;
    return ui.Offset(
      (m.dx - w / 2).roundToDouble(),
      (m.dy - h - dropFall * (1 - k)).roundToDouble(),
    );
  }

  /// Each heart showing now: its top-left (on the art's grid) and how
  /// opaque it is.
  List<(ui.Offset, double)> get heartsNow {
    final k = critter.wander.cheering?.hearts;
    if (k == null) return const [];
    final m = mouth;
    return [
      for (final (start, dx, dy) in hearts)
        if (k >= start && k < start + heartLife)
          () {
            final t = (k - start) / heartLife;
            return (
              ui.Offset(
                (m.dx + dx - 2).roundToDouble(),
                (m.dy - heartsAbove + dy - heartRise * t).roundToDouble(),
              ),
              t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4,
            );
          }(),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    if (dropAt case final at?) _stamp(canvas, dropPixels, at, 1);
    for (final (at, a) in heartsNow) {
      _stamp(canvas, heartPixels, at, a);
    }
  }

  void _stamp(ui.Canvas canvas, List<String> rows, ui.Offset at, double a) {
    final paint = ui.Paint()..isAntiAlias = false;
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        final color = colors[rows[y][x]];
        if (color == null) continue;
        paint.color = color.withValues(alpha: a);
        canvas.drawRect(ui.Rect.fromLTWH(at.dx + x, at.dy + y, 1, 1), paint);
      }
    }
  }
}
