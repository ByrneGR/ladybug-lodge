import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/ball.dart';
import 'depth.dart';

/// The ball ([Ball]) on the moss: a little red ball with a cream band that
/// turns as it goes ([framesOf], by how far it's gone), and its shadow on
/// the moss under it, shrinking as it rises. With its magic in it (a shot,
/// floating) a halo glows round it, off between blinks ([Ball.glowing]),
/// and sparkles trail off it; headed up it bursts with sparkles, and as
/// its magic goes out a few dull specks fall off it. With Reduce Motion
/// ([still]) no sparkles, and instead of blinking its halo goes out a
/// pixel at a time ([Ball.magicLeft]).
///
/// Held, charging a throw ([Ball.charging]), its halo is a power meter
/// filling clockwise from the top in [heat] (cream through gold and orange
/// to deep red), the ball itself turning hotter and redder ([colorsAt]),
/// trembling harder and drawing sparks in; full, the ring flashes and a
/// second ring pulses round it. Let go, sparks burst off it and a trail
/// of them follows it, as many and as red as its throw was hard. With
/// Reduce Motion the meter still fills, steady, and nothing shakes. Pixel art on whole coarse pixels in
/// palette colors, sorted by the row it lies on, or over everything once
/// it's up in the air ([airborne]).
class BallSprite extends PositionComponent {
  BallSprite(this.ball, {this.stillNow});

  final Ball ball;

  /// Whether Reduce Motion is on just now.
  final bool Function()? stillNow;
  bool get still => stillNow?.call() ?? false;

  /// Its frames, a row a string: `o` outline, `r` red, `R` its shade, `c`
  /// the band, `h` a glint. Each turns the band a little further.
  static const frames = [
    [' oooo ', 'ohrrro', 'occcco', 'orrrRo', 'orrRRo', ' oooo '],
    [' oooo ', 'ohcrro', 'orccro', 'orrcco', 'orrRRo', ' oooo '],
    [' oooo ', 'ohrcro', 'orrcro', 'orrcRo', 'orrcRo', ' oooo '],
    [' oooo ', 'ohrrco', 'orrcco', 'orccRo', 'occRRo', ' oooo '],
  ];

  static const colors = {
    'o': Palette.ink0,
    'r': Palette.shell3,
    'R': Palette.shell1,
    'c': Palette.cream3,
    'h': Palette.cream3,
  };

  static const cols = 6, rows = 6;

  /// Its halo, a pixel out all round, in order clockwise from the top
  /// (as it goes out with Reduce Motion): (column, row) on its grid.
  static final List<(int, int)> halo = () {
    final ring = <(int, int)>[];
    for (var y = -1; y <= rows; y++) {
      for (var x = -1; x <= cols; x++) {
        final inside = x >= 0 && x < cols && y >= 0 && y < rows;
        final corner = (x < 0 || x >= cols) && (y < 0 || y >= rows);
        // Round it off: the ball's own corners are open, so the halo's
        // step in there.
        final ballCorner =
            (x == 0 || x == cols - 1) && (y == 0 || y == rows - 1);
        if ((!inside && !corner) || ballCorner) ring.add((x, y));
      }
    }
    double angle((int, int) p) {
      final a = math.atan2(p.$1 - (cols - 1) / 2, -(p.$2 - (rows - 1) / 2));
      return a < 0 ? a + 2 * math.pi : a;
    }

    return ring..sort((a, b) => angle(a).compareTo(angle(b)));
  }();

  /// The ring [margin] pixels out from the ball's grid, clockwise from the
  /// top.
  static List<(int, int)> ringAt(int margin) {
    final ring = <(int, int)>[];
    final lo = -margin, hiX = cols - 1 + margin, hiY = rows - 1 + margin;
    for (var y = lo; y <= hiY; y++) {
      for (var x = lo; x <= hiX; x++) {
        final edge = x == lo || x == hiX || y == lo || y == hiY;
        final corner = (x == lo || x == hiX) && (y == lo || y == hiY);
        if (edge && !corner) ring.add((x, y));
      }
    }
    double angle((int, int) p) {
      final a = math.atan2(p.$1 - (cols - 1) / 2, -(p.$2 - (rows - 1) / 2));
      return a < 0 ? a + 2 * math.pi : a;
    }

    return ring..sort((a, b) => angle(a).compareTo(angle(b)));
  }

