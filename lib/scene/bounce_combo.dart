import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/bounce.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'grown_finale.dart';

/// The trampoline's combo (`TerrariumGame.bounceCombo`): what a good tap
/// on a bouncing bug looks like, growing with the streak, so it's plain
/// when a tap lands, that three in a row make a flip and that the streak
/// climbs on from there, a trick every three.
///
/// Over the bug's head, a pip per good tap in a row ([pips]), lit gold as
/// each lands with a little flash ([popFor]), fizzling out with dull specks
/// when the streak's lost ([lose]). Each good tap ([good]) rings out over
/// the leaf, a cream ring for the first, a gold one wider for the second,
/// and flings up sparks, more each time ([ringReach], [sparksOf]). A bounce
/// sent up by two in a row trails sparkles ([trailEvery]); the flip's tap
/// flashes the leaf and throws a burst of sparks, a gold sunburst turns
/// behind it as it spins ([raysOf]) and it trails gold, and landing it
/// ([landed]) throws confetti. Once a streak has had a trick, every
/// bounce of it trails gold till it's lost. A perfect tap ([good]'s `perfect`) lights
/// its pip gold all round, rings twice and flings more sparks
/// ([perfectSparks]). Each trick earned is a gold star over the pips
/// ([stars]), which start over for the next; a later trick's ring, sparks,
/// sunburst and confetti are bigger by its tier ([tierReach],
/// [tierSparks], [tierRays], [tierConfetti]). Whole coarse pixels in
/// palette colors, over the ground ([Depth.guide]). With Reduce Motion
/// taps do nothing, so none of it shows.
class BounceCombo extends Component {
  BounceCombo(this._random) : super(priority: Depth.guide);

  final math.Random _random;

  /// The bug on the trampoline, set each frame (null: nobody's on it).
  CritterSprite? bouncer;

  /// The leaf's middle, where taps ring out from.
  ui.Offset leaf = ui.Offset.zero;

  static const double px = TerrariumArt.coarse * 1.0;

  /// The pips: how far apart (coarse pixels, middle to middle) and how far
  /// over the bug's head; a pip just lit flashes for [popFor].
  static const pipGap = 4, pipsAbove = 5.0, popFor = 0.28;

  /// Each good tap's ring: how wide it gets by its level, and how long.
  static const ringReach = [0.0, 16.0, 24.0, 34.0];
  static const ringLife = 0.42;

  /// Sparks flung up by a good tap, by its level, how fast, how hard they
  /// fall back and how long they last.
  static const sparksOf = [0, 6, 12, 22];
  static const sparkSpeed = (30.0, 90.0);
  static const gravity = 150.0, sparkLife = 0.7;

  /// A bounce sent up by two or more in a row trails a sparkle every
  /// [trailEvery] seconds, each lasting [trailLife].
  static const trailEvery = 0.045, trailLife = 0.45;

  /// The flip's sunburst: its rays by count, reach (art pixels), and how
  /// fast it turns.
  static const raysOf = 8, raysReach = 26.0, raysTurn = 2.2;

  /// The landing ring: while a press would be on the beat (from
  /// [Bounce.goodFrom] of the way down) a ring closes in on where it'll
  /// touch down, from [aimFrom] across to [aimTo] as it lands.
  static const aimFrom = 18.0, aimTo = 5.0;

  /// The flip's flash over the leaf, and how long the confetti lasts.
  static const flashFor = 0.25, confettiLife = 2.4, confettiCount = 26;

  /// A perfect tap's extra sparks; and what a trick adds a tier after the
  /// first: to its ring's reach, its sparks, its sunburst's reach and the
  /// confetti when it lands.
  static const perfectSparks = 5;
  static const tierReach = 5.0, tierSparks = 6, tierRays = 4.0;
  static const tierConfetti = 8;

  /// The stars, one a trick earned: how far over the pips (coarse pixels)
  /// and how far apart.
  static const starsAbove = 4, starGap = 4;

  static const sparkColors = [
    Palette.cream3,
    Palette.glow3,
    Palette.cream2,
    Palette.blush1,
  ];
  static const goldColors = [Palette.glow3, Palette.glow2, Palette.cream3];

