import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../art/palette.dart';
import 'layers/light_beams.dart';
import 'terrarium_game.dart';

/// The breeze through the room's open window.
///
/// Now and then a gust ([gustEvery]) rolls in from the window and across
/// the planter, down and a little right ([direction]), at [gustSpeed]: a
/// band [gustReach] deep on either side of its [front]. Where it passes,
/// the moss rustles (the light shader steps [rustleShare] of its pixels a
/// ramp step lighter, as blades bend and catch the light: [rustleAt]),
/// plants lean with it ([gustAt], `PlantSprite`), as do the trees through
/// the window as it comes in (`TreeSway`), and dust in the air is
/// pushed along ([push]).
///
/// The shader can throw a tree's leaf shadows into the window's light
/// ([leafAt]: a pool on the moss loses [leafShade] of its light, the
/// dapples swaying a pixel or two). The window's view has no tree near it,
/// so [leafShade] is 0 and there are none.
///
/// Both are lit by the shader (`shaders/light.frag`, `uBreeze`), so the
/// art is relit as they move: the leaves' clock moves in [leafTick]
/// steps, the gust [gustStep] pixels at a time ([light]). With Reduce Motion
/// there are no gusts and the leaves hold still.
class Breeze extends Component with HasGameReference<TerrariumGame> {
  Breeze({math.Random? random}) : _random = random ?? math.Random() {
    _wait = _between(firstGust);
  }

  final math.Random _random;

  /// Which way the gusts roll: from the window, down and a little right.
  static const direction = Offset(0.42, 0.907);

  /// How fast a gust's front rolls, art pixels a second.
  static const gustSpeed = 75.0;

  /// How deep a gust is on either side of its front, art pixels.
  static const gustReach = 34.0;

  /// Seconds between one gust's end and the next.
  static const gustEvery = (5.0, 12.0);

  /// Seconds before the first gust, so the jar opens still.
  static const firstGust = (2.0, 5.0);

  /// Where along [direction] a gust starts and ends: from behind the back
  /// wall to past the front board.
  static const gustFrom = 120.0;
  static const gustTo = 840.0;

  /// The share of moss pixels in a gust's middle that catch the light.
  static const rustleShare = 0.42;

  /// How much of a pool's light a leaf's shadow takes away: none, as no
  /// tree stands by the window.
  static const leafShade = 0.0;

  /// Seconds a step of the leaves' sway clock: they're relit this often.
  static const leafTick = 1 / 4;

  /// The palette colors that rustle: the moss's (`turf`).
  static final (int, int) rustling = (
    Palette.all.indexOf(Palette.ramps['turf']!.first),
    Palette.all.indexOf(Palette.ramps['turf']!.last),
  );

  late double _wait;
  double _time = 0;

  /// The gust's front now, along [direction] ([along]), or null between
  /// gusts.
  double? get front => _front;
  double? _front;

  double _between((double, double) range) =>
      range.$1 + _random.nextDouble() * (range.$2 - range.$1);