  /// The power meter's ring, a pixel of air out from the ball, and the
  /// one that pulses round it charged full.
  static final List<(int, int)> meterRing = ringAt(2);
  static final List<(int, int)> outerRing = ringAt(3);

  /// The power meter's colors, empty to full: palette cream to deep red.
  static const heat = [
    Palette.cream3,
    Palette.dirt5,
    Palette.glow3,
    Palette.glow2,
    Palette.glow1,
    Palette.shell4,
    Palette.shell3,
    Palette.shell2,
  ];

  /// The [heat] color for [k] (0 to 1).
  static ui.Color heatAt(double k) =>
      heat[(k.clamp(0.0, 1.0) * (heat.length - 1)).round()];

  /// Its colors at [hot] (0 to 1, its charge or its throw's power): the
  /// band warms gold, then the whole ball turns a hotter red.
  static Map<String, ui.Color> colorsAt(double hot) => {
    'o': Palette.ink0,
    'r': hot >= 0.65 ? Palette.shell4 : Palette.shell3,
    'R': hot >= 0.95 ? Palette.shell3 : Palette.shell1,
    'c': hot >= 0.95
        ? Palette.shell3
        : hot >= 0.65
        ? Palette.shell4
        : hot >= 0.35
        ? Palette.glow3
        : Palette.cream3,
    'h': Palette.cream3,
  };

  /// How hard it trembles charging (coarse pixels either way), from
  /// [shakeFrom] of a charge, and how often it jumps (a second).
  static const shakeFrom = 0.35, shakeRate = 30.0;

  /// The halo's colors: inner (by the ball's corners) and outer.
  static const haloColor = Palette.cream3, haloOuter = Palette.glow3;

  /// Its pixels: coarse ones ([TerrariumArt.coarse]).
  static const double px = TerrariumArt.coarse * 1.0;

  /// How far it goes a frame of its spin.
  static const spinEvery = 3.0;

  /// Above this it draws over everything, as it's up in the air.
  static const airborne = 8.0;

  /// Sparkles trailing off it a second while it has its magic, how many
  /// burst off as it's headed up, and how long one lasts.
  static const trailRate = 6.0, burstOf = 10, sparkleLife = 0.6;

  /// How long a spark drawn in takes to reach it.
  static const drawIn = 0.3;

  /// Its frame for how far it's [rolled].
  static List<String> frameOf(double rolled) =>
      frames[(rolled / spinEvery).floor() % frames.length];

  final _sparkles = <_Sparkle>[];
  final _random = math.Random(7);
  BallMode _was = BallMode.lying;
  int _touchdowns = 0;
  bool _wasCharging = false;
  double _trail = 0, _draw = 0, _shakeIn = 0;

  /// Where it's shaken to, charging (coarse pixels).
  (int, int) _shake = (0, 0);

  /// Its sparkles just now (for tests).
  int get sparkles => _sparkles.length;

