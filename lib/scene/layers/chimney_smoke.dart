import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// One pixel of smoke rising from a chimney.
class SmokePuff {
  SmokePuff({required this.chimney, required this.life, required this.phase});

  /// An index into [TerrariumArt.chimneys].
  final int chimney;

  /// Seconds it lasts.
  final double life;

  /// Where in its sway it starts (radians).
  final double phase;

  /// Seconds since it left the chimney.
  double age = 0;

  bool get gone => age >= life;

  /// Whether it has thinned to the paler color.
  bool get thin => age >= life * TerrariumArt.smoke.thin;

  /// Where it is now, to the whole art pixel.
  ui.Offset get at {
    final wisp = TerrariumArt.smoke;
    final from = TerrariumArt.chimneys[chimney];
    final sway = wisp.sway * math.sin(age * wisp.swayRate + phase);
    // No sway at the chimney's mouth: it grows as the puff rises.
    final grow = math.min(1.0, age / 2);
    return ui.Offset(
      TerrariumArt.snapCoarse(from.dx + wisp.wind * age + sway * grow),
      TerrariumArt.snapCoarse(from.dy - wisp.rise * age),
    );
  }
}

/// Thin wisps of smoke rising from a couple of the town's chimneys
/// ([TerrariumArt.chimneys], [TerrariumArt.smoke]): one-pixel puffs that
/// rise, lean with the wind and sway, and fray out as they go, each lasting
/// its own while, so the wisp is solid at the chimney and broken higher up.
///
/// It's seen only through the glass: drawn only inside the lower panes,
/// so the frame stays in front. The panes are unlit, so the puffs are
/// palette colors (`Lighting.smoke`: dense, then thin), graded with the
/// frame like the sky. With Reduce Motion there's no smoke. Every puff is
/// at whole art pixels.
class ChimneySmoke extends Component with HasGameReference<TerrariumGame> {
  ChimneySmoke({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.smoke);

  final math.Random _random;

  /// The puffs in the air now, oldest first.
  final puffs = <SmokePuff>[];

  final _sincePuff = <double>[
    for (final _ in TerrariumArt.chimneys) double.infinity,
  ];

  @override
  void onLoad() {
    // Already smoking when the jar opens.
    final wisp = TerrariumArt.smoke;
    for (var t = 0.0; t < wisp.life.$2; t += 0.1) {
      _step(0.1);
    }
  }

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      puffs.clear();
      return;
    }
    _step(dt);
  }

  void _step(double dt) {
    final wisp = TerrariumArt.smoke;
    for (final p in puffs) {
      p.age += dt;
    }
    puffs.removeWhere((p) => p.gone);
    for (var c = 0; c < TerrariumArt.chimneys.length; c++) {
      _sincePuff[c] += dt;
      if (_sincePuff[c] < wisp.every) continue;
      _sincePuff[c] = 0;
      puffs.add(
        SmokePuff(
          chimney: c,
          life:
              wisp.life.$1 +
              _random.nextDouble() * (wisp.life.$2 - wisp.life.$1),
          phase: _random.nextDouble() * 2 * math.pi,
        ),
      );
    }
  }

  /// The lower panes, where the town is.
  static final panes = TerrariumArt.windowPanes.sublist(2);

  /// A puff: a coarse pixel, as the smoke was drawn before the art went
  /// fine.
  static const _puff = ui.Size(
    TerrariumArt.coarse * 1.0,
    TerrariumArt.coarse * 1.0,
  );

  @override
  void render(ui.Canvas canvas) {
    if (puffs.isEmpty || game.reduceMotion) return;
    final colors = game.lighting.smoke;
    final dense = ui.Paint()
      ..color = colors.first
      ..isAntiAlias = false;
    final thin = ui.Paint()
      ..color = colors.last
      ..isAntiAlias = false;
    for (final pane in panes) {
      canvas.save();
      canvas.clipRect(pane, doAntiAlias: false);
      for (final p in puffs) {
        canvas.drawRect(p.at & _puff, p.thin ? thin : dense);
      }
      canvas.restore();
    }
  }
}
