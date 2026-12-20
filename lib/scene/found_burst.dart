import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'nectar_treat.dart';
import 'terrarium_game.dart';

/// Found in hide and seek (`TerrariumGame.seekTap`): sparkles burst out
/// from where the bug was hiding, flung up and falling back, and hearts
/// float up over it as it jumps out. Whole coarse pixels in palette
/// colors, over the ground ([Depth.guide]); gone once played. None with
/// Reduce Motion.
class FoundBurst extends Component with HasGameReference<TerrariumGame> {
  FoundBurst(this.at, this.critter, {required math.Random random})
    : _sparks = [
        for (var i = 0; i < sparks; i++)
          (
            way: -math.pi * (0.08 + 0.84 * (i + random.nextDouble()) / sparks),
            speed:
                speedRange.$1 +
                random.nextDouble() * (speedRange.$2 - speedRange.$1),
            color: sparkColors[i % sparkColors.length],
          ),
      ],
      super(priority: Depth.guide);

  /// Where it was hiding: its middle, art pixels.
  final ui.Offset at;

  /// The bug, whose head the hearts float up over.
  final CritterSprite critter;

  final List<({double way, double speed, ui.Color color})> _sparks;

  /// How many sparks, how fast they're flung (art pixels a second, least
  /// and most), how hard they fall back, and how long they last.
  static const sparks = 14;
  static const speedRange = (40.0, 95.0);
  static const gravity = 160.0, sparkLife = 0.75;

  static const sparkColors = [
    Palette.cream3,
    Palette.glow3,
    Palette.blush1,
    Palette.rose8,
  ];

  /// The hearts: each one's start (seconds), sideways from over its head
  /// and how far it rises over [heartLife].
  static const hearts = [(0.15, -10.0), (0.3, 8.0), (0.45, -2.0)];
  static const heartLife = 0.8, heartRise = 20.0, heartsAbove = 6.0;

  static const lasts = 1.3;

  double _time = 0;

  @override
  void update(double dt) {
    _time += dt;
    if (_time >= lasts) removeFromParent();
  }

  /// Each spark now: its top-left on the coarse grid and how opaque.
  List<(ui.Offset, ui.Color, double)> get sparksNow {
    if (_time >= sparkLife) return const [];
    final t = _time, fade = 1 - t / sparkLife;
    return [
      for (final s in _sparks)
        (
          ui.Offset(
            TerrariumArt.snapCoarse(at.dx + math.cos(s.way) * s.speed * t),
            TerrariumArt.snapCoarse(
              at.dy + math.sin(s.way) * s.speed * t + gravity * t * t / 2,
            ),
          ),
          s.color,
          fade,
        ),
    ];
  }

  /// Each heart now: its top-left on the coarse grid and how opaque.
  List<(ui.Offset, double)> get heartsNow {
    final top = critter.topLeft.dy + heartsAbove;
    final middle = critter.at.dx;
    const px = TerrariumArt.coarse * 1.0;
    final w = NectarTreat.heartPixels.first.length * px;
    return [
      for (final (start, dx) in hearts)
        if (_time >= start && _time < start + heartLife)
          () {
            final k = (_time - start) / heartLife;
            return (
              ui.Offset(
                TerrariumArt.snapCoarse(middle + dx - w / 2),
                TerrariumArt.snapCoarse(top - heartRise * k),
              ),
              1 - k * k,
            );
          }(),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    const px = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint();
    for (final (p, color, alpha) in sparksNow) {
      paint.color = color.withValues(alpha: alpha);
      canvas.drawRect(p & const ui.Size(px, px), paint);
    }
    for (final (p, alpha) in heartsNow) {
      for (var y = 0; y < NectarTreat.heartPixels.length; y++) {
        final row = NectarTreat.heartPixels[y];
        for (var x = 0; x < row.length; x++) {
          final c = NectarTreat.colors[row[x]];
          if (c == null) continue;
          paint.color = c.withValues(alpha: alpha);
          canvas.drawRect(
            ui.Offset(p.dx + x * px, p.dy + y * px) & const ui.Size(px, px),
            paint,
          );
        }
      }
    }
  }
}