  double _time = 0;
  int _lit = 0, _stars = 0;
  final List<bool> _perfect = List.filled(Bounce.streakForFlip, false);
  double? _poppedAt;
  double? _flashAt;

  /// Where a landing's flash is (null: under the bug).
  ui.Offset? _flashWhere;
  double _trailClock = 0;

  final List<_Ring> _rings = [];
  final List<_Spark> _sparks = [];
  final List<_Spark> _trail = [];
  final List<_Spark> _fizz = [];
  final List<(ui.Offset, double, List<Confetti>)> _confetti = [];

  /// Pips lit now, and how many of them by a perfect tap.
  int get lit => _lit;
  int get perfects => _perfect.take(_lit).where((p) => p).length;

  /// Stars showing: the tricks earned this go.
  int get stars => _stars;

  /// How much bigger the trick in the air's effects are: its tiers past
  /// the first.
  int get _tierOver => math.max(0, (bouncer?.wander.bouncing?.tier ?? 1) - 1);

  /// Whether anything's showing (tests).
  bool get busy =>
      _rings.isNotEmpty ||
      _sparks.isNotEmpty ||
      _trail.isNotEmpty ||
      _fizz.isNotEmpty ||
      _confetti.isNotEmpty;

  /// Whether the sunburst shows: the bug is mid-flip.
  bool get raying => bouncer?.wander.bouncing?.spinning ?? false;

  /// The landing ring now: where on the leaf it closes in on and how far
  /// closed it is, 0 to 1 (null: none, it isn't coming down on the leaf
  /// or its run is over).
  (ui.Offset, double)? get aim {
    final bounce = bouncer?.wander.bouncing;
    if (bounce == null || bounce.ending || bounce.landing) return null;
    final k = bounce.airShare;
    if (k < Bounce.goodFrom || bounce.flyingOff) return null;
    return (
      leaf + ui.Offset(bounce.lane * Bounce.laneGap, 0),
      (k - Bounce.goodFrom) / (1 - Bounce.goodFrom),
    );
  }

  /// The pips' middles now: over the bug's head.
  List<ui.Offset> get pipsAt {
    final b = bouncer;
    if (b == null) return const [];
    const n = Bounce.streakForFlip;
    final y = TerrariumArt.snapCoarse(b.topLeft.dy - pipsAbove);
    final middle = TerrariumArt.snapCoarse(b.at.dx);
    return [
      for (var i = 0; i < n; i++)
        ui.Offset(middle + (i - (n - 1) / 2) * pipGap * px, y),
    ];
  }

  /// What a bounce reported ([Bounce.takeEvents]); a flip landed lands
  /// [at] the bug's feet, on the moss beside the trampoline.
  void play(BounceEvent e, {ui.Offset? at}) {
    switch (e.kind) {
      case BounceEventKind.good:
        good(e.level, tier: e.tier, perfect: e.perfect);
      case BounceEventKind.beat || BounceEventKind.miss:
        break;
      case BounceEventKind.lost:
        lose();
      case BounceEventKind.landed:
        landed(at: at, tier: e.tier);
    }
  }

  /// A good tap, [level] in a row since the last trick (the last makes
  /// one, the [tier]th), [perfect] if it came right on the landing.
  void good(int level, {int tier = 0, bool perfect = false}) {
    _lit = level;
    _perfect[(level - 1).clamp(0, _perfect.length - 1)] = perfect;
    _poppedAt = _time;
    final at = _feet;
    final trick = level >= Bounce.streakForFlip;
    final over = trick ? math.max(0, tier - 1) : 0;
    _stars = tier;
    _rings.add(_Ring(at, _time, level, over * tierReach));
    if (trick) {
      _rings.add(_Ring(at, _time + 0.08, level - 1, over * tierReach));
      _flashAt = _time;
      _flashWhere = null;
    } else if (perfect) {
      _rings.add(_Ring(at, _time + 0.06, level + 1));
    }
    final count =
        sparksOf[level.clamp(0, sparksOf.length - 1)] +
        over * tierSparks +
        (perfect ? perfectSparks : 0);
    for (var i = 0; i < count; i++) {
      final way = -math.pi * (0.06 + 0.88 * (i + _random.nextDouble()) / count);
      final speed =
          sparkSpeed.$1 +
          _random.nextDouble() *
              (sparkSpeed.$2 - sparkSpeed.$1) *
              (0.7 + 0.15 * level);
      final colors = level >= 2 || perfect ? goldColors : sparkColors;
      _sparks.add(
        _Spark(
          at,
          ui.Offset(math.cos(way) * speed, math.sin(way) * speed),
          _time,
          colors[i % colors.length],
          sparkLife,
        ),
      );
    }
  }

