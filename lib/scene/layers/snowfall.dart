import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/day_palettes.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// How near a flake is: far ones are a fine pixel, slow and faint; near
/// ones a soft round flake, quick and swaying wide.
enum FlakeLayer {
  far(count: 90, fall: (5, 8), sway: 1.5, wind: 0.5),
  mid(count: 40, fall: (10, 15), sway: 3, wind: 0.8),
  near(count: 14, fall: (18, 26), sway: 5, wind: 1);

  const FlakeLayer({
    required this.count,
    required this.fall,
    required this.sway,
    required this.wind,
  });

  /// How many fall at once.
  final int count;

  /// Art pixels a second it sinks, slowest to quickest.
  final (double, double) fall;

  /// How far it sways either side, art pixels.
  final double sway;

  /// The share of the wind it's carried by.
  final double wind;
}

/// A snowflake falling through the window's view.
class Flake {
  Flake(this.layer, this.x, this.y, this.fall, this.phase, this.rate);

  final FlakeLayer layer;
  double x;
  double y;
  final double fall;

  /// Its sway's phase and pace (radians a second).
  final double phase;
  final double rate;
}

/// A twinkle of sunlit snow on a roof ([SnowPalette.sparkles]).
class SnowSparkle {
  SnowSparkle(this.at);

  final ui.Offset at;
  double age = 0;

  /// Seconds it twinkles.
  static const life = 0.7;

  bool get done => age >= life;

  /// How bright, 0 to 1 and back.
  double get brightness => math.sin(math.pi * (age / life).clamp(0, 1));
}

/// A clump of snow sliding off an eave ([SnowPalette.eaves]).
class SnowClump {
  SnowClump(this.x, this.y, this.vx, this.vy, this.life);

  double x;
  double y;
  double vx;
  double vy;
  final double life;
  double age = 0;

  bool get done => age >= life;

  /// Its alpha: whole, then fading over its last [fadeShare].
  double get alpha => ((life - age) / (life * fadeShare)).clamp(0, 1);

  static const fadeShare = 0.35;
}

