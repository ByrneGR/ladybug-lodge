import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// A wisp of steam off the tea: a thin ribbon rising from the cup,
/// curling as it goes and fading out high up.
class SteamWisp {
  SteamWisp({required this.phase, required this.side, required this.curl});

  /// Where its curl starts, radians.
  final double phase;

  /// Coarse pixels off the cup's middle it rises from.
  final double side;

  /// How wide it curls at the top, fine pixels.
  final double curl;

  double age = 0;
}

/// A cup of tea on the window's sill, at its left end, with steam curling
/// up off it every few seconds ([every]), leaning with the breeze
/// ([Breeze.gustAt] and its breath), and on a day with a candle
/// ([WindowDay.candle]: the night) a little candle beside it, its flame
/// flickering in a warm glow, fading in and out with the day.
///
/// Unlit palette pixels: the cup is its painting snapped to fine pixels
/// and the palette ([file], `art/pipeline/build_teacup.py`), the candle
/// drawn on whole coarse pixels ([candle]); the candle's glow is soft.
/// Over the window's view, under the ground band. With Reduce Motion one wisp hangs still and the flame holds steady.
class Teacup extends Component with HasGameReference<TerrariumGame> {
  Teacup({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.sill) {
    _wait = _between(first);
  }

  final math.Random _random;

  /// The cup's image (`build_teacup.py`) and its size, fine pixels.
  static const file = 'teacup.png';
  static const size = Size(34, 23);

  /// The cup's top left, fine pixels: its saucer sits on the sill's top
  /// (rows 151 to 154 of the art).
  static const at = Offset(42, 132);

  /// The size of a coarse pixel, fine pixels.
  static const px = 2.0;

  /// Seconds between one wisp setting off and the next, and before the
  /// first.
  static const every = (2.5, 5.0);
  static const first = (0.5, 1.5);

  /// Seconds a wisp lasts, how high its head rises in that time (fine
  /// pixels) and how long its ribbon is.
  static const life = 4.5;
  static const rise = 56.0;
  static const length = 32.0;

  /// How far the steam leans over at its top in a full gust, fine pixels,
  /// and how fast its lean follows the wind (a spring, per second).
  static const leanMost = 16.0;
  static const leanFollow = 2.5;

  /// The breath's share of a gust's lean.
  static const breathShare = 0.35;

  /// Where steam rises from: the tea's middle, fine pixels.
  static Offset get mouth => at + const Offset(16, 4);

  static const _colors = {
    'o': Palette.wood2,
    'w': Palette.cream3,
    'W': Palette.cream2,
    'h': Palette.bark13,
    'H': Palette.bark10,
  };

  /// The candle's top left, fine pixels, just right of the cup.
  static const candleAt = Offset(78, 143);

  /// The candle in its little brass holder, a coarse pixel a
  /// character: `w` `W` wax, `h` `H` brass, `o` outline. Its flame is drawn over its top ([flameAt]).
  static const candle = [
    '..oo..',
    '.owWo.',
    '.owWo.',
    '.owWo.',
    'ohhhHo',
    '.oooo.',
  ];

  /// Where the flame's foot is, fine pixels: over the wick.
  static Offset get flameAt => candleAt + const Offset(2 * px, 0);

  late final Image _cup;

  @override
  Future<void> onLoad() async => _cup = await game.images.load(file);

  final wisps = <SteamWisp>[];
  late double _wait;
  double _lean = 0;
  double _time = 0;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  /// How much the steam leans now, fine pixels at its top.
  double get lean => _lean;

  /// Sends a wisp off now (for tests).
  void send() => wisps.add(
    SteamWisp(
      phase: _random.nextDouble() * math.pi * 2,
      side: _random.nextInt(3) - 1.0,
      curl: 3 + _random.nextDouble() * 3,
    ),
  );

  /// How much of the view is a day with a candle now, 0 to 1.
  double get candleShown {
    final shown = game.windowDay;
    var sum = 0.0;
    for (final (i, day) in WindowDays.all.indexed) {
      if (day.candle) sum += shown.showing(i);
    }
    return sum;
  }

  /// How strongly the wind is blowing on the steam, 0 to about 1.
  double get _wind {
    if (!game.isLoaded || game.reduceMotion) return 0;
    final p = mouth - const Offset(0, rise / 2);
    return game.breeze.gustAt(p) + game.breeze.breathNow(p) * breathShare;
  }

  @override
  void update(double dt) {
    _time += dt;
    if (game.reduceMotion) {
      _lean = 0;
      if (wisps.length != 1) {
        wisps
          ..clear()
          ..add(SteamWisp(phase: 1, side: 0, curl: 3)..age = life * 0.45);
      }
      return;
    }
    final goal = _wind * leanMost;
    _lean += (goal - _lean) * math.min(1, leanFollow * dt);
    _wait -= dt;
    if (_wait <= 0) {
      _wait = _between(every);
      send();
    }
    for (final w in wisps) {
      w.age += dt;
    }
    wisps.removeWhere((w) => w.age >= life);
  }

  /// A wisp's coarse pixels now, each with its alpha: its ribbon from
  /// [length] below its head up to it, curling more and leaning further
  /// the higher it is, fading in at the cup, out at the top and as it
  /// ends.
  Map<(int, int), double> pixelsOf(SteamWisp w) {
    final out = <(int, int), double>{};
    final t = w.age / life;
    final head = rise * math.min(1, t * 1.4);
    final tail = math.max(0.0, head - length);
    final fade = t < 0.1 ? t / 0.1 : (t > 0.6 ? (1 - t) / 0.4 : 1.0);
    for (var s = tail; s <= head; s += 1) {
      final h = s / rise;
      final curl =
          math.sin(s * 0.18 - w.age * 1.6 + w.phase) * w.curl * (0.3 + h);
      final bend = _lean * math.pow(h, 1.6);
      final x = mouth.dx + w.side * px + curl + bend;
      // A gust flattens it a little as it pushes it over.
      final y = mouth.dy - s + bend.abs() * 0.25;
      // Thin and bright low down, fainter and wider up high.
      final a =
          fade *
          math.min(1, s / 4) *
          (1 - h * 0.7) *
          math.min(1, (s - tail) / 8 + 0.3) *
          0.95;
      if (a <= 0.02) continue;
      void put(double fx, [double? alpha]) {
        final k = ((fx / px).floor(), (y / px).floor());
        out[k] = math.max(out[k] ?? 0, alpha ?? a);
      }

      // A coarse pixel wide at the cup, two up the middle, a faint third
      // at the top as it spreads.
      put(x);
      if (h > 0.12) put(x + px);
      if (h > 0.6) put(x - px, a * 0.5);
    }
    return out;
  }

  /// The flame's height, coarse pixels, and its glow's brightness, 0 to
  /// 1: a soft flicker, still with Reduce Motion.
  (int, double) get flame {
    if (game.reduceMotion) return (2, 1);
    final f =
        math.sin(_time * 7.3) * 0.5 +
        math.sin(_time * 12.9 + 1) * 0.3 +
        math.sin(_time * 3.1) * 0.2;
    return (f > 0.55 ? 3 : 2, 0.85 + f * 0.15);
  }

  static void _draw(
    Canvas canvas,
    List<String> rows,
    Offset at,
    Paint paint, [
    double alpha = 1,
  ]) {
    for (final (y, row) in rows.indexed) {
      for (var x = 0; x < row.length; x++) {
        final c = _colors[row[x]];
        if (c == null) continue;
        paint.color = c.withValues(alpha: alpha);
        canvas.drawRect(
          Rect.fromLTWH(at.dx + x * px, at.dy + y * px, px, px),
          paint,
        );
      }
    }
  }

  @override
  void render(Canvas canvas) {
    final paint = Paint()..isAntiAlias = false;
    final night = candleShown;
    if (night > 0) _renderCandle(canvas, paint, night);
    canvas.drawImage(_cup, at, Paint()..filterQuality = FilterQuality.none);
    for (final w in wisps) {
      for (final MapEntry(key: (x, y), value: a) in pixelsOf(w).entries) {
        paint.color = Palette.cream3.withValues(alpha: a);
        canvas.drawRect(Rect.fromLTWH(x * px, y * px, px, px), paint);
      }
    }
  }

  void _renderCandle(Canvas canvas, Paint paint, double shown) {
    final (tall, glow) = flame;
    final tip = flameAt;
    // Its warm glow, soft, as light is.
    final r = 26.0;
    final middle = tip + const Offset(px / 2, -px);
    canvas.drawCircle(
      middle,
      r,
      Paint()
        ..shader = Gradient.radial(
          middle,
          r,
          [
            Palette.glow3.withValues(alpha: 0.3 * glow * shown),
            Palette.glow3.withValues(alpha: 0.1 * glow * shown),
            Palette.glow3.withValues(alpha: 0),
          ],
          const [0, 0.45, 1],
        ),
    );
    _draw(canvas, candle, candleAt, paint, shown);
    // The flame: a gold body with a cream heart, its tip `tall` up.
    for (var i = 0; i < tall; i++) {
      paint.color = (i == 0 ? Palette.cream3 : Palette.bark15).withValues(
        alpha: shown,
      );
      canvas.drawRect(
        Rect.fromLTWH(tip.dx, tip.dy - (i + 1) * px, px, px),
        paint,
      );
    }
    paint.color = Palette.glow3.withValues(alpha: shown * 0.8);
    canvas.drawRect(
      Rect.fromLTWH(tip.dx, tip.dy - (tall + 1) * px, px, px),
      paint,
    );
  }
}
