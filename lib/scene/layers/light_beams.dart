import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../scene_light.dart';
import '../terrarium_game.dart';

/// One shaft of light. [x] is where its middle crosses the top of the art.
class Beam {
  const Beam({
    required this.x,
    required this.width,
    required this.period,
    required this.phase,
    this.strength = 1,
  });

  final double x;
  final double width;

  /// Seconds for one slow fade in and out.
  final double period;
  final double phase;
  final double strength;
}

/// Soft beams slanting down from the upper left, each slowly fading in and
/// out on its own clock, inside the glass.
///
/// They show against the wood and the jar's air but not against the
/// window's sky panes ([skyShare]): that's where the sun comes from, and a
/// beam screened over the town and clouds only washes them out. The beams
/// slant from the upper left, so they crossed the left panes far more than
/// the right ones, which made the left panes look hazier. The panes' edges
/// are the frame's, already hard edges in the art, so there's no seam.
class LightBeams extends Component with HasGameReference<TerrariumGame> {
  LightBeams() : super(priority: Depth.beams);

  /// The beams' slant from straight down, toward the right.
  static const angle = 0.42;

  /// The rows they run between: in through the window, down across the
  /// planter to its front board.
  static const top = 100.0;
  static const bottom = 672.0;

  /// How much of a beam shows over the window's sky panes
  /// (`TerrariumArt.windowPanes`): 0 none, 1 all of it.
  static const skyShare = 0.0;

  static const beams = [
    Beam(x: -40, width: 32, period: 11, phase: 0.0, strength: 0.8),
    Beam(x: 12, width: 48, period: 14, phase: 2.1),
    Beam(x: 64, width: 18, period: 9, phase: 4.0, strength: 0.7),
    Beam(x: 112, width: 40, period: 12.5, phase: 1.1, strength: 0.9),
    Beam(x: 172, width: 24, period: 10, phase: 3.3, strength: 0.6),
  ];

  /// How bright the beams are, top to bottom (art row, relative brightness).
  static const _fade = [
    (top, 0.0),
    (170.0, 0.45),
    (330.0, 1.0),
    (480.0, 0.75),
    (bottom, 0.0),
  ];

  double _t = 30;
  static final _dir = Offset(math.sin(angle), math.cos(angle));
  static final _across = Offset(math.cos(angle), -math.sin(angle));

  @override
  void update(double dt) {
    if (!game.reduceMotion) _t += dt;
  }

  /// Every beam as the light shader sees it right now, its brightness to
  /// the nearest 1/256 (so the art is only relit when the light shows it).
  List<BeamLight> get lights => [
    for (final b in beams)
      BeamLight(b.x, b.width / 2, (alphaOf(b) * 256).roundToDouble() / 256),
  ];

  /// The beams' brightness along their length: (art row, brightness).
  static List<(double, double)> get fadeStops => _fade;

  /// Unit vector across the beams.
  static Offset get across => _across;

  /// [beam]'s brightness right now, 0 to 1.
  double alphaOf(Beam beam) {
    final wave =
        0.5 + 0.5 * math.sin(_t * 2 * math.pi / beam.period + beam.phase);
    return beam.strength * (0.35 + 0.65 * wave * wave);
  }

  static double fadeAt(double y) {
    if (y <= _fade.first.$1 || y >= _fade.last.$1) return 0;
    for (var i = 1; i < _fade.length; i++) {
      final (y1, a1) = _fade[i];
      if (y <= y1) {
        final (y0, a0) = _fade[i - 1];
        return a0 + (a1 - a0) * (y - y0) / (y1 - y0);
      }
    }
    return 0;
  }

  /// How much beam light falls on [p], 0 (none) to about 1 (a beam's heart
  /// at its brightest). Dust uses it to sparkle in the light.
  double intensityAt(Offset p) {
    if (!TerrariumArt.glass.contains(p)) return 0;
    var sum = 0.0;
    for (final b in beams) {
      final d = p - Offset(b.x, top);
      final across = (d.dx * _across.dx + d.dy * _across.dy).abs();
      if (across >= b.width / 2) continue;
      sum += alphaOf(b) * (1 - across / (b.width / 2));
    }
    return (sum * fadeAt(p.dy) * skyAt(p)).clamp(0, 1);
  }

  /// How much of a beam shows at [p]: [skyShare] over the sky panes, else 1.
  static double skyAt(Offset p) {
    for (final pane in TerrariumArt.windowPanes) {
      if (pane.contains(p)) return skyShare;
    }
    return 1;
  }

  @override
  void render(Canvas canvas) {
    final l = game.lighting;
    if (l.beamStrength <= 0) return;
    final bounds = Rect.fromLTRB(0, top, TerrariumArt.size.width, bottom);
    canvas.save();
    canvas.clipRRect(TerrariumArt.glass);
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.screen);
    final length = (bottom - top) / math.cos(angle);
    for (final b in beams) {
      final color = l.beam.withValues(alpha: l.beamStrength * alphaOf(b));
      canvas.save();
      canvas.translate(b.x, top);
      canvas.rotate(-angle);
      final half = b.width / 2;
      canvas.drawRect(
        Rect.fromLTRB(-half, 0, half, length),
        Paint()
          ..shader = Gradient.linear(
            Offset(-half, 0),
            Offset(half, 0),
            [color.withValues(alpha: 0), color, color.withValues(alpha: 0)],
            const [0, 0.5, 1],
          ),
      );
      canvas.restore();
    }
    // Fade the whole layer along its length.
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = Gradient.linear(
          Offset(0, top),
          Offset(0, bottom),
          [for (final (_, a) in _fade) Color.fromRGBO(255, 255, 255, a)],
          [for (final (y, _) in _fade) (y - top) / (bottom - top)],
        ),
    );
    // None over the sky panes (see [skyShare]).
    if (skyShare < 1) {
      final clear = Paint()
        ..blendMode = BlendMode.dstOut
        ..isAntiAlias = false
        ..color = Color.fromRGBO(255, 255, 255, 1 - skyShare);
      for (final pane in TerrariumArt.windowPanes) {
        canvas.drawRect(pane, clear);
      }
    }
    canvas.restore();
    canvas.restore();
  }

  /// Unit vector down each beam (for tests and future effects).
  static Offset get direction => _dir;
}
