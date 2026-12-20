import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';
import 'watering.dart';

/// While the mister's out, each grown plant wanting mist
/// (`TerrariumGame.wantsMistZones`) shows its mist zones
/// (`TerrariumGame.mistZones`): an empty dew drop on its foliage per zone,
/// a bright outline in a dark edge, breathing, bobbing and sending a ripple
/// out in a wave round the plant so they read as a set to fill. The
/// mist settling on one fills it ([filled]): it fills from the bottom up
/// with water, hops, and a ring and sparkles burst from it; a full one
/// stays, glinting, so it's plain what's left. Once all are full the plant
/// glows with dew, and every drop bursts into it ([burst]). All on whole
/// coarse pixels at [Depth.guide], in the watering drop's sky blues; with
/// Reduce Motion the drops hold still and nothing bursts.
class MistZoneGuide extends Component with HasGameReference<TerrariumGame> {
  MistZoneGuide() : super(priority: Depth.guide);

  /// The drop, as rows of coarse pixels ([TerrariumArt.coarse]): `.`
  /// clear, `o` its outline, `d`, `w` and `l` its water dark to light, `g`
  /// its glint (the watering guide's colors).
  static const drop = [
    '..o..',
    '.olo.',
    '.owo.',
    'ogwwo',
    'owwdo',
    'owddo',
    '.ooo.',
  ];

  /// Where the drop's middle is in it, coarse pixels.
  static const middle = (x: 2, y: 4);

  /// Seconds a breath of the empty drops takes, and how far apart round
  /// the plant their breaths are (radians), so they light in a wave.
  static const breath = 1.6, waveStep = 1.1;

  /// The ripple each empty drop sends out once a breath, in its turn: how
  /// far it starts and reaches, coarse pixels, and the share of a breath
  /// it lasts.
  static const rippleFrom = 3.0, rippleTo = 7.0, rippleShare = 0.55;

  /// Seconds a drop takes to fill, and to hop and settle once it has, and
  /// how high it hops, coarse pixels.
  static const fillTime = 0.16, hopTime = 0.32, hopHeight = 2.0;

  /// A burst's ring: how long, how far it reaches (coarse pixels); its
  /// sparkles: how many, how long, how fast (coarse pixels a second).
  static const ringLife = 0.42, burstReach = 8.0;
  static const sparkles = 7, sparkleLife = 0.5, sparkleSpeed = 22.0;

  /// The glowing plant's burst: its rings reach further and it throws more
  /// sparkles.
  static const glowReach = 11.0, glowSparkles = 10;

  double _t = 0;

  /// When each drop filled, by plant plot and zone.
  final _filledAt = <(String, int), double>{};

  final _rings = <({ui.Offset at, double t, double reach})>[];
  final _sparks = <({ui.Offset at, ui.Offset v, double t, ui.Color color})>[];
  final _random = math.Random(57);

  static const _sparkColors = [Palette.cream3, Palette.room103, Palette.room94];

  /// Zone [zone] of [plant] just filled.
  void filled(PlantSprite plant, int zone) {
    _filledAt[(plant.plant.plot, zone)] = _t;
    _pop(_coarse(game.mistZoneAt(plant, zone)), burstReach, sparkles);
  }

  /// [plant] was misted: its drops burst into its glow.
  void burst(PlantSprite plant) {
    final zones = game.mistZones(plant.type);
    for (var i = 0; i < zones.length; i++) {
      _filledAt.remove((plant.plant.plot, i));
      _pop(_coarse(game.mistZoneAt(plant, i)), glowReach, glowSparkles);
    }
  }

  static ui.Offset _coarse(ui.Offset art) =>
      art / TerrariumArt.coarse.toDouble();

  void _pop(ui.Offset at, double reach, int count) {
    if (game.reduceMotion) return;
    _rings.add((at: at, t: 0, reach: reach));
    for (var i = 0; i < count; i++) {
      final a = 2 * math.pi * (i + _random.nextDouble() * 0.6) / count;
      final speed = sparkleSpeed * (0.6 + 0.6 * _random.nextDouble());
      _sparks.add((
        at: at,
        v: ui.Offset(math.cos(a), math.sin(a) - 0.4) * speed,
        t: 0,
        color: _sparkColors[_random.nextInt(_sparkColors.length)],
      ));
    }
  }

