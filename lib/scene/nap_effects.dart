import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/critters.dart';
import '../world/tuck_in.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'nectar_treat.dart';
import 'seed_glow.dart';
import 'terrarium_game.dart';
import 'thing_sprite.dart';

/// What you see round a nap ([TuckIn]): the moment it's tucked in
/// ([TuckMoment]: a soft flash and two rings rushing out over the ground
/// from the bed, hearts floating up from the pillow and stars twinkling
/// round it), then, asleep (or dozing beside the bed), a "z" drifting up
/// over its head now and then ([SleepZs]), a little bubble at its mouth
/// swelling as it breathes out and popping ([SleepBubble]) and, in bed, a
/// warm gold pool breathing under it. Pixel art on whole coarse pixels in palette colors
/// over everything on the ground ([Depth.guide]); the glows are soft light.
/// With Reduce Motion no moment or bubble and the zs hold still.
class NapEffects extends Component with HasGameReference<TerrariumGame> {
  NapEffects({required this.bed, required this.critter, required this.tuck})
    : super(priority: Depth.guide);

  final ThingSprite bed;
  final CritterSprite critter;
  final TuckIn tuck;

  /// Seconds since it was tucked in, or null if it hasn't been.
  double? get sinceTucked => switch (tuck.phase) {
    TuckPhase.tucked => tuck.phaseTime,
    TuckPhase.asleep => TuckIn.tuckTime + tuck.phaseTime,
    _ => null,
  };

  /// Seconds it has slept (asleep or dozing), or null.
  double? get sinceAsleep => switch (tuck.phase) {
    TuckPhase.asleep || TuckPhase.dozing => tuck.phaseTime,
    _ => null,
  };

  /// Where its mouth is now, in art pixels: the zs and hearts rise from
  /// over its head.
  ui.Offset get mouth =>
      critter.topLeft + critter.stage.mouthFacing(critter.facing);

  /// The middle of the ground under the bed, for its glows.
  ui.Offset get _under =>
      bed.foot - ui.Offset(0, bed.kind.size.height * BedGlow.poolRise);

  static const double px = TerrariumArt.coarse * 1.0;

  @override
  void render(ui.Canvas canvas) {
    final still = game.reduceMotion;
    if (tuck.phase == TuckPhase.asleep) {
      drawGlowPool(
        canvas,
        _under,
        BedGlow.poolReach,
        SleepZs.poolAt(tuck.phaseTime, still: still),
        TuckMoment.warm,
      );
    }
    if (!still) {
      if (sinceTucked case final t?) _renderMoment(canvas, t);
    }
    if (sinceAsleep case final t?) {
      for (final z in SleepZs.at(t, still: still)) {
        final at = mouth + ui.Offset(z.dx, -SleepZs.above + z.dy);
        _stamp(canvas, z.big ? SleepZs.bigZ : SleepZs.smallZ, at, z.alpha);
      }
      if (!still) _renderBubble(canvas, t);
    }
  }

  /// Its sleep bubble [t] seconds into its sleep, by its mouth on the side
  /// it faces, its foot there; popping, specks fly out from where it was.
  void _renderBubble(ui.Canvas canvas, double t) {
    final b = SleepBubble.at(t);
    if (b == null) return;
    final right = critter.facing == Facing.right;
    final anchor =
        mouth + ui.Offset(right ? SleepBubble.aside : -SleepBubble.aside, 0);
    if (b.pop case final k?) {
      final paint = ui.Paint()
        ..color = SleepBubble.colors['b']!.withValues(alpha: 1 - k);
      final middle = anchor + ui.Offset(right ? 4 : -4, -4);
      final out = 3 + SleepBubble.popReach * k;
      for (final d in const [
        ui.Offset(-1, -1),
        ui.Offset(1, -1),
        ui.Offset(-1, 1),
        ui.Offset(1, 1),
      ]) {
        final at = middle + d * out;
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
      return;
    }
    final rows = SleepBubble.sizes[b.size];
    final w = rows.first.length * px, h = rows.length * px;
    _stamp(
      canvas,
      rows,
      anchor + ui.Offset(right ? 0 : -w, -h),
      1,
      colors: SleepBubble.colors,
    );
  }

  void _renderMoment(ui.Canvas canvas, double t) {
    final under = _under;
    drawGlowPool(
      canvas,
      under,
      BedGlow.poolReach * 1.2,
      TuckMoment.flashAt(t),
      Palette.cream3,
    );
    for (final (r, a, warm) in TuckMoment.ringsAt(t)) {
      drawGlowRing(
        canvas,
        under,
        r,
        a,
        warm ? TuckMoment.warm : Palette.cream3,
      );
    }
    final m = mouth;
    for (final h in TuckMoment.heartsAt(t)) {
      _stamp(
        canvas,
        NectarTreat.heartPixels,
        m + ui.Offset(h.dx, -TuckMoment.heartsAbove + h.dy),
        h.alpha,
        colors: NectarTreat.colors,
      );
    }
    final top = bed.topLeft;
    for (final (at, arms) in TuckMoment.starsAt(t)) {
      _star(canvas, top + at, arms);
    }
  }

  /// A star twinkling at [at], its [arms] coarse pixels long.
  void _star(ui.Canvas canvas, ui.Offset at, int arms) {
    final x = TerrariumArt.snapCoarse(at.dx),
        y = TerrariumArt.snapCoarse(at.dy);
    final arm = ui.Paint()..color = TuckMoment.warm;
    for (var k = 1; k <= arms; k++) {
      for (final d in const [
        ui.Offset(1, 0),
        ui.Offset(-1, 0),
        ui.Offset(0, 1),
        ui.Offset(0, -1),
      ]) {
        canvas.drawRect(
          ui.Rect.fromLTWH(x + d.dx * k * px, y + d.dy * k * px, px, px),
          arm,
        );
      }
    }
    canvas.drawRect(
      ui.Rect.fromLTWH(x, y, px, px),
      ui.Paint()..color = Palette.cream3,
    );
  }

  /// Stamps [rows] (a row a string) with its top-left near [at], snapped
  /// to the coarse grid, at [alpha].
  void _stamp(
    ui.Canvas canvas,
    List<String> rows,
    ui.Offset at,
    double alpha, {
    Map<String, ui.Color> colors = SleepZs.colors,
  }) {
    if (alpha <= 0) return;
    final left = TerrariumArt.snapCoarse(at.dx);
    final top = TerrariumArt.snapCoarse(at.dy);
    final paint = ui.Paint()..isAntiAlias = false;
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        final color = colors[rows[y][x]];
        if (color == null) continue;
        paint.color = color.withValues(alpha: alpha);
        canvas.drawRect(
          ui.Rect.fromLTWH(left + x * px, top + y * px, px, px),
          paint,
        );
      }
    }
  }
}

