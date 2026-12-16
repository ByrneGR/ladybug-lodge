import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import 'depth.dart';
import 'press_hint.dart';
import 'terrarium_game.dart';
import 'warm_ring.dart';

/// A spot in the jar the idle nudge can point a finger at, paired with the
/// milestones that want it tapped (`spotToNudge` in the screen):
/// [wantsBug], a bug that wants a thing, to open its card and see what it
/// wants; [readyBug], a bug glowing ready to grow up; [nectar], a drop of
/// nectar to pick.
enum JarSpot { letter, ball, wantsBug, readyBug, nectar }

/// The idle nudge's finger in the jar (`TerrariumGame.tapHint`): the
/// egg's [PressHint] hand tapping on a spot ([TerrariumGame.tapHintAt]),
/// following it as it moves, with a ring of cream pixels rippling out each
/// time its tip lands. It fades in, over everything on the ground
/// ([Depth.guide]). With Reduce Motion it rests pressed down, no ripple.
class TapHint extends Component with HasGameReference<TerrariumGame> {
  TapHint() : super(priority: Depth.guide + 3);

  /// Seconds a tap takes: hovering, coming down, resting on it, lifting.
  static const cycle = 1.5;
  static const downAt = 0.55, downFor = 0.12, holdFor = 0.18, upFor = 0.2;

  /// How long it takes to fade in.
  static const fadeIn = 0.4;

  /// The ripple: how long it spreads, and its widest, in art pixels.
  static const rippleFor = 0.6, rippleReach = 12;

  double _time = 0;
  JarSpot? _was;

  /// How far down it is [t] seconds into its taps, 0 (hovering) to 1 (its
  /// tip on the spot); 1 with Reduce Motion ([calm]).
  static double pressAt(double t, {bool calm = false}) {
    if (calm) return 1;
    final k = t % cycle;
    if (k < downAt) return 0;
    if (k < downAt + downFor) return _ease((k - downAt) / downFor);
    if (k < downAt + downFor + holdFor) return 1;
    final up = k - downAt - downFor - holdFor;
    if (up < upFor) return 1 - _ease(up / upFor);
    return 0;
  }

  static double _ease(double k) => k * k * (3 - 2 * k);

  /// How far its ripple has spread at [t], 0 to 1, or null between taps.
  static double? rippleAt(double t) {
    final since = t % cycle - (downAt + downFor);
    if (since < 0 || since >= rippleFor) return null;
    return since / rippleFor;
  }

  @override
  void update(double dt) {
    final spot = game.tapHint;
    if (spot != _was) {
      _was = spot;
      _time = 0;
    }
    if (spot != null) _time += dt;
  }

  @override
  void render(ui.Canvas canvas) {
    final spot = game.tapHint;
    if (spot == null) return;
    final at = game.tapHintAt(spot);
    if (at == null) return;
    final calm = game.reduceMotion;
    final fade = calm ? 1.0 : (_time / fadeIn).clamp(0.0, 1.0);
    final shown = ui.Offset(at.dx.roundToDouble(), at.dy.roundToDouble());
    if (!calm) {
      if (rippleAt(_time) case final k?) {
        final r = 3 + (rippleReach * k).round();
        final paint = ui.Paint()
          ..isAntiAlias = false
          ..color = Palette.cream3.withValues(alpha: fade * (1 - k) * 0.9);
        for (final b in RingPixels.of(r, r, 1).band) {
          final p = shown + b.at;
          canvas.drawRect(ui.Rect.fromLTWH(p.dx, p.dy, 1, 1), paint);
        }
      }
    }
    final press = pressAt(_time, calm: calm);
    if (fade < 1) {
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, fade),
      );
    }
    PressHint.render(canvas, shown, press);
    if (fade < 1) canvas.restore();
  }
}