  @override
  void update(double dt) {
    _shakeIn -= dt;
    if (!ball.charging || still || ball.charge < shakeFrom) {
      _shake = (0, 0);
    } else if (_shakeIn <= 0) {
      _shakeIn = 1 / shakeRate;
      final most = ball.charge >= 1 ? 2 : 1;
      _shake = (
        _random.nextInt(2 * most + 1) - most,
        ball.charge >= 0.7 ? _random.nextInt(3) - 1 : 0,
      );
    }
    position = Vector2(
      TerrariumArt.snapCoarse(ball.at.dx + ball.shift - cols * px / 2) +
          _shake.$1 * px,
      TerrariumArt.snapCoarse(ball.at.dy - rows * px + px) + _shake.$2 * px,
    );
    priority = ball.height > airborne ? Depth.guide : Depth.of(ball.at.dy);
    final mode = ball.mode;
    if (!still) {
      if (mode == BallMode.floating && _was != BallMode.floating) {
        _burst(burstOf, magic: true);
      } else if (mode == BallMode.dropping && _was == BallMode.floating) {
        _burst(4, magic: false);
      }
      if (ball.touchdowns > _touchdowns) {
        // A puff of dust where it touches down.
        _dust(ball.mode == BallMode.shot && ball.power > 0.5 ? 6 : 4);
      }
      if (ball.charging) {
        // Sparks drawn in, quicker the fuller it is.
        _draw += dt * (4 + 30 * ball.charge);
        while (_draw >= 1) {
          _draw -= 1;
          final a = _random.nextDouble() * 2 * math.pi;
          final r = 14 + _random.nextDouble() * 8;
          final from = ui.Offset(math.sin(a), -math.cos(a)) * r;
          _sparkles.add(
            _Sparkle(
              ball.middle + from,
              -from / drawIn,
              magic: true,
              color: heatAt(ball.charge + 0.15),
              life: drawIn,
              falls: false,
            ),
          );
        }
      }
      if (_wasCharging && mode == BallMode.shot) {
        // Let go: a burst as hard as the throw.
        final count = 6 + (ball.power * 18).round();
        for (var i = 0; i < count; i++) {
          final a = i / count * 2 * math.pi + _random.nextDouble() * 0.4;
          final speed = 25 + 45 * ball.power * _random.nextDouble();
          _sparkles.add(
            _Sparkle(
              ball.middle,
              ui.Offset(math.sin(a), -math.cos(a)) * speed,
              magic: true,
              color: heatAt(ball.power * _random.nextDouble() + 0.2),
            ),
          );
        }
      }
      if (ball.magic) {
        final hard = mode == BallMode.shot ? ball.power : 0.0;
        _trail += dt * trailRate * (1 + 3 * hard);
        while (_trail >= 1) {
          _trail -= 1;
          _sparkles.add(
            _Sparkle(
              ball.middle +
                  ui.Offset(
                    (_random.nextDouble() - 0.5) * 10,
                    (_random.nextDouble() - 0.5) * 10,
                  ),
              ui.Offset(0, -6 - _random.nextDouble() * 6),
              magic: true,
              color: hard > 0.3
                  ? heatAt(hard * (0.5 + _random.nextDouble() * 0.5))
                  : null,
            ),
          );
        }
      }
    }
    _was = mode;
    _touchdowns = ball.touchdowns;
    _wasCharging = ball.charging;
    for (final s in _sparkles) {
      s
        ..age += dt
        ..at += s.velocity * dt;
      if (s.falls) s.velocity += ui.Offset(0, s.magic ? 4 : 120) * dt;
    }
    _sparkles.removeWhere((s) => s.age >= s.life);
  }

  /// Specks of dust kicked up off the moss either side of where it
  /// touched down.
  void _dust(int count) {
    for (var i = 0; i < count; i++) {
      final side = i.isEven ? 1.0 : -1.0;
      _sparkles.add(
        _Sparkle(
          ball.at + ui.Offset(side * 3, -1),
          ui.Offset(
            side * (10 + _random.nextDouble() * 16),
            -12 - _random.nextDouble() * 14,
          ),
          magic: false,
        ),
      );
    }
  }