  /// Whether anything's still bursting (tests).
  bool get bursting => _rings.isNotEmpty || _sparks.isNotEmpty;

  @override
  void update(double dt) {
    _t += dt;
    for (var i = _rings.length - 1; i >= 0; i--) {
      final r = _rings[i];
      if (r.t + dt >= ringLife) {
        _rings.removeAt(i);
      } else {
        _rings[i] = (at: r.at, t: r.t + dt, reach: r.reach);
      }
    }
    for (var i = _sparks.length - 1; i >= 0; i--) {
      final s = _sparks[i];
      final t = s.t + dt;
      if (t >= sparkleLife) {
        _sparks.removeAt(i);
        continue;
      }
      final slow = math.pow(0.02, dt).toDouble();
      _sparks[i] = (
        at: s.at + s.v * dt,
        v: s.v * slow + ui.Offset(0, 24 * dt),
        t: t,
        color: s.color,
      );
    }
    if (!game.misting) _filledAt.clear();
  }

  static void _dot(ui.Canvas canvas, double x, double y, ui.Paint paint) =>
      canvas.drawRect(
        ui.Rect.fromLTWH(x.floorToDouble(), y.floorToDouble(), 1, 1),
        paint,
      );

  @override
  void render(ui.Canvas canvas) {
    final paint = ui.Paint()..isAntiAlias = false;
    const k = TerrariumArt.coarse * 1.0;
    canvas
      ..save()
      ..scale(k);
    if (game.misting) {
      for (final s in game.plantSprites) {
        if (!game.wantsMistZones(s)) continue;
        final fill = game.mistFill[s.plant.plot];
        final zones = game.mistZones(s.type);
        for (var i = 0; i < zones.length; i++) {
          final at = _coarse(game.mistZoneAt(s, i));
          final full = fill?.filled.contains(i) ?? false;
          if (full) {
            _renderFull(
              canvas,
              paint,
              at,
              _t - (_filledAt[(s.plant.plot, i)] ?? -9),
              i,
            );
          } else {
            _renderEmpty(canvas, paint, at, i);
          }
        }
      }
    }
    for (final r in _rings) {
      final k = r.t / ringLife;
      final ease = 1 - (1 - k) * (1 - k);
      final radius = 3 + (r.reach - 3) * ease;
      paint.color = Palette.cream3.withValues(alpha: 0.85 * (1 - k));
      final count = math.max(10, (radius * 2 * math.pi / 1.6).round());
      final dots = <(int, int)>{
        for (var j = 0; j < count; j++)
          (
            (r.at.dx + radius * math.cos(2 * math.pi * j / count)).round(),
            (r.at.dy + radius * math.sin(2 * math.pi * j / count)).round(),
          ),
      };
      for (final (x, y) in dots) {
        _dot(canvas, x.toDouble(), y.toDouble(), paint);
      }
    }
    for (final s in _sparks) {
      paint.color = s.color.withValues(alpha: 1 - s.t / sparkleLife);
      _dot(canvas, s.at.dx, s.at.dy, paint);
    }
    canvas.restore();
  }

  /// How lit empty drop [zone] is now in its wave, 0 to 1.
  double _wave(int zone) => game.reduceMotion
      ? 1
      : 0.5 + 0.5 * math.sin(2 * math.pi * _t / breath - zone * waveStep);

