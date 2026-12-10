import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart';

import '../../art/palette.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// The burner's pixels, top row first, in art pixels: a squat
/// plum-glazed incense burner full of ash, one stick standing in it.
/// `*` is the stick's burning tip ([Incense.ember]), `^` the grey ash
/// just above it, `|` the stick, `h` and `H` the ash it stands in, `l`,
/// `r`, `b` and `d` the glaze from its sunlit side and rim to its shade,
/// `g` a band of gold round it, `o` its outline. The foot is the bottom
/// row's middle: it stands on little feet.
final incenseRows = _incenseRows();

List<String> _incenseRows() {
  const burner = [
    '..........ooooooooo..........',
    '......ooooHHHH|HHHHoooo......',
    '....ooHHHHhhhh|hhhhHHHHoo....',
    '..ooHHhhhhhhhh|hhhhhhhhHHoo..',
    '.orrHhhhhhhhhhhhhhhhhhhhHrro.',
    'olrrrHHhhhhhhhhhhhhhhhHHrrrdo',
    'ollrrrrHHHhhhhhhhhhHHHrrrrddo',
    'olllrrrrrrrrrrrrrrrrrrrrrrddo',
    'ollrrrrrrrrrrrrrrrrrrrrrrrddo',
    'olbbbbbbbbbbbbbbbbbbbbbbbbbdo',
    'olgbggbggbggbggbggbggbggbgbdo',
    'olbbbbbbbbbbbbbbbbbbbbbbbbbdo',
    '.olbbbbbbbbbbbbbbbbbbbbbbbdo.',
    '.olbbbbbbbbbbbbbbbbbbbbbbbdo.',
    '..olbbbbbbbbbbbbbbbbbbbbbdo..',
    '...oodddddddddddddddddddoo...',
    '....ooooooooooooooooooooo....',
    '.....ooo.............ooo.....',
  ];
  const w = 29, middle = 14;
  String stick(String c) => '${'.' * middle}$c${'.' * (w - middle - 1)}';
  return [
    stick('^'),
    stick('*'),
    for (var i = 0; i < 26; i++) stick('|'),
    ...burner,
  ];
}

const _incenseColors = {
  '^': Palette.rock10,
  '|': Palette.bark3,
  'h': Palette.rock11,
  'H': Palette.rock8,
  'l': Palette.dusk4,
  'g': Palette.glow0,
  'r': Palette.dusk3,
  'b': Palette.dusk1,
  'd': Palette.dusk0,
  'o': Palette.ink0,
};

/// One bit of smoke, let go from the stick's tip at [born] (the layer's
/// clock) and rising from there.
class SmokeBit {
  SmokeBit({required this.born, required this.spread, required this.life});

  /// When it left the tip, on [Incense.clock].
  final double born;

  /// Which way it wanders from the plume as it thins (a unit-ish offset).
  final ui.Offset spread;

  /// Seconds it lasts.
  final double life;

  /// Its age, seconds: set only when it's drawn ([Incense.settle]), so a
  /// frame's update never touches every bit.
  double age = 0;
}

/// A stick of incense burning in the room's back left corner, on the
/// tatami beside the planter, as if whoever keeps the terrarium lit one
/// in the same room.
///
/// The burner is crisp pixels ([incenseRows]); its tip glows and
/// flickers softly. The smoke rises from the tip as a thin, still
/// thread, starts to sway into slow S-bends that climb with it, then
/// slows as it rises ([height]), levels off and drifts out sideways
/// across the room in front of the window ([across]), spreading into a
/// soft, wavy band that thins away. Each bit of smoke keeps the sway it
/// was let go with ([SmokeBit.born]), so the bends travel along the
/// plume like real smoke rather than the whole thread waving. It's drawn
/// in whole art pixels, each pixel once (the bits over it add up, never
/// past [thick]). A frame's update only lets new bits go and old ones
/// leave; where each is is worked out only when it's drawn.
///
/// It's in the room, behind the planter: over the window's sky and
/// birds, under everything in the planter. With Reduce Motion the tip
/// glows steadily and there's no smoke.
class Incense extends Component with HasGameReference<TerrariumGame> {
  /// [backdrop] is [backdropOf] the art (none: the smoke shows pale
  /// everywhere).
  Incense({math.Random? random, this.backdrop})
    : _random = random ?? math.Random(),
      super(priority: Depth.incense);