  /// The streak lost: the lit pips fizzle out with dull specks.
  void lose() {
    final pips = pipsAt;
    for (var i = 0; i < _lit && i < pips.length; i++) {
      for (var j = 0; j < 2; j++) {
        _fizz.add(
          _Spark(
            pips[i],
            ui.Offset((j == 0 ? -1 : 1) * (6 + 8 * _random.nextDouble()), -10),
            _time,
            j == 0 ? Palette.cream0 : Palette.ink0,
            0.4,
          ),
        );
      }
    }
    _lit = 0;
    _poppedAt = null;
  }

  /// Dust kicked out to both sides as a flip sticks its landing: how
  /// many specks, how fast and how long they last.
  static const dustCount = 16, dustSpeed = (30.0, 70.0), dustLife = 0.55;
  static const dustColors = [
    Palette.turf6,
    Palette.dirt4,
    Palette.turf8,
    Palette.cream2,
  ];

  /// The flip landed [at] its feet on the moss: it hits with rings rushing
  /// out over the ground and dust kicked out both ways, confetti flies,
  /// more of it the more tricks ([tier]) the go had, and the pips and
  /// stars go out (spent).
  void landed({ui.Offset? at, int tier = 1}) {
    final feet = at ?? _feet;
    final pieces = confettiCount + math.max(0, tier - 1) * tierConfetti;
    _rings
      ..add(_Ring(feet, _time, Bounce.streakForFlip))
      ..add(_Ring(feet, _time + 0.1, Bounce.streakForFlip - 1));
    _flashAt = _time;
    _flashWhere = feet;
    for (var i = 0; i < dustCount; i++) {
      final side = i.isEven ? 1.0 : -1.0;
      final speed =
          dustSpeed.$1 + _random.nextDouble() * (dustSpeed.$2 - dustSpeed.$1);
      _sparks.add(
        _Spark(
          feet,
          ui.Offset(side * speed, -(10 + 30 * _random.nextDouble())),
          _time,
          dustColors[i % dustColors.length],
          dustLife * (0.7 + 0.3 * _random.nextDouble()),
        ),
      );
    }
    _confetti.add((
      feet,
      _time,
      [
        for (var i = 0; i < pieces; i++)
          Confetti(
            vx: (i.isEven ? 1 : -1) * (6 + 46 * _random.nextDouble()),
            vy: -(40 + 50 * _random.nextDouble()),
            color: GrownFinale.colors[i % GrownFinale.colors.length],
            life: confettiLife * (0.75 + 0.25 * _random.nextDouble()),
            phase: 2 * math.pi * _random.nextDouble(),
            delay: 0.06 * _random.nextDouble(),
          ),
      ],
    ));
    _lit = 0;
    _stars = 0;
    _poppedAt = null;
  }

  ui.Offset get _feet {
    final b = bouncer;
    return b == null ? leaf : ui.Offset(b.at.dx, b.physicalAt.dy);
  }

