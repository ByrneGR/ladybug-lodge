import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/sowing.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';

/// What a tap while sowing did (`TerrariumGame.sowTapAt`).
enum SowTap {
  /// It dug a scoop out of the hole; there's more to dig.
  dug,

  /// It dug the last scoop: the hole is ready for the seed.
  holeDug,

  /// It dropped the seed in.
  seeded,

  /// It patted the soil back in; there's more to pat.
  patted,

  /// It patted the last: the seed is in and covered, waiting for water.
  covered,

  /// It landed away from the plot being sown.
  missed,
}

/// Draws one coarse pixel at ([x], [y]) coarse pixels from [origin].
void _pixel(ui.Canvas canvas, ui.Offset origin, num x, num y, ui.Color color) {
  const c = TerrariumArt.coarse * 1.0;
  canvas.drawRect(
    ui.Rect.fromLTWH(origin.dx + x * c, origin.dy + y * c, c, c),
    ui.Paint()
      ..isAntiAlias = false
      ..color = color,
  );
}

/// A seed's sowing on the ground ([PlantSprite] of a seed, `Plant.sowing`):
/// the hole as it's dug (deeper and darker each scoop, `Sowing.holeDepth`)
/// with its mound of dug soil beside it (`Sowing.moundSize`), the seed in
/// the hole once dropped, the soil pushed back and patted over it; once
/// patted down, a seed packet on a twig standing in its soil patch, so
/// it's plain what's planted there till it sprouts. On whole coarse pixels
/// in the soil patch's browns, sorted with the plant's soil. It goes once
/// the seed sprouts.
class SowingSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  SowingSprite(this.plant) {
    final patch = plant.type.patch;
    final topLeft = plant.foot - patch.foot;
    position = Vector2(
      TerrariumArt.snapCoarse(topLeft.dx),
      TerrariumArt.snapCoarse(topLeft.dy),
    );
    size = Vector2(patch.size.width, patch.size.height);
    updateDepth();
  }

  final PlantSprite plant;

  /// The hole's middle, in coarse pixels on the patch.
  ui.Offset get holeAt {
    final f = plant.type.patch.foot;
    const c = TerrariumArt.coarse;
    return ui.Offset((f.dx / c).roundToDouble(), (f.dy / c).roundToDouble());
  }

  /// Where the mound of dug soil sits, in coarse pixels from [holeAt]: to
  /// the hole's right, a little in front.
  static const moundFrom = ui.Offset(10, 1);

  /// The hole's half-width and half-height at its widest, in coarse pixels.
  static const holeHalf = (7.0, 2.7);

  /// Where the seed packet's twig stands, in coarse pixels from [holeAt].
  static const packetFrom = ui.Offset(11, -1);

  @override
  double get footY => plant.footY - PlantSprite.step;

  @override
  void update(double dt) {
    if (!plant.plant.isSeed || !plant.isMounted) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final steps = plant.plant.sowing;
    if (steps == null) return;
    final hole = holeAt;
    if (Sowing.phaseOf(steps) == SowPhase.water) {
      return renderPacket(canvas, hole + packetFrom);
    }
    final depth = Sowing.holeDepth(steps);
    // The soil turned over where it'll go back in, once patting starts.
    if (Sowing.phaseOf(steps) == SowPhase.pat) _turned(canvas, hole);
    if (depth > 0) _hole(canvas, hole, depth);
    final mound = Sowing.moundSize(steps);
    if (mound > 0) _mound(canvas, hole + moundFrom, mound);
    final seedFalling = game.sowingEffects?.seedFalling ?? false;
    if (Sowing.seedShows(steps) && !seedFalling) {
      renderSeed(canvas, ui.Offset.zero, hole.dx, hole.dy);
    }
  }

  /// Whether the coarse pixel ([x], [y]) from an oval's middle is inside it,
  /// [rx] by [ry] coarse pixels.
  static bool _inOval(int x, int y, double rx, double ry) {
    final dx = (x + 0.5) / rx - 0.5 / rx, dy = (y + 0.5) / ry - 0.5 / ry;
    return dx * dx + dy * dy <= 1;
  }

  /// The patted earth where the hole was: loose soil with crumbs on top.
  void _turned(ui.Canvas canvas, ui.Offset at) {
    final (hx, hy) = holeHalf;
    for (var y = -5; y <= 5; y++) {
      for (var x = -11; x <= 11; x++) {
        if (!_inOval(x, y, hx + 0.5, hy)) continue;
        final lump = (x * 7 + y * 13) % 5 == 0;
        _pixel(
          canvas,
          ui.Offset.zero,
          at.dx + x,
          at.dy + y,
          lump ? Palette.wood12 : (y < 0 ? Palette.wood7 : Palette.wood5),
        );
      }
    }
  }

  /// The hole, [depth] (0 to 1) dug: wider and darker as it deepens, its
  /// far lip lit, its deep middle near black.
  void _hole(ui.Canvas canvas, ui.Offset at, double depth) {
    final (hx, hy) = holeHalf;
    final rx = hx * (0.45 + 0.55 * depth), ry = hy * (0.6 + 0.4 * depth);
    for (var y = -5; y <= 5; y++) {
      for (var x = -11; x <= 11; x++) {
        if (_inOval(x, y, rx, ry)) {
          final r = math.sqrt(
            math.pow(x / rx, 2) + math.pow((y + 0.5) / ry, 2),
          );
          final color = r < depth * 0.75
              ? Palette.wood0
              : r < 0.8
              ? Palette.wood1
              : Palette.wood3;
          _pixel(canvas, ui.Offset.zero, at.dx + x, at.dy + y, color);
        } else if (_inOval(x, y + 1, rx, ry)) {
          // The far lip, catching the light.
          _pixel(canvas, ui.Offset.zero, at.dx + x, at.dy + y, Palette.wood9);
        }
      }
    }
  }

  /// The mound of dug soil, [size] (0 to 1) of its full height: a little
  /// dome, lit on its top left (the sun's side), shaded on its right and
  /// foot, with a few pale lumps.
  void _mound(ui.Canvas canvas, ui.Offset base, double size) {
    final rows = math.max(1, (4 * size).round());
    final wide = 2 + 2.5 * size;
    for (var k = 0; k < rows; k++) {
      final share = (k + 0.5) / rows;
      final half = (wide * math.sqrt(1 - share * share)).round();
      for (var x = -half; x <= half; x++) {
        final top = k == rows - 1 || x.abs() == half && k > 0;
        final color = (x * 5 + k * 3) % 11 == 0
            ? Palette.wood12
            : top && x <= 0
            ? Palette.wood9
            : x > half / 2
            ? Palette.wood4
            : k == 0
            ? Palette.wood5
            : Palette.wood7;
        _pixel(canvas, ui.Offset.zero, base.dx + x, base.dy - k, color);
      }
    }
  }

  /// The seed, at ([x], [y]) coarse pixels from [origin]: a little brown
  /// bean with a pale glint.
  static void renderSeed(ui.Canvas canvas, ui.Offset origin, num x, num y) {
    // A bean three wide and two high, outlined, lit on its top left.
    for (var dy = -1; dy <= 2; dy++) {
      for (var dx = -1; dx <= 3; dx++) {
        final inside = dx >= 0 && dx <= 2 && dy >= 0 && dy <= 1;
        final corner = (dx == -1 || dx == 3) && (dy == -1 || dy == 2);
        if (corner) continue;
        final color = !inside
            ? Palette.bark1
            : dx == 0 && dy == 0
            ? Palette.cream2
            : dy == 0
            ? Palette.bark7
            : Palette.bark4;
        _pixel(canvas, origin, x + dx - 1, y + dy - 1, color);
      }
    }
  }

  /// The seed packet on its twig, the twig's foot at [at] (coarse pixels on
  /// the patch): so a patted-down seed shows what's planted.
  static void renderPacket(ui.Canvas canvas, ui.Offset at) {
    for (var y = -9; y <= 0; y++) {
      _pixel(canvas, ui.Offset.zero, at.dx, at.dy + y, Palette.bark4);
    }
    // The packet, hung on the twig's top: an outline, pale paper, a rosy
    // band with the plant's color.
    const w = 6, h = 7;
    final left = at.dx - 2, top = at.dy - 15;
    for (var y = -1; y <= h; y++) {
      for (var x = -1; x <= w; x++) {
        final edge = x < 0 || y < 0 || x == w || y == h;
        final color = edge
            ? Palette.wood1
            : y == 3 || y == 4
            ? Palette.rose5
            : y == 0 && x <= 1
            ? Palette.cream3
            : Palette.cream2;
        _pixel(canvas, ui.Offset.zero, left + x, top + y, color);
      }
    }
  }
}