  void _renderEmpty(ui.Canvas canvas, ui.Paint paint, ui.Offset at, int zone) {
    final k = _wave(zone);
    final still = game.reduceMotion;
    final cx = at.dx.roundToDouble(), cy = at.dy.roundToDouble();
    // A ripple out of it once a breath, in its turn round the plant.
    if (!still) {
      final phase =
          ((_t / breath - zone * waveStep / (2 * math.pi)) % 1 + 1) % 1;
      if (phase < rippleShare) {
        final q = phase / rippleShare;
        final r =
            rippleFrom + (rippleTo - rippleFrom) * (1 - (1 - q) * (1 - q));
        paint.color = Palette.cream3.withValues(alpha: 0.7 * (1 - q));
        final count = math.max(10, (r * 2 * math.pi / 1.6).round());
        final ring = <(int, int)>{
          for (var j = 0; j < count; j++)
            (
              (cx + r * math.cos(2 * math.pi * j / count)).round(),
              (cy + r * math.sin(2 * math.pi * j / count)).round(),
            ),
        };
        for (final (x, y) in ring) {
          _dot(canvas, x.toDouble(), y.toDouble(), paint);
        }
      }
    }
    // The empty drop: a bright outline in a dark edge, barely filled,
    // bobbing a coarse pixel on its wave.
    final up = !still && k > 0.5 ? 1.0 : 0.0;
    final left = cx - middle.x, top = cy - middle.y - up;
    paint.color = Palette.ink0.withValues(alpha: 0.4 + 0.15 * k);
    for (final (r, c) in _halo) {
      _dot(canvas, left + c, top + r, paint);
    }
    final outline = ui.Color.lerp(Palette.room94, Palette.cream3, k)!;
    for (var r = 0; r < drop.length; r++) {
      for (var c = 0; c < drop[r].length; c++) {
        final ch = drop[r][c];
        if (ch == '.') continue;
        paint.color = ch == 'o'
            ? outline
            : Palette.room94.withValues(alpha: 0.2 + 0.15 * k);
        _dot(canvas, left + c, top + r, paint);
      }
    }
  }

  /// A full drop, [since] seconds after it filled: its water rising from
  /// the bottom, then a hop, then sitting glinting now and then.
  void _renderFull(
    ui.Canvas canvas,
    ui.Paint paint,
    ui.Offset at,
    double since,
    int zone,
  ) {
    final still = game.reduceMotion;
    final cx = at.dx.roundToDouble(), cy = at.dy.roundToDouble();
    final level = still ? 1.0 : (since / fillTime).clamp(0.0, 1.0);
    final hop = still || since < fillTime || since > fillTime + hopTime
        ? 0.0
        : math.sin(math.pi * (since - fillTime) / hopTime) * hopHeight;
    final left = cx - middle.x, top = cy - middle.y - hop.roundToDouble();
    final waterFrom = drop.length - (drop.length * level).ceil();
    paint.color = WaterSplash.glint.withValues(alpha: WateringGuide.haloAlpha);
    for (final (r, c) in _halo) {
      _dot(canvas, left + c, top + r, paint);
    }
    for (var r = 0; r < drop.length; r++) {
      for (var c = 0; c < drop[r].length; c++) {
        final ch = drop[r][c];
        if (ch == '.') continue;
        if (ch != 'o' && r < waterFrom) {
          paint.color = Palette.room103.withValues(alpha: 0.3);
        } else {
          paint.color = WateringGuide.colors[ch]!;
        }
        _dot(canvas, left + c, top + r, paint);
      }
    }
    // Now and then a glint twinkles at its shoulder.
    final twinkle = still ? 0.0 : ((_t * 0.7 + zone * 0.37) % 1);
    if (level >= 1 && twinkle < 0.12) {
      paint.color = Palette.cream3;
      _dot(canvas, left + 1, top + 3, paint);
      _dot(canvas, left + 1, top + 2, paint);
    }
  }

  /// The clear pixels touching the drop's sides: a full drop's halo.
  static final List<(int, int)> _halo = () {
    bool inside(int r, int c) =>
        r >= 0 &&
        r < drop.length &&
        c >= 0 &&
        c < drop[r].length &&
        drop[r][c] != '.';
    return [
      for (var r = -1; r <= drop.length; r++)
        for (var c = -1; c <= drop.first.length; c++)
          if (!inside(r, c) &&
              (inside(r - 1, c) ||
                  inside(r + 1, c) ||
                  inside(r, c - 1) ||
                  inside(r, c + 1)))
            (r, c),
    ];
  }();
}