  final math.Random _random;

  /// Where the burner stands on the tatami, its back to the wall: its
  /// foot, in art pixels.
  static const foot = ui.Offset(-8, 184);

  /// The stick's burning tip: smoke comes from just above it.
  static ui.Offset get ember {
    final row = incenseRows.indexWhere((r) => r.contains('*'));
    final col = incenseRows[row].indexOf('*');
    return ui.Offset(
      foot.dx - (incenseRows.first.length ~/ 2) + col,
      foot.dy - incenseRows.length + row,
    );
  }

  /// Bits of smoke let go a second.
  static const rate = 40.0;

  /// About how long a bit lasts, seconds (each its own, within [lifeJitter]).
  static const life = 34.0;
  static const lifeJitter = 3.0;

  /// How high the smoke climbs, art pixels, and how quickly it slows
  /// (seconds): it rises fast off the tip and levels off.
  static const height = 108.0;
  static const slowing = 7.0;

  /// Art pixels a second it drifts sideways once it's going, and how
  /// long it takes to get going.
  static const across = 9.0;
  static const acrossFrom = 6.0;

  /// The thread rises straight for about this long before it sways.
  static const still = 1.2;

  /// How far the bends swing at most, art pixels, and how slowly they
  /// come (radians a second of the tip's sway): the long one and a
  /// quicker ripple on it. Drifting sideways, the band waves up and down
  /// ([billow]).
  static const sway = 6.0;
  static const swayRate = 0.55;
  static const ripple = 2.0;
  static const rippleRate = 1.7;
  static const billow = 5.0;

  /// How far a bit wanders from the plume by the end, art pixels, and how
  /// big it grows (a radius): the thread spreads into a soft band.
  static const fray = 14.0;
  static const puff = 4.0;

  /// How much a pixel of smoke shows, at most, and how much one bit adds
  /// at the tip.
  static const thick = 0.85;
  static const dense = 0.7;

  /// The smoke's colors: like real smoke, it shows grey against
  /// something light and warm behind it (the shoji's paper) and pale
  /// against anything else (the wood, the sky). Which is behind a pixel is
  /// [lightBehind], read from the art at load.
  static const onLight = Palette.rock6;
  static const onDark = Palette.rock12;

  /// How bright (0 to 1) what's behind a pixel must be for the smoke to
  /// show grey on it (and warm: never the blue sky).
  static const lightFrom = 0.72;

  /// Where the smoke can be (and [lightBehind] knows what's behind it),
  /// in art pixels.
  static const area = ui.Rect.fromLTRB(-40, 0, 340, 200);
  static final _w = area.width.toInt(), _h = area.height.toInt();

  /// [backdropOf] the art: which pixels behind the smoke are light.
  final Uint8List? backdrop;
  final _shows = Float32List(_w * _h);

  /// The layer's clock, seconds.
  double clock = 0;

  final bits = <SmokeBit>[];
  double _owed = 0;

  /// The ember's brightness now, 0 to 1 (flickering), and where it's
  /// heading.
  double glow = 0.8;
  double _glowTo = 0.8;