/// Snow on a snowy day through the window (`WindowDay.snowy`): flakes
/// falling at three depths ([FlakeLayer]) on a slow, shifting wind
/// ([windAt]), each swaying as it sinks and coming round again from the
/// top; the roofs' sunlit snow twinkling now and then ([SnowSparkle]); and
/// every [slideEvery] a clump of snow sliding off an eave and falling,
/// breaking up as it goes ([SnowClump]).
///
/// Drawn only in the window's opening ([TerrariumArt.view]), so the frame
/// stays in front, in the day's own colors ([SnowPalette]), on whole
/// pixels (far flakes fine, the rest coarse). It fades in and out with the
/// day as the view dissolves. With Reduce Motion none of it shows.
class Snowfall extends Component with HasGameReference<TerrariumGame> {
  Snowfall({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.snow) {
    for (final layer in FlakeLayer.values) {
      for (var i = 0; i < layer.count; i++) {
        flakes.add(
          _flake(layer, _area.top + _random.nextDouble() * _area.height),
        );
      }
    }
    _slideWait = _between(slideEvery);
  }

  final math.Random _random;

  /// Where flakes fall: the view, a few pixels wider each side, so one
  /// swaying in from past the frame never pops in.
  static final ui.Rect _area = TerrariumArt.view.inflate(6);

  final flakes = <Flake>[];
  final sparkles = <SnowSparkle>[];
  final clumps = <SnowClump>[];

  /// Seconds between one roof's twinkle and the next, and how many at once.
  static const sparkleEvery = (0.12, 0.4);
  static const sparklesMost = 4;

  /// Seconds between one clump sliding off an eave and the next.
  static const slideEvery = (9.0, 20.0);

  /// Its pieces, and how fast they fall (art pixels a second squared).
  static const clumpPieces = (4, 8);
  static const gravity = 70.0;

  double _time = 0;
  double _sparkleWait = 0;
  late double _slideWait;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  Flake _flake(FlakeLayer layer, double y) => Flake(
    layer,
    _area.left + _random.nextDouble() * _area.width,
    y,
    _between(layer.fall),
    _random.nextDouble() * math.pi * 2,
    0.6 + _random.nextDouble() * 0.7,
  );

  /// The wind outside, art pixels a second rightward at [time]: a gentle
  /// breeze that rises and falls, never quite still.
  static double windAt(double time) =>
      3 + 4 * math.sin(time * 0.13) + 2 * math.sin(time * 0.31 + 1);

  /// How much of the view is a snowy day's now, 0 to 1.
  double get amount {
    final shown = game.windowDay;
    var sum = 0.0;
    for (final (i, day) in WindowDays.all.indexed) {
      if (day.snowy) sum += shown.showing(i);
    }
    return sum;
  }

  /// Whether it's showing at all.
  bool get falling => !game.reduceMotion && amount > 0;

  @override
  void update(double dt) {
    if (!falling) {
      sparkles.clear();
      clumps.clear();
      return;
    }
    _time += dt;
    final wind = windAt(_time);
    for (final f in flakes) {
      f.y += f.fall * dt;
      f.x += wind * f.layer.wind * dt;
      if (f.y > _area.bottom) {
        f
          ..y = _area.top
          ..x = _area.left + _random.nextDouble() * _area.width;
      }
      if (f.x > _area.right) f.x -= _area.width;
      if (f.x < _area.left) f.x += _area.width;
    }

    for (final s in sparkles) {
      s.age += dt;
    }
    sparkles.removeWhere((s) => s.done);
    _sparkleWait -= dt;
    if (_sparkleWait <= 0 && sparkles.length < sparklesMost) {
      _sparkleWait = _between(sparkleEvery);
      final spots = SnowPalette.sparkles;
      if (spots.isNotEmpty) {
        sparkles.add(SnowSparkle(spots[_random.nextInt(spots.length)]));
      }
    }

    for (final c in clumps) {
      c
        ..age += dt
        ..vy += gravity * dt
        ..x += (c.vx + wind * 0.5) * dt
        ..y += c.vy * dt;
    }
    clumps.removeWhere((c) => c.done);
    _slideWait -= dt;
    if (_slideWait <= 0) {
      _slideWait = _between(slideEvery);
      slide();
    }
  }

  /// A clump of snow slides off an eave now.
  void slide() {
    final eaves = SnowPalette.eaves;
    if (eaves.isEmpty) return;
    final eave = eaves[_random.nextInt(eaves.length)];
    final middle =
        eave.left + _random.nextDouble() * (eave.right - eave.left - 2);
    final n =
        clumpPieces.$1 + _random.nextInt(clumpPieces.$2 - clumpPieces.$1 + 1);
    for (var i = 0; i < n; i++) {
      clumps.add(
        SnowClump(
          middle + (_random.nextDouble() - 0.5) * 6,
          eave.row + 1.0 + _random.nextDouble() * 2,
          (_random.nextDouble() - 0.5) * 8,
          _random.nextDouble() * 10,
          0.45 + _random.nextDouble() * 0.35,
        ),
      );
    }
  }

  static const double _c = TerrariumArt.coarse * 1.0;

  ui.Paint _paint(ui.Color color, double alpha) => ui.Paint()
    ..color = color.withValues(alpha: color.a * alpha)
    ..isAntiAlias = false;

  void _pixel(ui.Canvas canvas, double x, double y, double size, ui.Paint p) =>
      canvas.drawRect(ui.Rect.fromLTWH(x, y, size, size), p);

  @override
  void render(ui.Canvas canvas) {
    if (!falling) return;
    final a = amount;
    canvas
      ..save()
      ..clipRect(TerrariumArt.view);

    final far = _paint(SnowPalette.flakeFar, 0.75 * a);
    final flake = _paint(SnowPalette.flake, a);
    final shade = _paint(SnowPalette.flakeShade, a);
    for (final f in flakes) {
      final x = f.x + math.sin(f.phase + _time * f.rate) * f.layer.sway;
      switch (f.layer) {
        case FlakeLayer.far:
          _pixel(canvas, x.floorToDouble(), f.y.floorToDouble(), 1, far);
        case FlakeLayer.mid:
          _pixel(
            canvas,
            TerrariumArt.snapCoarse(x),
            TerrariumArt.snapCoarse(f.y),
            _c,
            flake,
          );
        case FlakeLayer.near:
          // A soft round flake, four fine pixels across with its corners
          // clear: a coarse pixel's middle, a fine pixel of paler rim
          // round it (a coarse cross read as a twinkling star).
          final cx = TerrariumArt.snapCoarse(x);
          final cy = TerrariumArt.snapCoarse(f.y);
          canvas
            ..drawRect(ui.Rect.fromLTWH(cx, cy - 1, _c, _c + 2), shade)
            ..drawRect(ui.Rect.fromLTWH(cx - 1, cy, _c + 2, _c), shade);
          _pixel(canvas, cx, cy, _c, flake);
      }
    }

    for (final s in sparkles) {
      final b = s.brightness;
      if (b < 0.2) continue;
      final x = s.at.dx;
      final y = s.at.dy;
      _pixel(
        canvas,
        x,
        y,
        _c,
        _paint(b > 0.6 ? SnowPalette.sparkle : SnowPalette.sparkleDim, a),
      );
      if (b > 0.8) {
        final arm = _paint(SnowPalette.sparkleDim, a);
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          _pixel(canvas, x + dx * _c, y + dy * _c, _c, arm);
        }
      }
    }

    for (final c in clumps) {
      _pixel(
        canvas,
        TerrariumArt.snapCoarse(c.x),
        TerrariumArt.snapCoarse(c.y),
        _c,
        _paint(
          c.age < c.life * 0.4 ? SnowPalette.flake : SnowPalette.flakeShade,
          a * c.alpha,
        ),
      );
    }
    canvas.restore();
  }
}