/// A thing showing in the air now: where it is from where it rises (art
/// pixels, sideways and up from its start) and how opaque it is.
typedef Floater = ({double dx, double dy, double alpha});

/// The moment a bug is tucked in, timed from when the covers reach its
/// chin: a soft flash under the bed ([flashAt]), a cream ring then a warm
/// gold one rushing out over the ground ([ringsAt]), hearts floating up
/// from the pillow, swaying ([heartsAt]), and stars twinkling round the
/// bed in turn ([starsAt]). Done by [length].
abstract final class TuckMoment {
  /// Its warm gold: the second ring, the stars' arms, the sleeping glow.
  static const warm = Palette.glow3;

  /// The flash's brightness at its peak, and how long it takes to fade.
  static const flashPeak = 0.75, flashFor = 0.7;

  /// The flash under the bed [t] seconds in: up at once, fading out.
  static double flashAt(double t) {
    if (t < 0 || t >= flashFor) return 0;
    final rise = math.min(1.0, t / 0.05);
    return flashPeak * rise * math.pow(1 - t / flashFor, 1.5);
  }

  /// The rings: each one's start, its reach (from, to, art pixels), how
  /// long it takes and whether it's the warm one.
  static const rings = [
    (start: 0.0, from: 16.0, to: 62.0, life: 0.75, warm: false),
    (start: 0.16, from: 12.0, to: 50.0, life: 0.85, warm: true),
  ];
  static const ringPeak = 0.8;

  /// Each ring showing [t] seconds in: its radius, brightness and whether
  /// it's warm. Each spreads fast then slows, fading as it goes.
  static List<(double, double, bool)> ringsAt(double t) => [
    for (final r in rings)
      if (t >= r.start && t < r.start + r.life)
        () {
          final k = (t - r.start) / r.life;
          final spread = 1 - math.pow(1 - k, 3).toDouble();
          return (
            r.from + (r.to - r.from) * spread,
            ringPeak * math.min(1.0, k / 0.1) * math.pow(1 - k, 1.4),
            r.warm,
          );
        }(),
  ];

  /// The hearts: each one's start, where it starts (sideways from its
  /// mouth) and which way it sways first.
  static const hearts = [
    (start: 0.08, dx: -16.0, sway: 1.0),
    (start: 0.24, dx: 6.0, sway: -1.0),
    (start: 0.42, dx: -6.0, sway: 1.0),
    (start: 0.62, dx: 12.0, sway: -1.0),
  ];

  /// How long a heart floats, how far it rises and sways, and how far
  /// above its mouth it starts (over the pillow).
  static const heartLife = 1.1, heartRise = 22.0, heartSway = 3.0;
  static const heartsAbove = 24.0;

  /// Each heart showing [t] seconds in.
  static List<Floater> heartsAt(double t) => [
    for (final h in hearts)
      if (t >= h.start && t < h.start + heartLife)
        () {
          final k = (t - h.start) / heartLife;
          final rise = 1 - math.pow(1 - k, 2).toDouble();
          return (
            dx: h.dx + h.sway * heartSway * math.sin(k * 2 * math.pi),
            dy: -heartRise * rise,
            alpha: math.min(1.0, k / 0.12) * math.min(1.0, (1 - k) / 0.3),
          );
        }(),
  ];

