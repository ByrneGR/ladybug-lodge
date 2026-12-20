import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'critter_sprite.dart';
import 'depth.dart';

/// A stage's follow spot on a bug taking its first flight
/// ([Wander.firstFlight]), so the moment it's been growing up to reads as
/// one: as it gathers itself the room dims round it and a soft beam of
/// light comes down on it from above the window, and all the way round
/// its flight the beam follows it, a step behind, as a spot operator's
/// would ([follow]), with a pool of light on the ground under it. Once it
/// lands the room comes back up over [fadeOut]. Soft light, so smooth;
/// just under the sparks ([FirstFlightSparks]), over everything on the
/// ground. A first flight never starts with Reduce Motion, so neither does
/// this.
class FlightSpotlight extends Component {
  FlightSpotlight({required this.critter}) : super(priority: Depth.guide - 1) {
    _at = heart;
  }

  final CritterSprite critter;

  /// How much the room round it dims at full (0 none, 1 to [dimColor]).
  static const dimMost = 0.5;

  /// The room's dimmed color, multiplied over it: a soft plum dusk.
  static const dimColor = Palette.ink0;

  /// The lit circle round it: whole inside [spotInside], dimmed fully
  /// from [spotOutside] (art pixels).
  static const spotInside = 30.0, spotOutside = 78.0;

  /// The beam: from [sourceAbove] art pixels over the room's top, offset
  /// [sourceLeft] toward the sun's side, as wide as [sourceWidth] there and
  /// [spotInside] at the bug, at most [beamAlpha] bright.
  static const sourceAbove = 40.0, sourceLeft = 60.0, sourceWidth = 14.0;
  static const beamAlpha = 0.28;

  /// The halo round the bug and the pool on the ground under it.
  static const haloAlpha = 0.32, poolAlpha = 0.35;

  /// How quickly the spot catches up with it (per second): it lags a
  /// little, so it reads as followed rather than glued on.
  static const follow = 7.0;

  /// Seconds the room takes to come back up once it lands.
  static const fadeOut = 0.9;

  static const _light = Palette.cream3;

  late ui.Offset _at;

  /// Seconds since its first flight ended (null till it has).
  double? _after;

  /// How strong the spot is, 0 to 1.
  double get strength {
    final w = critter.wander;
    if (w.gathering case final g?) return g * g * (3 - 2 * g);
    if (w.onFirstFlight) return 1;
    final a = _after;
    if (a == null) return 0;
    final u = (1 - a / fadeOut).clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  /// Where the spot is centered, in art pixels.
  ui.Offset get at => _at;

  /// Where its heart is drawn: the middle of its body, in art pixels.
  ui.Offset get heart =>
      critter.topLeft +
      ui.Offset(critter.stage.size.width / 2, critter.stage.size.height * 0.55);

  @override
  void update(double dt) {
    final w = critter.wander;
    _at += (heart - _at) * (1 - math.exp(-follow * dt));
    if (w.gathering == null && !w.onFirstFlight) {
      _after = (_after ?? 0) + dt;
      if (_after! >= fadeOut) removeFromParent();
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final s = strength;
    if (s <= 0) return;
    final room = TerrariumArt.roomRect.inflate(40);

    // The room dimmed round a lit circle.
    final dim = ui.Color.lerp(
      const ui.Color(0xFFFFFFFF),
      dimColor,
      dimMost * s,
    )!;
    canvas.drawRect(
      room,
      ui.Paint()
        ..blendMode = ui.BlendMode.multiply
        ..shader = ui.Gradient.radial(
          _at,
          spotOutside,
          [const ui.Color(0xFFFFFFFF), const ui.Color(0xFFFFFFFF), dim],
          [0, spotInside / spotOutside, 1],
        ),
    );

    // The beam coming down on it from above.
    final source = ui.Offset(_at.dx - sourceLeft, room.top - sourceAbove);
    final down = _at - source;
    final across = ui.Offset(-down.dy, down.dx) / down.distance;
    final beam = ui.Path()
      ..moveTo(
        source.dx + across.dx * sourceWidth / 2,
        source.dy + across.dy * sourceWidth / 2,
      )
      ..lineTo(_at.dx + across.dx * spotInside, _at.dy + across.dy * spotInside)
      ..lineTo(_at.dx - across.dx * spotInside, _at.dy - across.dy * spotInside)
      ..lineTo(
        source.dx - across.dx * sourceWidth / 2,
        source.dy - across.dy * sourceWidth / 2,
      )
      ..close();
    canvas.drawPath(
      beam,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..shader = ui.Gradient.linear(
          source,
          _at,
          [
            _light.withValues(alpha: 0),
            _light.withValues(alpha: beamAlpha * 0.5 * s),
            _light.withValues(alpha: beamAlpha * s),
          ],
          [0, 0.6, 1],
        ),
    );

    // The halo round it.
    canvas.drawCircle(
      _at,
      spotInside,
      ui.Paint()
        ..blendMode = ui.BlendMode.screen
        ..shader = ui.Gradient.radial(
          _at,
          spotInside,
          [
            _light.withValues(alpha: haloAlpha * s),
            _light.withValues(alpha: haloAlpha * 0.4 * s),
            _light.withValues(alpha: 0),
          ],
          [0, 0.6, 1],
        ),
    );

    // The pool on the ground under it, smaller the higher it is.
    final high = (critter.lift / 60).clamp(0.0, 1.0);
    final ground = critter.at;
    final w = 50 - 18 * high, h = 12 - 4 * high;
    canvas
      ..save()
      ..translate(ground.dx, ground.dy)
      ..scale(1, h / w)
      ..drawCircle(
        ui.Offset.zero,
        w / 2,
        ui.Paint()
          ..blendMode = ui.BlendMode.screen
          ..shader = ui.Gradient.radial(
            ui.Offset.zero,
            w / 2,
            [
              _light.withValues(alpha: poolAlpha * s),
              _light.withValues(alpha: poolAlpha * 0.5 * s),
              _light.withValues(alpha: 0),
            ],
            [0, 0.5, 1],
          ),
      )
      ..restore();
  }
}
