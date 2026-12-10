import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// A cherry petal's tumbling frames, '#' its pale side and '+' its
/// deeper one, in art pixels: lying flat, edge on, turned over, end on.
/// It lies on the moss in the first.
const petalFrames = [
  ['.#', '#+'],
  ['#+'],
  ['+.', '##'],
  ['#', '+'],
];

/// The petal's two colors: its pale side and its deeper one.
const petalColors = (Palette.blush2, Palette.blush1);

/// One petal blown in through the window, fluttering down to the moss
/// and resting there a while before it fades.
///
/// Like a flying critter, it has a point on the ground under it ([landAt])
/// and a height over it ([lift]): it sorts by that ground row, so things
/// in front of where it lands draw over it. It's drawn to the nearest
/// physical pixel, so it glides and stays crisp. It's drawn in the
/// world's coordinates (its own position stays at the origin).
class Petal extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  Petal({
    required this.landAt,
    required this.fallSpeed,
    required this.flutter,
    required this.flutterRate,
    required this.phase,
    required this.drift,
    required this.restFor,
  }) : lift = landAt.dy - PetalFall.inRow {
    updateDepth();
  }

  /// Where it will lie on the moss (before the breeze nudges it).
  final ui.Offset landAt;

  /// Art pixels a second down.
  final double fallSpeed;

  /// How far it swings side to side, art pixels, and how fast (radians a
  /// second).
  final double flutter;
  final double flutterRate;
  final double phase;

  /// Art pixels a second sideways, on the whole.
  final double drift;

  /// Seconds it lies on the moss before it fades.
  final double restFor;

  /// How high it is over [landAt]'s row now.
  double lift;

  /// Seconds since it came in.
  double time = 0;

  /// How far it has drifted sideways from [landAt], breeze and all.
  double _aside = 0;

  /// Seconds since it landed, or null while it falls.
  double? rested;

  /// Seconds a fading petal takes to go.
  static const fadeFor = 1.5;

  /// Seconds each tumbling frame shows.
  static const tumble = 0.22;

  @override
  double get footY => landAt.dy;

  bool get landed => rested != null;

  bool get gone => (rested ?? 0) >= restFor + fadeFor;

  /// Where it is now: over the ground, swinging as it falls (and where
  /// it lies, once landed).
  ui.Offset get at {
    final swing = flutter * math.sin(time * flutterRate + phase);
    return ui.Offset(landAt.dx + _aside + swing, landAt.dy - lift);
  }

  /// Its tumbling frame now (an index into [petalFrames]).
  int get frame => landed ? 0 : (time / tumble).floor() % petalFrames.length;

  @override
  void update(double dt) {
    final r = rested;
    if (r != null) {
      rested = r + dt;
      if (gone) removeFromParent();
      return;
    }
    time += dt;
    final push = game.isLoaded ? game.breeze.push(at).dx * 1.5 : 0.0;
    _aside += (drift + push) * dt;
    lift -= fallSpeed * dt;
    if (lift <= 0) {
      lift = 0;
      rested = 0;
    }
  }

  /// How much of it shows: all of it until it fades.
  double get opacity {
    final r = rested;
    if (r == null || r <= restFor) return 1;
    return (1 - (r - restFor) / fadeFor).clamp(0.0, 1.0);
  }

  @override
  void render(ui.Canvas canvas) {
    final scale = game.fit?.scale ?? 1;
    double snap(double v) => (v * scale).roundToDouble() / scale;
    final rows = petalFrames[frame];
    final p = at;
    final left = snap(p.dx - rows.first.length / 2);
    final top = snap(p.dy - rows.length);
    final paint = ui.Paint()..isAntiAlias = false;
    final a = opacity;
    for (var j = 0; j < rows.length; j++) {
      for (var i = 0; i < rows[j].length; i++) {
        final c = rows[j][i];
        if (c == '.') continue;
        final color = c == '#' ? petalColors.$1 : petalColors.$2;
        paint.color = color.withValues(alpha: a);
        canvas.drawRect(ui.Rect.fromLTWH(left + i, top + j, 1, 1), paint);
      }
    }
  }
}

/// Now and then ([every]) a cherry petal blows in through the window and
/// flutters down onto the moss ([Petal]). With Reduce Motion none come,
/// and any about go.
class PetalFall extends Component with HasGameReference<TerrariumGame> {
  PetalFall({math.Random? random}) : _random = random ?? math.Random() {
    _wait = _between(first);
  }

  final math.Random _random;

  /// Seconds between one petal and the next.
  static const every = (9.0, 22.0);

  /// Seconds before the first.
  static const first = (3.0, 8.0);

  /// The row they come in at: the window's sill.
  static const inRow = 132.0;

  /// Where they may land: the open moss.
  static const landing = ui.Rect.fromLTRB(40, 250, 312, 640);

  /// The most about at once.
  static const most = 4;

  late double _wait;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  final petals = <Petal>[];

  @override
  void update(double dt) {
    petals.removeWhere((p) => p.gone || !p.isMounted && p.isRemoved);
    if (game.reduceMotion) {
      for (final p in petals) {
        p.removeFromParent();
      }
      petals.clear();
      return;
    }
    _wait -= dt;
    if (_wait > 0) return;
    _wait = _between(every);
    if (petals.length >= most) return;
    drop();
  }

  /// Sends a petal in now.
  Petal drop() {
    final r = _random;
    final petal = Petal(
      landAt: ui.Offset(
        landing.left + r.nextDouble() * landing.width,
        landing.top + r.nextDouble() * landing.height,
      ),
      fallSpeed: 11 + r.nextDouble() * 6,
      flutter: 3 + r.nextDouble() * 4,
      flutterRate: 1.8 + r.nextDouble() * 1.2,
      phase: r.nextDouble() * 2 * math.pi,
      drift: -1.5 + r.nextDouble() * 4,
      restFor: 6 + r.nextDouble() * 6,
    );
    petals.add(petal);
    game.world.add(petal);
    return petal;
  }
}
