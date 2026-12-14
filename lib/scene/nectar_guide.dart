import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// The drops of nectar ready to pick: a little golden drop bobbing over
/// each grown plant that has one (`TerrariumGame.nectarDrops`), and each
/// one just picked rising and fading ([picked]). On whole coarse pixels
/// in nectar's golds; it holds still with Reduce Motion, and a picked one
/// is just gone.
class NectarGuide extends Component with HasGameReference<TerrariumGame> {
  NectarGuide() : super(priority: Depth.guide);

  /// Seconds for one bob (a little out of step with the water's drop).
  static const bob = 1.5;

  /// The drop, as rows of pixels: 0 clear, 1 nectar, 2 glint, 3 shade.
  static const drop = [
    [0, 1, 0],
    [1, 2, 1],
    [1, 1, 1],
    [3, 1, 3],
    [0, 3, 0],
  ];

  static const colors = {1: Palette.glow3, 2: Palette.cream3, 3: Palette.glow2};

  /// Seconds a picked drop takes to rise and fade.
  static const pickTime = 0.45;

  /// How far a picked drop rises, in coarse pixels.
  static const pickRise = 8;

  double _time = 0;

  /// Drops just picked: where each was (its bottom middle, art pixels)
  /// and how long ago.
  final _picked = <({ui.Offset at, double age})>[];

  /// Shows the drop at [at] (its bottom middle, art pixels, as
  /// `TerrariumGame.nectarDrops` gave it) rising away, picked.
  void picked(ui.Offset at) {
    if (!game.reduceMotion) _picked.add((at: at, age: 0));
  }

  @override
  void update(double dt) {
    _time += dt;
    for (var i = _picked.length - 1; i >= 0; i--) {
      final p = _picked[i];
      if (p.age + dt >= pickTime) {
        _picked.removeAt(i);
      } else {
        _picked[i] = (at: p.at, age: p.age + dt);
      }
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final up = !game.reduceMotion && (_time / bob) % 1 < 0.5 ? 1 : 0;
    const k = TerrariumArt.coarse * 1.0;
    canvas
      ..save()
      ..scale(k);
    for (final (sprite: _, :at) in game.nectarDrops()) {
      _draw(canvas, at / k, up, 1);
    }
    for (final p in _picked) {
      final t = p.age / pickTime;
      _draw(canvas, p.at / k, (pickRise * t).round(), 1 - t * t);
    }
    canvas.restore();
  }

  void _draw(ui.Canvas canvas, ui.Offset bottom, int up, double alpha) {
    final paint = ui.Paint()..isAntiAlias = false;
    final left = bottom.dx.round() - 1;
    final base = bottom.dy.round() - up;
    for (var r = 0; r < drop.length; r++) {
      for (var c = 0; c < drop[r].length; c++) {
        final color = colors[drop[r][c]];
        if (color == null) continue;
        paint.color = color.withValues(alpha: alpha);
        canvas.drawRect(
          ui.Rect.fromLTWH(
            (left + c).toDouble(),
            (base - drop.length + r).toDouble(),
            1,
            1,
          ),
          paint,
        );
      }
    }
  }
}

/// What picking a drop of nectar did (`TerrariumGame.pickNectar`).
enum NectarPick {
  /// It's in the jar.
  picked,

  /// The jar's full: it stays on the plant.
  full;

  /// A few words for the player, or null when there's nothing to say.
  String? get note => switch (this) {
    picked => null,
    full => "The nectar jar's full",
  };
}