/// A bit of soil (or the seed, or dust) on its way somewhere: from [from]
/// to [to] (art pixels) over [time] seconds, along an arc [arc] art pixels
/// high, fading if [fades].
class _Bit {
  _Bit({
    required this.from,
    required this.to,
    required this.color,
    required this.time,
    this.arc = 0,
    this.fades = false,
    this.delay = 0,
  });

  final ui.Offset from, to;
  final ui.Color color;
  final double time, arc, delay;
  final bool fades;
  double t = 0;

  bool get done => t >= delay + time;

  double get share => ((t - delay) / time).clamp(0.0, 1.0);

  ui.Offset get at {
    final k = share;
    final p = ui.Offset.lerp(from, to, k)!;
    return p - ui.Offset(0, arc * 4 * k * (1 - k));
  }
}

/// The trowel over the plot being sown, and what flies off it: point
/// down while digging, hovering over the hole (`Sowing.phaseOf`), driving
/// in on each tap ([strike]); laid by the mound while the seed (shown
/// hovering over the hole, bobbing) waits to drop; turned over onto its
/// flat back for patting ([flip]). Scoops of soil arc onto the mound
/// ([dig]), dust puffs up when the hole is dug, the seed drops in and
/// bounces ([sow]), crumbs ring out when it's patted ([pat]). All on
/// whole coarse pixels over the ground ([Depth.guide]); with Reduce
/// Motion it holds still and nothing flies.
class SowingEffects extends Component with HasGameReference<TerrariumGame> {
  SowingEffects(this.plant, {math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.guide);

  final PlantSprite plant;
  final math.Random _random;
  final _bits = <_Bit>[];

  double _time = 0;
  double? _strike, _flip, _seedDrop;

  /// Seconds the trowel drives in and comes back.
  static const strikeTime = 0.16;

  /// Seconds it takes to turn over onto its back.
  static const flipTime = 0.18;

  /// Seconds the seed takes to drop in and bounce.
  static const seedTime = 0.36;

  /// Whether the dropped seed is still falling (the ground doesn't show it
  /// in the hole yet).
  bool get seedFalling => _seedDrop != null;

  /// Whether anything is still moving.
  bool get busy =>
      _bits.isNotEmpty || _strike != null || _flip != null || seedFalling;

  bool get _still => game.reduceMotion;

  /// The hole's middle, in art pixels.
  ui.Offset get _hole {
    final patch = plant.type.patch;
    final topLeft = plant.foot - patch.foot;
    const c = TerrariumArt.coarse;
    return ui.Offset(
      TerrariumArt.snapCoarse(topLeft.dx) +
          (patch.foot.dx / c).roundToDouble() * c,
      TerrariumArt.snapCoarse(topLeft.dy) +
          (patch.foot.dy / c).roundToDouble() * c,
    );
  }

  /// A dig: the trowel drives in and a scoop of soil arcs onto the mound;
  /// the [last] puffs dust up out of the dug hole.
  void dig({bool last = false}) {
    if (_still) return;
    _strike = 0;
    const c = TerrariumArt.coarse * 1.0;
    final mound = _hole + SowingSprite.moundFrom * c;
    for (var i = 0; i < 4; i++) {
      _bits.add(
        _Bit(
          from: _hole + ui.Offset(_spread(3) * c, _spread(1) * c),
          to: mound + ui.Offset(_spread(3) * c, -_random.nextInt(3) * c),
          color: i.isEven ? Palette.wood7 : Palette.wood5,
          time: 0.3 + _random.nextDouble() * 0.12,
          arc: 8 + _random.nextDouble() * 6,
          delay: 0.06,
        ),
      );
    }
    if (last) _puff(_hole, Palette.cream0, delay: 0.12);
  }

  /// The seed drops into the hole and bounces.
  void sow() {
    if (_still) return;
    _seedDrop = 0;
  }

  /// The tool turns over for patting.
  void flip() {
    if (_still) return;
    _flip = 0;
  }

  /// A pat: the trowel's back comes down and crumbs ring out; the [last]
  /// puffs too.
  void pat({bool last = false}) {
    if (_still) return;
    _strike = 0;
    const c = TerrariumArt.coarse * 1.0;
    for (var i = 0; i < 6; i++) {
      final a = math.pi * (i / 5);
      final out = ui.Offset(math.cos(a) * 11, math.sin(a) * 4) * c;
      _bits.add(
        _Bit(
          from: _hole,
          to: _hole + out,
          color: i.isEven ? Palette.wood12 : Palette.wood7,
          time: 0.22,
          arc: 3,
          delay: 0.05,
        ),
      );
    }
    if (last) _puff(_hole, Palette.cream0, delay: 0.08);
  }

  void _puff(ui.Offset at, ui.Color color, {double delay = 0}) {
    const c = TerrariumArt.coarse * 1.0;
    for (var i = 0; i < 7; i++) {
      final a = -math.pi * (0.1 + 0.8 * i / 6);
      _bits.add(
        _Bit(
          from: at,
          to: at + ui.Offset(math.cos(a) * 8, math.sin(a) * 5) * c,
          color: color,
          time: 0.45,
          fades: true,
          delay: delay,
        ),
      );
    }
  }

  bool _finishing = false;

  /// Sowing's done: the trowel's put away, and it goes once what's still
  /// flying lands.
  void finish() => _finishing = true;

  int _spread(int n) => _random.nextInt(2 * n + 1) - n;

  @override
  void update(double dt) {
    _time += dt;
    for (final b in _bits) {
      b.t += dt;
    }
    _bits.removeWhere((b) => b.done);
    double? on(double? t, double end) =>
        t == null || t + dt >= end ? null : t + dt;
    _strike = on(_strike, strikeTime);
    _flip = on(_flip, flipTime);
    _seedDrop = on(_seedDrop, seedTime);
    if (_still) _bits.clear();
    if (_finishing && !busy) removeFromParent();
  }

  @override
  void render(ui.Canvas canvas) {
    final steps = plant.plant.sowing;
    if (steps == null) return;
    final phase = Sowing.phaseOf(steps);
    const c = TerrariumArt.coarse * 1.0;
    final hole = _hole;
    final bob = _still ? 0 : (math.sin(_time * 4) > 0.3 ? -1 : 0);
    // The trowel's dip: down then back as it strikes.
    final strike = _strike;
    final dip = strike == null
        ? 0
        : strike < strikeTime * 0.45
        ? 2
        : 1;
    switch (phase) {
      case SowPhase.dig:
        _renderTrowel(
          canvas,
          hole + ui.Offset(0, (-4 + 2 * dip - (strike == null ? -bob : 0)) * c),
          down: true,
        );
      case SowPhase.sow:
        // Laid beside the mound, and the seed waiting over the hole.
        _renderTrowel(canvas, hole + const ui.Offset(-10, 2) * c, down: false);
        final drop = _seedDrop;
        if (drop == null) {
          SowingSprite.renderSeed(canvas, hole, 0, -8 + bob);
        }
      case SowPhase.pat:
        _renderTrowel(
          canvas,
          hole + ui.Offset(0, (-5 + 2 * dip - (strike == null ? -bob : 0)) * c),
          down: false,
          turning: _flip,
        );
      case SowPhase.water:
        break;
    }
    if (_seedDrop case final t?) {
      final k = t / seedTime;
      // Falls over the first 60%, then one little bounce.
      final y = k < 0.6
          ? -8 + 8 * (k / 0.6) * (k / 0.6)
          : -math.sin((k - 0.6) / 0.4 * math.pi) * 1.6;
      SowingSprite.renderSeed(canvas, hole, 0, y.roundToDouble());
    }
    final paint = ui.Paint()..isAntiAlias = false;
    for (final b in _bits) {
      if (b.t < b.delay) continue;
      final p = b.at;
      paint.color = b.fades ? b.color.withValues(alpha: 1 - b.share) : b.color;
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(p.dx),
          TerrariumArt.snapCoarse(p.dy),
          c,
          c,
        ),
        paint,
      );
    }
  }

  /// The trowel, point down ([down]) with its tip at [tip], or lying on
  /// its flat back with the blade's underside middle at [tip]; [turning]
  /// (seconds into [flip]) narrows it through its edge as it turns over.
  void _renderTrowel(
    ui.Canvas canvas,
    ui.Offset tip, {
    required bool down,
    double? turning,
  }) {
    final shape = down ? _pointDown : _flatBack;
    final outline = <(int, int)>{};
    for (final (x, y) in shape.keys) {
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final n = (x + dx, y + dy);
        if (!shape.containsKey(n)) outline.add(n);
      }
    }
    canvas.save();
    if (turning != null) {
      // Through its edge: thin in the middle of the turn.
      final k = (math.cos(turning / flipTime * math.pi * 2) + 1) / 2;
      final sx = (k * 4).round().clamp(1, 4) / 4;
      canvas
        ..translate(tip.dx, 0)
        ..scale(sx, 1)
        ..translate(-tip.dx, 0);
    }
    for (final (x, y) in outline) {
      _pixel(canvas, tip, x, y, Palette.ink0);
    }
    for (final MapEntry(key: (x, y), value: color) in shape.entries) {
      _pixel(canvas, tip, x, y, color);
    }
    canvas.restore();
  }

  /// The trowel point down, its tip at (0, 0), its handle leaning a
  /// little right: the blade (cool steel, lit on its left, darker on its
  /// right), a pale ferrule, the wooden handle.
  static final Map<(int, int), ui.Color> _pointDown = {
    for (var y = -6; y <= 0; y++)
      for (var x = -2; x <= 2; x++)
        if (x.abs() <= _bladeHalf(y)) (x, y): _steel(x),
    (0, -7): Palette.cream1,
    (1, -7): Palette.cream0,
    for (var y = -13; y <= -8; y++) ...{
      (y > -10 ? 0 : 1, y): Palette.wood13,
      (y > -10 ? 1 : 2, y): Palette.wood10,
    },
  };

  /// How far the blade reaches either side of its middle at row [y] (0 at
  /// the tip, -6 at its shoulder).
  static int _bladeHalf(int y) => y == 0
      ? 0
      : y == -1
      ? 1
      : y == -6
      ? 1
      : 2;

  /// The blade's steel at column [x] from its middle: lit on the sun's
  /// side.
  static ui.Color _steel(int x) => switch (x) {
    -2 => Palette.cream3,
    -1 => Palette.cream2,
    0 => Palette.dusk3,
    1 => Palette.dusk2,
    _ => Palette.dusk1,
  };

  /// The trowel on its flat back, the blade's underside middle at (0, 0),
  /// the handle rising off to the right.
  static final Map<(int, int), ui.Color> _flatBack = {
    (-6, 0): Palette.dusk2,
    for (var x = -5; x <= 3; x++) (x, 0): Palette.dusk1,
    for (var x = -5; x <= 3; x++)
      (x, -1): x < -2
          ? Palette.cream3
          : x < 0
          ? Palette.cream2
          : Palette.dusk3,
    (4, -1): Palette.cream1,
    (4, 0): Palette.cream0,
    for (var x = 5; x <= 10; x++) ...{
      (x, -1 - (x - 5) ~/ 2): Palette.wood13,
      (x, -(x - 5) ~/ 2): Palette.wood10,
    },
  };
}