  /// Seconds of leaf sway so far.
  double get time => _time;

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      _front = null;
      return;
    }
    _time += dt;
    final f = _front;
    if (f != null) {
      final next = f + gustSpeed * dt;
      if (next > gustTo) {
        _front = null;
        _wait = _between(gustEvery);
      } else {
        _front = next;
      }
      return;
    }
    _wait -= dt;
    if (_wait <= 0) _front = gustFrom;
  }

  /// Starts a gust now (for tests and the debug overlay).
  void gust() => _front = gustFrom;

  /// How far [p] is along [direction].
  static double along(Offset p) => p.dx * direction.dx + p.dy * direction.dy;

  /// How strong the gust is at [p] now: 1 at its front, easing to 0 at
  /// [gustReach] either side; 0 between gusts.
  double gustAt(Offset p) => strengthAt(p, _front);

  /// The breeze's steady breath at [p] now, -1..1 of [breathMost]: between
  /// gusts the air is never quite still, so plants and grass sway a little
  /// all the time, a slow swell rolling across the planter the gusts' way
  /// ([breathAt]). None with Reduce Motion (its clock holds still at 0).
  double breathNow(Offset p) => game.reduceMotion ? 0 : breathAt(p, _time);

  /// The most the breath leans things, as a share of a full gust.
  static const breathMost = 0.4;

  /// [breathNow] at [time] seconds: two slow swells, about 4.5 and 7
  /// seconds long, rolling along [direction] (a swell about 330 and 520
  /// pixels long, so neighbors sway nearly together), out of step.
  static double breathAt(Offset p, double time) {
    final a = along(p);
    return breathMost *
        (0.6 * math.sin(time * 1.4 - a * 0.019) +
            0.4 * math.sin(time * 0.9 - a * 0.012 + 1.7));
  }

  /// [gustAt] for a gust whose front is at [front].
  static double strengthAt(Offset p, double? front) {
    if (front == null) return 0;
    final d = (along(p) - front).abs() / gustReach;
    if (d >= 1) return 0;
    final s = 1 - d;
    return s * s * (3 - 2 * s);
  }

  /// How the gust pushes dust at [p], art pixels a second.
  Offset push(Offset p) => direction * (gustAt(p) * 14);

  /// The breeze as the light shader sees it now: the leaves' clock to its
  /// [leafTick] and the gust's front to its [gustStep], so the art is
  /// relit only so often.
  BreezeLight get light => BreezeLight(
    leafClock: (_time / leafTick).floorToDouble() * leafTick,
    front: _front == null
        ? null
        : (_front! / gustStep).roundToDouble() * gustStep,
  );

  /// How far a gust moves between relights, art pixels: its edges are
  /// soft and dithered, so a few at a time still reads as rolling.
  static const gustStep = 3.0;

  /// The same, mirroring the shader: whether the pixel at [p] is in a
  /// leaf's shadow (1) or not (0) at [clock] seconds.
  static double leafAt(Offset p, double clock) {
    final x0 = p.dx.floorToDouble() + 0.5, y0 = p.dy.floorToDouble() + 0.5;
    // Each bough sways on its own: the further down the light, the later.
    final sx =
        2.4 * math.sin(clock * 1.5 + y0 * 0.045) +
        1.2 * math.sin(clock * 0.55 + 1.3);
    final sy = 1.0 * math.sin(clock * 1.1 + x0 * 0.04);
    final x = x0 + sx;
    // Stretched along the light, like the pools.
    final y = (y0 + sy) / LightBeams.stretch;
    final s =
        math.sin(x * 0.17 + 1.3 * math.sin(y * 0.11)) *
            math.sin(y * 0.23 + 1.1 * math.sin(x * 0.09)) +
        0.45 * math.sin(x * 0.37 + y * 0.21) * math.sin(y * 0.41 - x * 0.13);
    final cover = ((s - leafEdge) / leafSoft + 0.5).clamp(0.0, 1.0);
    return cover > LightBeams.ditherAt(p.dx.floor(), p.dy.floor()) ? 1 : 0;
  }

  /// Where the leaves' pattern turns to shadow, and over how much of it
  /// the edge is dithered.
  static const leafEdge = 0.3;
  static const leafSoft = 0.3;

  /// Mirroring the shader: whether the pixel at [p] of palette color
  /// [index] rustles (1) in a gust whose front is at [front], or not (0).
  static double rustleAt(Offset p, int index, double? front) {
    final (first, last) = rustling;
    if (index < first || index > last) return 0;
    final w = strengthAt(p, front);
    if (w == 0) return 0;
    return hashOf(p.dx.floor(), p.dy.floor() ~/ 2) < w * rustleShare ? 1 : 0;
  }

  /// A pixel's own fixed random share, 0..1, the same for each pair of
  /// rows (so blades are two pixels tall), as the shader works it out.
  static double hashOf(int x, int y) {
    final v = math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }
}

/// The breeze's part in the light ([Breeze.light]): the leaves' clock and
/// the gust's front, or null between gusts.
class BreezeLight {
  const BreezeLight({required this.leafClock, this.front});

  /// Still: the leaves as at the start, no gust.
  static const still = BreezeLight(leafClock: 0);

  final double leafClock;
  final double? front;

  /// The same without the gust: sprites don't rustle, so they needn't be
  /// relit as it rolls.
  BreezeLight get forSprites =>
      front == null ? this : BreezeLight(leafClock: leafClock);

  @override
  bool operator ==(Object other) =>
      other is BreezeLight &&
      other.leafClock == leafClock &&
      other.front == front;

  @override
  int get hashCode => Object.hash(leafClock, front);
}
