import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'depth.dart';
import 'plant_sprite.dart';
import 'terrarium_game.dart';

/// The sparkle bursts of misting a plant's sections (the sections
/// themselves glow round the plant, `PlantSprite._renderSections`): a
/// section filling ([filled]) throws a ring and sparkles from its zone's
/// middle, and the plant glowing with dew bursts from every zone at once
/// ([burst]). On whole coarse pixels at [Depth.guide], in the dew's
/// creams and sky blues; none with Reduce Motion.
class MistZoneGuide extends Component with HasGameReference<TerrariumGame> {
  MistZoneGuide() : super(priority: Depth.guide);

  /// A burst's ring: how long, how far it reaches (coarse pixels); its
  /// sparkles: how many, how long, how fast (coarse pixels a second).
  static const ringLife = 0.42, burstReach = 8.0;
  static const sparkles = 7, sparkleLife = 0.5, sparkleSpeed = 22.0;

  /// The glowing plant's burst: its rings reach further and it throws more
  /// sparkles.
  static const glowReach = 11.0, glowSparkles = 10;

  final _rings = <({ui.Offset at, double t, double reach})>[];
  final _sparks = <({ui.Offset at, ui.Offset v, double t, ui.Color color})>[];
  final _random = math.Random(57);

  static const _sparkColors = [Palette.cream3, Palette.room103, Palette.room94];

  /// Zone [zone]'s section of [plant] just filled.
  void filled(PlantSprite plant, int zone) {
    _pop(_coarse(game.mistZoneAt(plant, zone)), burstReach, sparkles);
  }

  /// [plant] was misted: every section bursts into its glow.
  void burst(PlantSprite plant) {
    final zones = game.mistZones(plant.type);
    for (var i = 0; i < zones.length; i++) {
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
}