  /// Which pixels of [area] are light behind the smoke (1) or not (0),
  /// from the art's pixels ([art], raw RGBA, [artWidth] wide): light and
  /// warm, like the shoji's paper. Left of the art, where the room shows,
  /// the wall is shoji paper too, so it's light.
  static Uint8List backdropOf(Uint8List art, int artWidth) {
    final artHeight = art.length ~/ (artWidth * 4);
    final out = Uint8List(_w * _h);
    for (var j = 0; j < _h; j++) {
      for (var i = 0; i < _w; i++) {
        final x = area.left.toInt() + i, y = area.top.toInt() + j;
        if (x < 0) {
          out[j * _w + i] = 1;
          continue;
        }
        if (y < 0 || x >= artWidth || y >= artHeight) continue;
        final at = (y * artWidth + x) * 4;
        final luma =
            (0.299 * art[at] + 0.587 * art[at + 1] + 0.114 * art[at + 2]) / 255;
        final warm = art[at] >= art[at + 2];
        out[j * _w + i] = luma >= lightFrom && warm ? 1 : 0;
      }
    }
    return out;
  }

  /// Whether what's behind art pixel ([x], [y]) is light.
  bool lightBehind(int x, int y) {
    final b = backdrop;
    if (b == null || !area.contains(ui.Offset(x + 0.5, y + 0.5))) {
      return false;
    }
    return b[(y - area.top.toInt()) * _w + x - area.left.toInt()] == 1;
  }

  @override
  void update(double dt) {
    final r = _random;
    if (game.reduceMotion) {
      bits.clear();
      glow = 0.8;
      return;
    }
    clock += dt;
    if (r.nextDouble() < 2.5 * dt) _glowTo = 0.55 + r.nextDouble() * 0.45;
    glow += (_glowTo - glow) * math.min(1, 6 * dt);

    // Bits leave in about the order they came: drop the long gone.
    const oldest = life + lifeJitter;
    while (bits.isNotEmpty && clock - bits.first.born >= oldest) {
      bits.removeAt(0);
    }

    _owed += rate * dt;
    while (_owed >= 1) {
      _owed -= 1;
      final a = r.nextDouble() * 2 * math.pi;
      final m = math.sqrt(r.nextDouble());
      bits.add(
        SmokeBit(
          born: clock,
          spread: ui.Offset(math.cos(a) * m, math.sin(a) * m),
          life: life + (r.nextDouble() * 2 - 1) * lifeJitter,
        ),
      );
    }
  }

  /// How far along its life a bit is, 0 to 1.
  static double progress(SmokeBit b) => (b.age / life).clamp(0.0, 1.0);

  /// How high a bit [age] seconds old has risen over the tip: fast off
  /// it, then slowing, so the smoke levels off.
  static double riseAt(double age) => height * (1 - math.exp(-age / slowing));

  /// How far a bit [age] seconds old has drifted sideways: hardly at
  /// first, then steadily at [across].
  static double acrossAt(double age) =>
      across * (age - acrossFrom * (1 - math.exp(-age / acrossFrom)));

  /// Where a bit of smoke is, in art pixels.
  static ui.Offset positionOf(SmokeBit b) {
    final a = b.age;
    final k = progress(b);
    // Straight up at first; the sway grows in after [still].
    final grow = _smooth(((a - still) / 5).clamp(0.0, 1.0));
    // Levelled off and drifting, the bends wave up and down instead.
    final level = _smooth(((a - 6) / 8).clamp(0.0, 1.0));
    final t = b.born;
    final bend =
        sway * grow * math.sin(swayRate * t) +
        ripple * grow * math.sin(rippleRate * t + 1.3) +
        0.25 * math.sin(4.1 * t) * (1 - grow);
    final wave = billow * level * math.sin(0.45 * t + 0.35 * a);
    final x = ember.dx + 0.5 + bend * (1 - level) + acrossAt(a);
    final y = ember.dy - 1 - riseAt(a) + wave + bend * 0.3 * level;
    final f = fray * math.pow(k, 1.2);
    return ui.Offset(x + b.spread.dx * f, y + b.spread.dy * f * 0.6);
  }

  /// How much one bit adds where it is: fading in off the tip, then
  /// thinning out as it spreads and fades.
  static double densityOf(SmokeBit b) {
    final fadeIn = math.min(1.0, b.age / 0.25);
    final k = (b.age / b.life).clamp(0.0, 1.0);
    return dense * fadeIn * math.pow(1 - k, 0.9) / (1 + 0.8 * k);
  }