  @override
  void update(double dt) {
    _time += dt;
    final b = bouncer;
    final bounce = b?.wander.bouncing;
    // Two or more in a row, or any bounce of a streak that's had a trick:
    // it trails sparkles on its way up and down.
    final hot =
        bounce != null &&
        bounce.tricks > 0 &&
        bounce.streak > 0 &&
        !bounce.ending;
    if (b != null && bounce != null && (bounce.level >= 2 || hot)) {
      _trailClock += dt;
      while (_trailClock >= trailEvery) {
        _trailClock -= trailEvery;
        final colors = bounce.level >= Bounce.streakForFlip || hot
            ? goldColors
            : sparkColors;
        _trail.add(
          _Spark(
            ui.Offset(
              b.at.dx + (_random.nextDouble() - 0.5) * 14,
              b.physicalAt.dy -
                  b.stage.size.height * _random.nextDouble() * 0.6,
            ),
            ui.Offset((_random.nextDouble() - 0.5) * 8, 6),
            _time,
            colors[_random.nextInt(colors.length)],
            trailLife,
          ),
        );
      }
    } else {
      _trailClock = 0;
    }
    if (b == null || bounce == null || !bounce.onIt) {
      _lit = 0;
      _stars = 0;
    }
    _rings.removeWhere((r) => _time - r.start > ringLife);
    for (final list in [_sparks, _trail, _fizz]) {
      list.removeWhere((s) => _time - s.start > s.life);
    }
    _confetti.removeWhere((c) => _time - c.$2 > confettiLife + 0.2);
  }

  /// A coarse-pixel ring of [reach] round [at] in [color].
  void _ring(ui.Canvas canvas, ui.Offset at, double reach, ui.Paint paint) {
    final cells = <(int, int)>{};
    final steps = math.max(12, (reach * 1.2).round());
    for (var i = 0; i < steps; i++) {
      final a = 2 * math.pi * i / steps;
      // Flattened, lying on the moss.
      cells.add((
        ((at.dx + math.cos(a) * reach) / px).floor(),
        ((at.dy + math.sin(a) * reach * 0.42) / px).floor(),
      ));
    }
    for (final (x, y) in cells) {
      canvas.drawRect(ui.Rect.fromLTWH(x * px, y * px, px, px), paint);
    }
  }

