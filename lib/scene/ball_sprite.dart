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
/// pixel at a time ([Ball.magicLeft]). Pixel art on whole coarse pixels in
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

  /// Its frame for how far it's [rolled].
  static List<String> frameOf(double rolled) =>
      frames[(rolled / spinEvery).floor() % frames.length];

  final _sparkles = <_Sparkle>[];
  final _random = math.Random(7);
  BallMode _was = BallMode.lying;
  double _trail = 0;

  /// Its sparkles just now (for tests).
  int get sparkles => _sparkles.length;

  @override
  void update(double dt) {
    position = Vector2(
      TerrariumArt.snapCoarse(ball.at.dx + ball.shift - cols * px / 2),
      TerrariumArt.snapCoarse(ball.at.dy - rows * px + px),
    );
    priority = ball.height > airborne ? Depth.guide : Depth.of(ball.at.dy);
    final mode = ball.mode;
    if (!still) {
      if (mode == BallMode.floating && _was != BallMode.floating) {
        _burst(burstOf, magic: true);
      } else if (mode == BallMode.dropping && _was == BallMode.floating) {
        _burst(4, magic: false);
      }
      if (ball.magic) {
        _trail += dt * trailRate;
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
            ),
          );
        }
      }
    }
    _was = mode;
    for (final s in _sparkles) {
      s
        ..age += dt
        ..at += s.velocity * dt
        ..velocity += ui.Offset(0, s.magic ? 4 : 120) * dt;
    }
    _sparkles.removeWhere((s) => s.age >= sparkleLife);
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
    // Its halo, while it has its magic.
    if (ball.magic) {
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
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final color = colors[frame[y][x]];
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
      paint.color =
          (s.magic
                  ? (left > 0.5 ? Palette.cream3 : Palette.glow3)
                  : Palette.cream0)
              .withValues(alpha: left.clamp(0.0, 1.0));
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
  _Sparkle(this.at, this.velocity, {required this.magic});
  ui.Offset at, velocity;
  final bool magic;
  double age = 0;
}
