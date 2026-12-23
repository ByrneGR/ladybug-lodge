import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/headlamp.dart';
import '../world/things.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// A carpenter ant who may wear a headlamp: a builder or a mover.
abstract interface class HeadlampWearer {
  VisitorKind get kind;

  /// Whether its hard hat has one on: it does if it came at night.
  bool get headlamp;

  /// The frame it's in, and which way it faces.
  String get frame;
  bool get left;

  /// Its feet as drawn (hopping and all).
  ui.Offset get physicalAt;

  /// How much of it shows, 0 to 1.
  double get shown;
}

/// The light of a carpenter ant's headlamp: a small bright halo round its
/// lens, a soft beam slanting down the way it faces and a pool of light
/// where that lands (toward us, just the pool at its feet; with its back to
/// us, the pool ahead of it, up the screen). Soft, as light in the air is,
/// and over the night's wash, which would dim it. As bright as the room's
/// dark (`Lighting.headlampStrength`), so it goes out as day comes.
class HeadlampLight extends Component with HasGameReference<TerrariumGame> {
  HeadlampLight(this.ant) : super(priority: Depth.headlamps);

  final HeadlampWearer ant;

  /// How far the halo reaches round the lens.
  static const haloReach = 15.0;

  /// The pool: half its width and height, and how far ahead of the ant's
  /// feet it lands, to the side, toward us and (from the lens) up.
  static const pool = ui.Size(44, 17);
  static const ahead = 46.0;
  static const toward = 10.0;
  static const beyond = 20.0;

  /// The lens's middle in the jar now, and which way it shines.
  ({ui.Offset at, HeadlampWay way})? get lens {
    final spot = ant.kind.headlampIn(ant.frame);
    if (!ant.headlamp || spot == null) return null;
    return (
      at:
          ant.physicalAt -
          ant.kind.foot +
          spot.on(ant.kind.size.width, left: ant.left),
      way: spot.way,
    );
  }

  /// The middle of its pool of light now.
  ui.Offset? get poolAt {
    final lamp = lens;
    if (lamp == null) return null;
    final feet = ant.physicalAt;
    return switch (lamp.way) {
      HeadlampWay.side => feet + ui.Offset(ant.left ? -ahead : ahead, 0),
      HeadlampWay.front => feet + const ui.Offset(0, toward),
      HeadlampWay.back => lamp.at - const ui.Offset(0, beyond),
    };
  }

  /// How bright it is now, 0 (off) to 1.
  double get strength => ant.headlamp
      ? (game.lighting.headlampStrength * ant.shown).clamp(0.0, 1.0)
      : 0;

  @override
  void render(ui.Canvas canvas) {
    final k = strength;
    final lamp = lens;
    if (k <= 0 || lamp == null) return;
    final middle = poolAt!;
    if (lamp.way == HeadlampWay.side) _beam(canvas, lamp.at, middle, k);
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(1, pool.height / pool.width);
    _glow(canvas, ui.Offset.zero, pool.width, k * 0.75);
    canvas.restore();
    if (lamp.way != HeadlampWay.back) _glow(canvas, lamp.at, haloReach, k);
  }

  /// A round soft glow about [at], brightest in its middle.
  void _glow(ui.Canvas canvas, ui.Offset at, double reach, double k) {
    final color = game.lighting.headlamp;
    canvas.drawCircle(
      at,
      reach,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..shader = ui.Gradient.radial(
          at,
          reach,
          [
            color.withValues(alpha: k),
            color.withValues(alpha: k * 0.5),
            color.withValues(alpha: k * 0.14),
            color.withValues(alpha: 0),
          ],
          const [0, 0.3, 0.65, 1],
        ),
    );
  }

  /// The beam through the air from the lens [from] to its pool [to],
  /// widening and fading on the way.
  void _beam(ui.Canvas canvas, ui.Offset from, ui.Offset to, double k) {
    final color = game.lighting.headlamp;
    final way = to - from;
    final along = way / way.distance;
    final across = ui.Offset(-along.dy, along.dx);
    final path = ui.Path()
      ..addPolygon([
        from + across * 1.5,
        to + across * pool.width * 0.6,
        to - across * pool.width * 0.6,
        from - across * 1.5,
      ], true);
    canvas.drawPath(
      path,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2.5)
        ..shader = ui.Gradient.linear(
          from,
          to,
          [
            color.withValues(alpha: k * 0.5),
            color.withValues(alpha: k * 0.22),
            color.withValues(alpha: 0),
          ],
          const [0, 0.45, 1],
        ),
    );
  }
}