  void _dot(ui.Canvas canvas, ui.Offset at, ui.Paint paint) {
    canvas.drawRect(
      ui.Rect.fromLTWH(
        TerrariumArt.snapCoarse(at.dx),
        TerrariumArt.snapCoarse(at.dy),
        px,
        px,
      ),
      paint,
    );
  }

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint();
    final b = bouncer;
    // The flip's flash: a pale pool over the leaf.
    if (_flashAt case final f? when _time - f < flashFor) {
      final k = (_time - f) / flashFor;
      paint.color = Palette.cream3.withValues(alpha: 0.55 * (1 - k));
      for (var r = 3; r >= 1; r--) {
        _ring(canvas, _flashWhere ?? _feet, 4.0 * r + 10 * k, paint);
      }
    }
    // The landing ring, closing in on where it comes down.
    if (aim case (final at, final k)?) {
      paint.color = Palette.cream3.withValues(alpha: 0.35 + 0.55 * k);
      _ring(canvas, at, aimFrom + (aimTo - aimFrom) * k, paint);
    }
    // The sunburst behind it, mid-flip.
    if (b != null && raying) {
      final middle = ui.Offset(
        b.at.dx,
        b.physicalAt.dy - b.stage.size.height * 0.45,
      );
      final turn = _time * raysTurn;
      final reach = raysReach + _tierOver * tierRays;
      for (var r = 0; r < raysOf; r++) {
        final a = turn + 2 * math.pi * r / raysOf;
        for (var d = 10.0; d < reach; d += px) {
          final fade = 1 - (d - 10) / (reach - 10);
          paint.color = (r.isEven ? Palette.glow3 : Palette.cream3).withValues(
            alpha: 0.6 * fade,
          );
          _dot(
            canvas,
            middle + ui.Offset(math.cos(a) * d, math.sin(a) * d),
            paint,
          );
        }
      }
    }
    for (final r in _rings) {
      final k = ((_time - r.start) / ringLife).clamp(0.0, 1.0);
      if (_time < r.start) continue;
      final eased = 1 - (1 - k) * (1 - k);
      final reach = 4 + (ringReach[r.level.clamp(0, 3)] + r.more - 4) * eased;
      paint.color = (r.level >= 2 ? Palette.glow3 : Palette.cream3).withValues(
        alpha: 1 - k,
      );
      _ring(canvas, r.at, reach, paint);
    }
    for (final s in [..._sparks, ..._trail, ..._fizz]) {
      final t = _time - s.start;
      final k = t / s.life;
      paint.color = s.color.withValues(alpha: (1 - k).clamp(0.0, 1.0));
      _dot(canvas, s.at + s.v * t + ui.Offset(0, gravity * t * t / 2), paint);
    }
    for (final (at, start, pieces) in _confetti) {
      final t = _time - start;
      for (final c in pieces) {
        final p = c.at(t);
        if (p == null) continue;
        paint.color = c.color.withValues(
          alpha: (1 - (t - c.delay) / c.life).clamp(0.0, 1.0),
        );
        final w = c.wideAt(t) ? 2 * px : px;
        canvas.drawRect(
          ui.Rect.fromLTWH(
            TerrariumArt.snapCoarse(at.dx) + (p.dx.round() * px),
            TerrariumArt.snapCoarse(at.dy - 8) + (p.dy.round() * px),
            w,
            px,
          ),
          paint,
        );
      }
    }
    // The pips over its head, while it's on the leaf.
    final bounce = b?.wander.bouncing;
    if (b == null || bounce == null || !bounce.onIt) return;
    final pips = pipsAt;
    final popping = _poppedAt != null && _time - _poppedAt! < popFor
        ? _lit - 1
        : -1;
    for (var i = 0; i < pips.length; i++) {
      final at = pips[i];
      final on = i < _lit;
      // A round pip, three coarse pixels across: ink round a dot, or
      // gold round a cream one if a perfect tap lit it.
      final perfect = on && _perfect[i];
      paint.color = perfect
          ? Palette.glow2
          : Palette.ink0.withValues(alpha: on ? 0.9 : 0.35);
      for (final o in const [
        ui.Offset(-1, 0),
        ui.Offset(1, 0),
        ui.Offset(0, -1),
        ui.Offset(0, 1),
      ]) {
        _dot(canvas, at + o * px, paint);
      }
      paint.color = perfect
          ? Palette.cream3
          : on
          ? Palette.glow3
          : Palette.cream0.withValues(alpha: 0.4);
      _dot(canvas, at, paint);
      if (i == popping) {
        // Just lit: a cream cross flashes out round it.
        final k = (_time - _poppedAt!) / popFor;
        paint.color = Palette.cream3.withValues(alpha: 1 - k);
        final d = (2 + 2 * k).roundToDouble();
        for (final o in [
          ui.Offset(-d, 0),
          ui.Offset(d, 0),
          ui.Offset(0, -d),
          ui.Offset(0, d),
        ]) {
          _dot(canvas, at + o * px, paint);
        }
        paint.color = Palette.cream3;
        _dot(canvas, at, paint);
      }
    }
    // A star a trick earned, in a row over the pips: a gold plus with a
    // cream heart.
    if (_stars == 0 || pips.isEmpty) return;
    final middle = pips[pips.length ~/ 2];
    for (var i = 0; i < _stars; i++) {
      final at =
          middle +
          ui.Offset((i - (_stars - 1) / 2) * starGap * px, -starsAbove * px);
      paint.color = Palette.glow3;
      for (final o in const [
        ui.Offset(-1, 0),
        ui.Offset(1, 0),
        ui.Offset(0, -1),
        ui.Offset(0, 1),
      ]) {
        _dot(canvas, at + o * px, paint);
      }
      paint.color = Palette.cream3;
      _dot(canvas, at, paint);
    }
  }
}

class _Ring {
  _Ring(this.at, this.start, this.level, [this.more = 0]);
  final ui.Offset at;
  final double start;
  final int level;

  /// How much further it reaches than its level's.
  final double more;
}

class _Spark {
  _Spark(this.at, this.v, this.start, this.color, this.life);
  final ui.Offset at, v;
  final double start, life;
  final ui.Color color;
}
