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
  SteamWisp({
    required this.phase,
    required this.side,
    required this.curl,
    this.strength = 1,
  });

  /// Where its curl starts, radians.
  final double phase;

  /// Coarse pixels off the cup's middle it rises from.
  final double side;

  /// How wide it curls at the top, fine pixels.
  final double curl;

  /// How warm the tea was when it set off, 0 to 1: steam off cooling tea
  /// is fainter.
  final double strength;

  double age = 0;
}

/// Where the cup of tea is in its round ([Teacup.time]).
enum TeaTime {
  /// No cup on the sill.
  away,

  /// A hand is setting it down, then letting go.
  bringing,

  /// On the sill and steaming, less as it cools ([Teacup.warmth]).
  hot,

  /// On the sill, gone cold: no steam.
  cold,

  /// A hand is taking it away.
  clearing,
}

/// A cup of tea on the window's sill, at its left end, brought now and
/// then by someone just out of sight: a hand in a soft rose sleeve
/// reaches in from the left and sets it down ([bringing]), it steams a
/// while, the steam thinning as it cools ([hotFor], [coolFor]), sits cold
/// a while ([coldFor]), and the same hand takes it away ([clearing]),
/// back after a while ([awayFor]). Its steam curls up every few seconds
/// ([every]), leaning with the breeze ([Breeze.gustAt] and its breath).
/// On a day with a candle ([WindowDay.candle]: the night) a little candle
/// stands beside where it goes, its flame flickering in a warm glow,
/// fading in and out with the day.
///
/// Unlit palette pixels, the cup and hand drawn as anime is on fine
/// pixels ([cup], [holding], [letGo]), the candle on whole coarse pixels
/// ([candle]); the candle's glow is soft. Over the window's view,
/// under the ground band. With Reduce Motion the cup comes and goes at
/// once, without the hand, one wisp hangs still while it's hot and the
/// flame holds steady.
class Teacup extends Component with HasGameReference<TerrariumGame> {
  Teacup({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.sill) {
    _wait = _between(first);
    _length = _between(firstAway);
  }

  final math.Random _random;

  /// The cup on its saucer, fine pixels, drawn as anime is: white
  /// porcelain cel shaded in cool lavender, a gold rim, a sakura on its
  /// side and a glint on the tea. `o` line, `w` `W` porcelain, `b` `B`
  /// its shade, `g` gold, `t` `T` `h` tea, `p` `P` the blossom.
  static const cup = [
    '.......oooooooooooooooo.............',
    '....oooggggggggggggggggooo..........',
    '..ooggooooooooooooooooggggoo........',
    '.oggottttttttttttttttttogggo........',
    '.oggotTThhTTtttttttttttogggo........',
    '.ogggoottttttttttttttooggggo........',
    '..oggggoooooooooooooogggggoooooo....',
    '..owwggggggggggggggggggggWoWWWbbo...',
    '..owwWWWWWWWWWWWWWWWWWWWbboooooBo...',
    '...owwWWWWWWWWpWWWWWWWWbbo....oBo...',
    '...owwWWWWWWpPpPpWWWWWWbbo....oBo...',
    '....owWWWWWWWpgpWWWWWWbbBo...obBo...',
    '....owwWWWWWWpWpWWWWWWbBo..oobBo....',
    '.....owWWWWWWWWWWWWWWbbBooobbBo.....',
    '.....owwWWWWWWWWWWWWbbBBooBBoo......',
    '..oooooowWWWWWWWWWWbbBBooooo........',
    '.oWWWWWooowWWWWWWbbBBoooWWWbbo......',
    'oWwwWWWWWWooooooooooooWWWWWbbBo.....',
    'oWwWWWWWWWWWWWWWWWWWWWWWWWbbbBo.....',
    '.obbWWWWWWWWWWWWWWWWWWWWWbbBBo......',
    '..obbbbWWWWWWWWWWWWWWWbbbBBoo.......',
    '...ooobbbbbbbbbbbbbbbbbBBoo.........',
    '......oooooooooooooooooooo..........',
  ];

  /// The cup's size, fine pixels.
  static Size get size =>
      Size(cup.first.length.toDouble(), cup.length.toDouble());

  static const _cupColors = {
    'o': Palette.chitin2,
    'w': Palette.room105,
    'W': Palette.room104,
    'b': Palette.room90,
    'B': Palette.room77,
    'g': Palette.bark15,
    't': Palette.bark9,
    'T': Palette.bark12,
    'h': Palette.bark16,
    'p': Palette.blush0,
    'P': Palette.rose8,
  };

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
  static Offset get mouth => at + const Offset(14, 4);

  /// Seconds before the first cup comes, and between one being taken
  /// away and the next.
  static const firstAway = (20.0, 60.0);
  static const awayFor = (180.0, 420.0);

  /// Seconds it steams fully once set down, then over which its steam
  /// thins away as it cools.
  static const hotFor = 75.0;
  static const coolFor = 45.0;

  /// Seconds it sits cold before it's cleared.
  static const coldFor = (60.0, 150.0);

  /// The hand's moves bringing it, seconds: reaching in with it, setting
  /// it down, letting go and drawing back.
  static const reachIn = 2.2;
  static const letGoAt = 2.7;
  static const bringing = 4.2;

  /// Taking it: reaching in open, taking hold, drawing back with it.
  static const takeHoldAt = 1.6;
  static const liftAt = 2.1;
  static const clearing = 4.3;

  /// How far off to the left the hand starts and ends, fine pixels (past
  /// the screen's edge), and how high it lifts the cup on the way.
  static const offLeft = 120.0;
  static const lift = 3.0;

  /// Where the folds in her sleeve are, fine pixels back from its cuff.
  static const folds = [11, 27, 36, 58, 77, 90, 109];

  /// The hand holding the saucer by its rim and opening to let go, fine
  /// pixels, drawn as anime is (cel shaded, a soft warm line, pink at the
  /// fingertips), its sleeve running on off to the left (its first
  /// column, repeated): `k` line, `l` `s` `S` skin, `n` fingertips, `r`
  /// `R` the cardigan's sleeve, `c` `C` her blouse's cuff.
  static const holding = [
    '..............................',
    '..............................',
    'rrrrrrrrrr.....kkkkk..........',
    'rrrrrrrrrcck.kklllllkk........',
    'rrrrrrrrrcCckllsssssllkkkkk...',
    'RrrrrrrrrcCcklssssssssssllllk.',
    'RRrrrrrrrcCcksssssssSSkkkkkknk',
    'RRRrrrrrrcCcksssssSSk.........',
    'RRRRrrrrrcCckSsssssSkklllllllk',
    'RRRRRrrrrcCckSSssssSlsssssssnk',
    'RRRRRRrrrcCck.kSsssSkkkkkkkkk.',
    'RRRRRRRrrcCck..kSssSlssssssnk.',
    'RRRRRRRRrcck....kSSSkkkkkkkk..',
    'RRRRRRRRRk.......kkk..........',
    '..............................',
  ];
  static const letGo = [
    '..............................',
    '..............................',
    'rrrrrrrrrr.....kkkkk..........',
    'rrrrrrrrrcck.kklllllkkkk......',
    'rrrrrrrrrcCckllssssssslllkkk..',
    'RrrrrrrrrcCcklssssssssssssslk.',
    'RRrrrrrrrcCcksssssssssSSkkknk.',
    'RRRrrrrrrcCcksssssssSSkllllllk',
    'RRRRrrrrrcCckSsssssSkssssssnnk',
    'RRRRRrrrrcCckSSsssSkkkkkkkkkk.',
    'RRRRRRrrrcCck.kSSssSllssssnk..',
    'RRRRRRRrrcCck..kSSSSkkkkkkk...',
    'RRRRRRRRrcck....kkkk..........',
    'RRRRRRRRRk....................',
    '..............................',
  ];

  /// Where the hand's top left is, off the cup's top left, while it holds
  /// it: its fingers round the saucer's left rim. Open, it sits
  /// [openBack] further left, its fingertips just off the rim.
  static const grip = Offset(-26, 8);
  static const openBack = 7.0;

  static const _handColors = {
    'k': Palette.chitin3,
    'l': Palette.room104,
    's': Palette.blush2,
    'S': Palette.blush1,
    'n': Palette.blush0,
    'r': Palette.rose2,
    'R': Palette.rose0,
    'c': Palette.room105,
    'C': Palette.room90,
  };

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

  late final Image _cup, _holding, _letGo;

  @override
  Future<void> onLoad() async {
    _cup = _bake(cup, _cupColors);
    _holding = _bake(holding, _handColors);
    _letGo = _bake(letGo, _handColors);
  }

  /// Rows of pixel art as an image, a fine pixel each.
  static Image _bake(List<String> rows, Map<String, Color> colors) {
    final rec = PictureRecorder();
    final canvas = Canvas(rec);
    final paint = Paint()..isAntiAlias = false;
    for (final (y, row) in rows.indexed) {
      for (var x = 0; x < row.length; x++) {
        final c = colors[row[x]];
        if (c == null) continue;
        paint.color = c;
        canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), paint);
      }
    }
    return rec.endRecording().toImageSync(rows.first.length, rows.length);
  }

  final wisps = <SteamWisp>[];
  late double _wait;
  double _lean = 0;
  double _time = 0;

  TeaTime _now = TeaTime.away;
  double _in = 0;
  late double _length;

  /// Where the cup is in its round.
  TeaTime get time => _now;

  /// Seconds since that began.
  double get timeIn => _in;

  void _go(TeaTime next) {
    _now = next;
    _in = 0;
    _length = switch (next) {
      TeaTime.away => _between(awayFor),
      TeaTime.bringing => bringing,
      TeaTime.hot => hotFor + coolFor,
      TeaTime.cold => _between(coldFor),
      TeaTime.clearing => clearing,
    };
    if (next == TeaTime.hot) _wait = _between(first);
    if (next == TeaTime.away) wisps.clear();
  }

  /// Has a cup brought now (for tests).
  void bring() => _go(TeaTime.bringing);

  /// Puts a hot cup on the sill now, without the hand (for tests).
  void serve() => _go(TeaTime.hot);

  /// Has the cup cleared now (for tests).
  void clear() => _go(TeaTime.clearing);

  /// How warm the tea is, 0 to 1: full while it steams, then down to
  /// nothing over [coolFor], and none when it's cold or gone.
  double get warmth {
    if (_now != TeaTime.hot) return 0;
    if (_in < hotFor) return 1;
    return (1 - (_in - hotFor) / coolFor).clamp(0, 1);
  }

  static double _ease(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  /// Where the cup's top left is now, fine pixels, or null with none on
  /// the sill.
  Offset? get cupAt {
    switch (_now) {
      case TeaTime.away:
        return null;
      case TeaTime.hot || TeaTime.cold:
        return at;
      case TeaTime.bringing:
        final p = _ease(_in / reachIn);
        return at +
            Offset(
              -offLeft * (1 - p),
              -lift * math.sin(math.pi * math.min(1, _in / reachIn)),
            );
      case TeaTime.clearing:
        final p = _ease((_in - liftAt) / (clearing - liftAt));
        return at +
            Offset(
              -offLeft * p,
              -lift * math.sin(math.pi * math.min(1, p * 1.5)),
            );
    }
  }

  /// The hand now: its top left, fine pixels, and whether it's holding
  /// the cup; null when there's none in sight.
  (Offset, bool)? get hand {
    final cup = cupAt;
    switch (_now) {
      case TeaTime.away || TeaTime.hot || TeaTime.cold:
        return null;
      case TeaTime.bringing:
        if (_in < letGoAt) return (cup! + grip, true);
        final back = _ease((_in - letGoAt) / (bringing - letGoAt));
        return (at + grip - Offset(openBack + offLeft * back, 0), false);
      case TeaTime.clearing:
        if (_in >= takeHoldAt) return (cup! + grip, true);
        final p = _ease(_in / takeHoldAt);
        return (at + grip - Offset(openBack + offLeft * (1 - p), 0), false);
    }
  }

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
      strength: math.sqrt(warmth),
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
    _in += dt;
    final still = game.reduceMotion;
    // Without motion the hand never shows: the cup is just there, or not.
    if (still && (_now == TeaTime.bringing || _now == TeaTime.clearing)) {
      _in = _length;
    }
    if (_in >= _length) {
      _go(switch (_now) {
        TeaTime.away => TeaTime.bringing,
        TeaTime.bringing => TeaTime.hot,
        TeaTime.hot => TeaTime.cold,
        TeaTime.cold => TeaTime.clearing,
        TeaTime.clearing => TeaTime.away,
      });
    }
    if (still) {
      _lean = 0;
      final steaming = warmth > 0;
      if (!steaming) {
        wisps.clear();
      } else if (wisps.length != 1) {
        wisps
          ..clear()
          ..add(SteamWisp(phase: 1, side: 0, curl: 3)..age = life * 0.45);
      }
      return;
    }
    final goal = _wind * leanMost;
    _lean += (goal - _lean) * math.min(1, leanFollow * dt);
    // Cooling tea steams less often, and stops.
    final warm = warmth;
    if (warm > 0.05) {
      _wait -= dt * warm;
      if (_wait <= 0) {
        _wait = _between(every);
        send();
      }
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
          w.strength *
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
    final cup = cupAt;
    if (cup != null) {
      canvas.drawImage(
        _cup,
        Offset(cup.dx.roundToDouble(), cup.dy.roundToDouble()),
        Paint()..filterQuality = FilterQuality.none,
      );
    }
    if (hand case (final where, final holds)) {
      _renderHand(canvas, paint, where, holds ? holding : letGo);
    }
    for (final w in wisps) {
      for (final MapEntry(key: (x, y), value: a) in pixelsOf(w).entries) {
        paint.color = Palette.cream3.withValues(alpha: a);
        canvas.drawRect(Rect.fromLTWH(x * px, y * px, px, px), paint);
      }
    }
  }

  /// The hand on whole fine pixels, its sleeve run on past the screen's
  /// left edge.
  void _renderHand(Canvas canvas, Paint paint, Offset where, List<String> art) {
    final x0 = where.dx.roundToDouble();
    final y0 = where.dy.roundToDouble();
    for (final (y, row) in art.indexed) {
      final sleeve = _handColors[row[0]];
      if (sleeve != null) {
        paint.color = sleeve;
        canvas.drawRect(Rect.fromLTWH(x0 - offLeft, y0 + y, offLeft, 1), paint);
        // Soft folds in the knit, slanting back toward the elbow.
        if (row[0] != 'o' && y > 2 && y < art.length - 3) {
          paint.color = row[0] == 'r' ? Palette.rose0 : Palette.chitin3;
          for (final f in folds) {
            canvas.drawRect(
              Rect.fromLTWH(x0 - f - (y ~/ 3), y0 + y, 1, 1),
              paint,
            );
          }
        }
      }
    }
    canvas.drawImage(
      identical(art, holding) ? _holding : _letGo,
      Offset(x0, y0),
      Paint()..filterQuality = FilterQuality.none,
    );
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