  /// The stars: each one's start and where it twinkles on the bed's
  /// canvas.
  static const stars = [
    (start: 0.12, at: ui.Offset(6, 12)),
    (start: 0.3, at: ui.Offset(66, 8)),
    (start: 0.46, at: ui.Offset(2, 36)),
    (start: 0.6, at: ui.Offset(70, 32)),
    (start: 0.78, at: ui.Offset(36, -4)),
  ];

  /// How long one star's twinkle takes.
  static const starLife = 0.5;

  /// Each star showing [t] seconds in: where, and its arms (1 or 2).
  static List<(ui.Offset, int)> starsAt(double t) => [
    for (final s in stars)
      if (t >= s.start && t < s.start + starLife)
        (
          s.at,
          (t - s.start) / starLife < 0.25 || (t - s.start) / starLife >= 0.7
              ? 1
              : 2,
        ),
  ];

  /// When it's all over.
  static double get length => [
    flashFor,
    for (final r in rings) r.start + r.life,
    for (final h in hearts) h.start + heartLife,
    for (final s in stars) s.start + starLife,
  ].reduce(math.max);
}

/// A sleeping bug's zs: every [every] seconds a "z" drifts up from over
/// its head, up and to the right, small then big, fading in and out; and
/// the warm pool under its bed, breathing slowly ([poolAt]). With Reduce
/// Motion one big z holds still over it and the pool doesn't breathe.
abstract final class SleepZs {
  static const smallZ = ['zzz', '.z.', 'zzz'];
  static const bigZ = ['zzzz', '..zZ', '.zZ.', 'zzzz'];

  static const colors = {'z': Palette.cream3, 'Z': Palette.cream1};

  /// Seconds from one z to the next, and how long one floats.
  static const every = 1.6, life = 3.2;

  /// How far a z rises and drifts right over its life, and how far above
  /// its mouth it starts.
  static const rise = 22.0, drift = 14.0, above = 22.0;

  /// When the first z starts, after it falls asleep.
  static const firstAfter = 0.2;

  /// Each z showing [t] seconds after it fell asleep: where, from its
  /// start over its head, how opaque, and whether it's grown big.
  static List<({double dx, double dy, double alpha, bool big})> at(
    double t, {
    bool still = false,
  }) {
    if (still) return [(dx: 6, dy: -8, alpha: 1, big: true)];
    final out = <({double dx, double dy, double alpha, bool big})>[];
    final last = ((t - firstAfter) / every).floor();
    for (var i = last; i >= 0 && i > last - (life / every).ceil() - 1; i--) {
      final k = (t - firstAfter - i * every) / life;
      if (k < 0 || k >= 1) continue;
      out.add((
        dx: 4 + drift * k + 2 * math.sin(k * 3 * math.pi),
        dy: -rise * k,
        alpha: math.min(1.0, k / 0.15) * math.min(1.0, (1 - k) / 0.35),
        big: k >= 0.35,
      ));
    }
    return out;
  }

  /// The warm pool under the bed [t] seconds into its sleep.
  static double poolAt(double t, {bool still = false}) {
    final fade = math.min(1.0, t / 1.0);
    if (still) return 0.25 * fade;
    return fade * (0.16 + 0.14 * (0.5 - 0.5 * math.cos(2 * math.pi * t / 3.6)));
  }
}

/// A sleeping bug's bubble: every [every] seconds from [from], a little
/// bubble at its mouth swells over [growFor], a size bigger as it breathes
/// out and a size smaller as it breathes in ([TuckIn.breathAt]), then pops
/// ([popFor]: four specks flying out and fading). On whole coarse pixels
/// in the window sky's pale blues with a cream glint. None with Reduce
/// Motion.
abstract final class SleepBubble {
  /// Its looks, smallest first, a row a string.
  static const sizes = [
    ['bb', 'bb'],
    ['.b.', 'bwb', '.b.'],
    ['.bb.', 'bw.b', 'b..b', '.bb.'],
    ['.bbb.', 'bw..b', 'b...b', 'b...b', '.bbb.'],
  ];

  static const colors = {'b': Palette.room94, 'w': Palette.cream3};

  /// Seconds from one bubble to the next, when the first starts, how long
  /// one swells and how long its pop takes.
  static const every = 9.0, from = 3.0, growFor = 3.4, popFor = 0.3;

  /// How far its specks fly out popping, and how far beside its mouth it
  /// sits, in art pixels.
  static const popReach = 4.0, aside = 3.0;

  /// The bubble [t] seconds into its sleep: its size (an index into
  /// [sizes]) while it swells, or how far through its pop (0 to 1); null
  /// if there's none.
  static ({int size, double? pop})? at(double t) {
    if (t < from) return null;
    final k = (t - from) % every;
    if (k >= growFor + popFor) return null;
    if (k >= growFor) return (size: 0, pop: (k - growFor) / popFor);
    final grown = 1 + (k / growFor * (sizes.length - 1)).floor();
    final breath = TuckIn.breathAt(t);
    final inhaling = breath != null && breath < TuckIn.breathIn;
    return (
      size: (inhaling ? grown - 1 : grown).clamp(0, sizes.length - 1),
      pop: null,
    );
  }
}
