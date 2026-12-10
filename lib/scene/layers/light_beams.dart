import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../breeze.dart';
import '../depth.dart';
import '../scene_light.dart';
import '../terrarium_game.dart';

/// The sunlight through one of the window's panes ([pane], an index into
/// `TerrariumArt.windowPanes`), slowly dimming and brightening on its own
/// clock as clouds pass.
class Beam {
  const Beam({
    required this.pane,
    required this.period,
    required this.phase,
    this.strength = 1,
  });

  final int pane;

  /// Seconds for one slow fade in and out.
  final double period;
  final double phase;
  final double strength;

  Rect get rect => TerrariumArt.windowPanes[pane];

  /// Its middle and half its width, across the window.
  double get x => rect.center.dx;
  double get halfWidth => rect.width / 2;
}

/// The sun coming in through the window: a shaft of light falling from each
/// pane, and where it lands, a bright pool on the moss the pane's shape,
/// with the mullions' shadows between them.
///
/// The sun is high, behind the window and a little to the left, so light
/// through a pane's bottom lands just in front of the back wall ([nearRow])
/// and light through its top lands furthest forward ([farRow]), slanting a
/// little right the further it goes ([skew]). The pools are light, not
/// paint: the light shader steps the moss up its ramps where they fall
/// ([intensityAt], the same math), so they stay crisp and on the palette,
/// and plants and critters standing in them catch it too. The shafts in the
/// air ([shaftAt]) are soft, as light in air is, and the dust sparkles in
/// them.
///
/// Nothing is drawn over the window's sky panes ([skyShare]): that's where
/// the sun comes from, and light screened over the town and clouds only
/// washes them out.
class LightBeams extends Component with HasGameReference<TerrariumGame> {
  LightBeams() : super(priority: Depth.beams);

  /// The window's panes' top and bottom rows.
  static double get windowTop => TerrariumArt.windowPanes.first.top;
  static double get windowBottom => TerrariumArt.windowPanes.first.bottom;

  /// The floor's row at the foot of the back wall, under the window: the
  /// light is measured from it.
  static const wallRow = 180.0;

  /// How far forward (rows past [wallRow]) light lands per row it came in
  /// above the floor: the sun's height (lower is a longer pool).
  static const stretch = 1.5;

  /// How far right it lands per row past [wallRow] (the sun's a little to
  /// the left).
  static const skew = 0.18;

  /// The pools' soft edge: how many pixels a pane's edge fades over on
  /// the floor (the ramps step it, so it reads as a pixel-art edge).
  static const soft = 4.0;

  /// How much of the light shows over the window's sky panes
  /// (`TerrariumArt.windowPanes`): 0 none, 1 all of it.
  static const skyShare = 0.0;

  /// Where light through a pane's bottom and its top lands on the floor.
  static double get nearRow => wallRow + stretch * (wallRow - windowBottom);
  static double get farRow => wallRow + stretch * (wallRow - windowTop);

  /// How far right light landing on [row] has moved from its pane.
  static double shiftAt(double row) => skew * (row - wallRow);

  /// One beam per pane, the clouds dimming them left to right (the way the
  /// clouds drift) as they pass.
  static const beams = [
    Beam(pane: 0, period: 17, phase: 0.0, strength: 0.9),
    Beam(pane: 1, period: 17, phase: -0.7),
    Beam(pane: 2, period: 17, phase: -1.4),
    Beam(pane: 3, period: 17, phase: -2.1, strength: 0.9),
  ];

  /// How much of the pools' ground is lit from back to front (floor row,
  /// share): dithered in at the near end and out, slowly, at the far one,
  /// whole in between. Five stops (the shader's room).
  static List<(double, double)> get fadeStops => [
    (nearRow - 2 * soft, 0.0),
    (nearRow + 2 * soft, 1.0),
    ((nearRow + farRow) / 2, 1.0),
    (farRow - 10 * soft, 1.0),
    (farRow + 2 * soft, 0.0),
  ];

  /// The 4 x 4 ordered dither (a Bayer matrix) the pools' edges are
  /// drawn with: a pixel at ([x], [y]) is lit where its share of the light
  /// passes this.
  static double ditherAt(int x, int y) {
    int two(int x, int y) => y.isEven ? (x.isEven ? 0 : 2) : (x.isEven ? 3 : 1);
    return (4 * two(x, y) + two(x ~/ 2, y ~/ 2) + 0.5) / 16;
  }

  /// How bright the shafts in the air are, top to bottom (art row,
  /// relative brightness): brightest just under the window, fading out
  /// as they reach the floor.
  static List<(double, double)> get shaftStops => [
    (windowTop, 1.0),
    (windowBottom, 0.9),
    (nearRow, 0.6),
    (farRow, 0.2),
    (farRow + 40, 0.0),
  ];

  /// The thinner, brighter rays inside each shaft, as dust and air catch
  /// the light unevenly: (where across its pane, 0..1; its width, a share
  /// of the pane's; seconds to shimmer in and out; phase). Each pane takes
  /// them shifted along by its index, so no two shafts match.
  static const rays = [
    (0.18, 0.10, 7.0, 0.0),
    (0.42, 0.06, 5.0, 1.7),
    (0.63, 0.14, 9.0, 3.1),
    (0.86, 0.07, 6.0, 4.4),
  ];

  /// How much of a shaft is its even fill, the rest its [rays].
  static const fill = 0.6;

  double _t = 30;

  @override
  void update(double dt) {
    if (!game.reduceMotion) _t += dt;
  }