  void _burst(int count, {required bool magic}) {
    for (var i = 0; i < count; i++) {
      final a = i / count * 2 * math.pi + _random.nextDouble() * 0.5;
      final speed = magic ? 30 + _random.nextDouble() * 20 : 8.0;
      _sparkles.add(
        _Sparkle(
          ball.middle,
          ui.Offset(math.sin(a), -math.cos(a).abs() * (magic ? 1 : -0.2)) *
              speed,
          magic: magic,
        ),
      );
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint()..isAntiAlias = false;
    // Its shadow on the moss, a coarse row under it, narrower and fainter
    // as it rises.
    final shrink = (ball.height / 6).floor().clamp(0, 2);
    final fade = (1 - ball.height / 80).clamp(0.4, 1.0);
    paint.color = Palette.ink0.withValues(alpha: 0.3 * fade);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        TerrariumArt.snapCoarse(-ball.shift) + (1 + shrink / 2).floor() * px,
        (rows - 1) * px,
        (cols - 2 - shrink) * px,
        px,
      ),
      paint,
    );
    final up = TerrariumArt.snapCoarse(ball.height);
    void dot(int x, int y, ui.Color c) {
      paint.color = c;
      canvas.drawRect(
        ui.Rect.fromLTWH(x * px, (y - 1) * px - up, px, px),
        paint,
      );
    }

    if (ball.charging) {
      // A glow hugging it, hotter as it charges, and round it the power
      // meter, its faint track filling clockwise from the top.
      final k = ball.charge, n = meterRing.length;
      final full = k >= 1;
      final flash = full && !still && (ball.fullFor * 12).floor().isEven;
      for (final (x, y) in halo) {
        dot(x, y, heatAt(k).withValues(alpha: 0.4 + 0.5 * k));
      }
      final lit = (k * n).ceil();
      for (var i = 0; i < n; i++) {
        final (x, y) = meterRing[i];
        dot(
          x,
          y,
          i < lit
              ? (flash ? Palette.cream3 : heatAt(i / (n - 1)))
              : Palette.cream3.withValues(alpha: 0.3),
        );
      }
      if (full) {
        // A second ring pulsing out round it.
        final pulse = still ? 0.6 : 0.35 + 0.35 * math.sin(ball.fullFor * 16);
        for (final (x, y) in outerRing) {
          dot(x, y, Palette.shell3.withValues(alpha: pulse));
        }
      }
    } else if (ball.magic) {
      final lit = still
          ? (ball.magicLeft * halo.length).ceil()
          : (ball.glowing ? halo.length : 0);
      for (var i = 0; i < lit; i++) {
        final (x, y) = halo[i];
        final outer = x < 0 || x >= cols || y < 0 || y >= rows;
        paint.color = (outer ? haloOuter : haloColor).withValues(
          alpha: outer ? 0.75 : 0.9,
        );
        canvas.drawRect(
          ui.Rect.fromLTWH(x * px, (y - 1) * px - up, px, px),
          paint,
        );
      }
    }
    final frame = frameOf(ball.rolled);
    final hot = ball.charging
        ? ball.charge
        : ball.mode == BallMode.shot
        ? ball.power * 0.8
        : 0.0;
    final palette = hot > 0 ? colorsAt(hot) : colors;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final color = palette[frame[y][x]];
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(
          ui.Rect.fromLTWH(x * px, (y - 1) * px - up, px, px),
          paint,
        );
      }
    }
    // Sparkles, on whole coarse pixels where they are.
    for (final s in _sparkles) {
      final left = 1 - s.age / sparkleLife;
      final left2 = 1 - s.age / s.life;
      paint.color =
          (s.color ??
                  (s.magic
                      ? (left > 0.5 ? Palette.cream3 : Palette.glow3)
                      : Palette.cream0))
              .withValues(alpha: left2.clamp(0.0, 1.0));
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(s.at.dx) - position.x,
          TerrariumArt.snapCoarse(s.at.dy) - position.y,
          px,
          px,
        ),
        paint,
      );
    }
  }
}

class _Sparkle {
  _Sparkle(
    this.at,
    this.velocity, {
    required this.magic,
    this.color,
    this.life = BallSprite.sparkleLife,
    this.falls = true,
  });
  ui.Offset at, velocity;
  final bool magic, falls;
  final ui.Color? color;
  final double life;
  double age = 0;
}