  /// How big a bit is: a pixel at the tip, a little round puff later.
  static int radiusOf(SmokeBit b) => (puff * progress(b)).floor();

  static double _smooth(double x) => x * x * (3 - 2 * x);

  /// Brings every bit's [SmokeBit.age] up to now.
  void settle() {
    for (final b in bits) {
      b.age = clock - b.born;
    }
  }

  /// Every pixel of smoke now and how much it shows (0 for none), row by
  /// row over [area].
  Float32List pixels() {
    settle();
    final out = _shows..fillRange(0, _shows.length, 0);
    final left = area.left.toInt(), top = area.top.toInt();
    for (final b in bits) {
      final d = densityOf(b);
      if (b.age >= b.life || d <= 0.004) continue;
      final p = positionOf(b);
      final cx = p.dx.floor() - left, cy = p.dy.floor() - top;
      final r = radiusOf(b);
      for (var j = -r; j <= r; j++) {
        for (var i = -r; i <= r; i++) {
          final dd = i * i + j * j;
          if (dd > r * r + r) continue;
          final x = cx + i, y = cy + j;
          if (x < 0 || y < 0 || x >= _w || y >= _h) continue;
          // Softer toward a puff's edge.
          final e = r == 0 ? d : d * (1 - 0.5 * dd / (r * r + r));
          final at = y * _w + x;
          // Bits over one pixel add up like layers of haze.
          out[at] = math.min(thick, 1 - (1 - out[at]) * (1 - e));
        }
      }
    }
    return out;
  }

  /// Smoke is drawn in this many steps of how much it shows, a batch of
  /// pixels each.
  static const _steps = 12;

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint()..isAntiAlias = false;
    final left = foot.dx - incenseRows.first.length ~/ 2;
    final top = foot.dy - incenseRows.length;

    // A faint shadow on the mat, down and right of the burner.
    paint.color = Palette.chitin0.withValues(alpha: 0.2);
    canvas.drawRect(ui.Rect.fromLTWH(left + 5, foot.dy, 25, 1), paint);

    for (var j = 0; j < incenseRows.length; j++) {
      final row = incenseRows[j];
      for (var i = 0; i < row.length; i++) {
        final c = row[i];
        final color = c == '*' ? _emberColor : _incenseColors[c];
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(ui.Rect.fromLTWH(left + i, top + j, 1, 1), paint);
      }
    }

    // The tip's soft glow.
    canvas.drawCircle(
      ember.translate(0.5, 0.5),
      3,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 1.5)
        ..color = Palette.glow2.withValues(alpha: 0.3 + 0.35 * glow),
    );

    if (game.reduceMotion) return;
    final shows = pixels();
    final batches = List.generate(2 * _steps, (_) => <double>[]);
    final ax = area.left.toInt(), ay = area.top.toInt();
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final s = shows[y * _w + x];
        if (s <= 0.01) continue;
        final step = math.min(_steps - 1, (s / thick * _steps).floor());
        final light = lightBehind(x + ax, y + ay) ? _steps : 0;
        batches[light + step].addAll([x + ax + 0.5, y + ay + 0.5]);
      }
    }
    final dots = ui.Paint()
      ..isAntiAlias = false
      ..strokeWidth = 1
      ..strokeCap = ui.StrokeCap.square;
    for (var i = 0; i < batches.length; i++) {
      if (batches[i].isEmpty) continue;
      final step = i % _steps;
      dots.color = (i >= _steps ? onLight : onDark).withValues(
        alpha: (step + 0.5) / _steps * thick,
      );
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(batches[i]),
        dots,
      );
    }
  }

  ui.Color get _emberColor => glow > 0.78
      ? Palette.glow3
      : glow > 0.62
      ? Palette.shell4
      : Palette.shell3;
}