  /// Every beam as the light shader sees it right now, its brightness to
  /// the nearest 1/256 (so the art is only relit when the light shows it).
  List<BeamLight> get lights => [
    for (final b in beams)
      BeamLight(b.x, b.halfWidth, (alphaOf(b) * 256).roundToDouble() / 256),
  ];

  /// Unit vector down the light, as it falls (for the shader's facing).
  static Offset get direction {
    final l = math.sqrt(skew * skew + 1);
    return Offset(skew / l, 1 / l);
  }

  /// [beam]'s brightness right now, 0 to 1: a cloud's shade drifting
  /// over now and then.
  double alphaOf(Beam beam) {
    final wave =
        0.5 + 0.5 * math.sin(_t * 2 * math.pi / beam.period + beam.phase);
    return beam.strength * (1 - 0.3 * wave * wave * wave);
  }

  static double _along(List<(double, double)> stops, double y) {
    if (y <= stops.first.$1 || y >= stops.last.$1) return 0;
    for (var i = 1; i < stops.length; i++) {
      final (y1, a1) = stops[i];
      if (y <= y1) {
        final (y0, a0) = stops[i - 1];
        return a0 + (a1 - a0) * (y - y0) / (y1 - y0);
      }
    }
    return 0;
  }

  /// The pools' brightness along their length at row [y].
  static double fadeAt(double y) => _along(fadeStops, y);

  /// How much of the window's light falls on the ground at [p], 0 (none)
  /// to 1 (a pool's middle at its brightest): the light shader's
  /// `beamAt`, with the tree's leaf shadows ([Breeze.leafAt]) in it,
  /// where they fall on [shadedAt] (the pixel lit, which for an upright
  /// sprite isn't where it takes the pool's light: [lightPointFor]).
  double intensityAt(Offset p, {Offset? shadedAt}) {
    final pool = poolAt(p, lights);
    if (pool == 0) return 0;
    final leaf = Breeze.leafAt(shadedAt ?? p, game.breezeLight.leafClock);
    return pool * (1 - Breeze.leafShade * leaf);
  }

  /// [intensityAt] for [lights]. A pixel is in a pool or not: the pools'
  /// soft edges are dithered ([ditherAt]), as a pixel artist would draw
  /// them.
  static double poolAt(Offset p, List<BeamLight> lights) {
    final fade = fadeAt(p.dy);
    if (fade == 0) return 0;
    final threshold = ditherAt(p.dx.floor(), p.dy.floor());
    final x = p.dx - shiftAt(p.dy);
    var sum = 0.0;
    for (final b in lights) {
      final inside = b.halfWidth - (x - b.x).abs();
      if ((inside / soft + 0.5).clamp(0.0, 1.0) * fade > threshold) {
        sum += b.brightness;
      }
    }
    return sum.clamp(0.0, 1.0);
  }

  /// Where an upright sprite whose feet are on [footRow] (its cells' row,
  /// [SpriteBatchLayout.footRow]) takes the light for its pixel at [p]:
  /// the pool where it stands, under that pixel.
  static Offset lightPointFor(Offset p, double top, double? footRow) =>
      footRow == null ? p : Offset(p.dx, top + footRow - 0.5);

  /// How bright the light in the air is at [p], 0 to about 1: inside a
  /// shaft, between its pane and its pool. Dust sparkles in it.
  double shaftAt(Offset p) {
    if (skyAt(p) == 0) return 0;
    final along = _along(shaftStops, p.dy);
    if (along == 0) return 0;
    // Where a ray through this point came in, at the window's top row
    // (rays slant right as they fall).
    final x = p.dx - _airSlant * (p.dy - windowTop);
    var sum = 0.0;
    for (final b in beams) {
      final inside = b.halfWidth - (x - b.x).abs();
      if (inside <= 0) continue;
      sum += alphaOf(b) * math.min(1.0, inside / 6);
    }
    return (sum * along).clamp(0.0, 1.0);
  }

  /// How far right a shaft moves per row, from its pane's top to its
  /// pool's far end.
  static double get _airSlant => shiftAt(farRow) / (farRow - windowTop);

  /// How much of the light shows at [p]: [skyShare] over the sky panes,
  /// else 1.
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
    final top = windowTop, bottom = farRow + 40;
    final bounds = Rect.fromLTRB(0, top, TerrariumArt.size.width, bottom);
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.screen);
    final soften = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final slant = shiftAt(farRow);
    Path shaft(double left, double right) => Path()
      ..moveTo(left, top)
      ..lineTo(right, top)
      ..lineTo(right + slant, farRow)
      ..lineTo(left + slant, farRow)
      ..close();
    final ray = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    for (final b in beams) {
      final r = b.rect;
      final a = l.beamStrength * alphaOf(b);
      soften.color = l.beam.withValues(alpha: a * fill);
      canvas.drawPath(shaft(r.left, r.right), soften);
      for (var k = 0; k < rays.length; k++) {
        final (at, width, period, phase) = rays[(k + b.pane) % rays.length];
        final shimmer =
            0.5 + 0.5 * math.sin(_t * 2 * math.pi / period + phase + b.pane);
        ray.color = l.beam.withValues(alpha: a * (1 - fill) * shimmer);
        final mid = r.left + r.width * at, half = r.width * width / 2;
        canvas.drawPath(shaft(mid - half, mid + half), ray);
      }
    }
    // Fade the shafts along their length.
    final stops = shaftStops;
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = Gradient.linear(
          Offset(0, top),
          Offset(0, bottom),
          [for (final (_, a) in stops) Color.fromRGBO(255, 255, 255, a)],
          [for (final (y, _) in stops) (y - top) / (bottom - top)],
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
  }
}
