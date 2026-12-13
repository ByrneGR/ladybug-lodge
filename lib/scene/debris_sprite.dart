import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import '../world/debris.dart';
import 'depth.dart';
import 'scene_light.dart';
import 'sprite_batch.dart';

/// A piece of debris lying on the moss ([Debris]), lit in its kind's
/// [SpriteBatch] like a plant: its cell shows its look (mirrored if it's
/// flipped), on whole art pixels, hazed by the row it lies on. It sorts by
/// that row, a step behind anything standing on it, so a critter walking
/// over it treads on it.
class DebrisSprite extends PositionComponent with DepthSorted {
  DebrisSprite({required this.debris, required this.kind, required this.slot}) {
    size = Vector2(kind.size.width, kind.size.height);
    _follow();
  }

  final DebrisKind kind;

  /// Where it's lit, in its kind's batch.
  final SpriteSlot slot;

  /// The piece it shows, where it lies now ([moveTo]).
  Debris debris;

  /// Lies where [to] (the same piece) is now.
  void moveTo(Debris to) {
    debris = to;
    _follow();
  }

  /// How far from where it lies it's drawn, on whole art pixels: the
  /// pile's drag behind the rake ([TerrariumGame.pileLag]).
  ui.Offset get shift => _shift;
  ui.Offset _shift = ui.Offset.zero;
  set shift(ui.Offset to) {
    final whole = ui.Offset(to.dx.roundToDouble(), to.dy.roundToDouble());
    if (whole == _shift) return;
    _shift = whole;
    _follow();
  }

  /// Where it's drawn: where it lies (or, launched, where it's flying, or
  /// falling in, or hopping over the rake's tines).
  ui.Offset get at => _flying ?? debris.at + _shift - ui.Offset(_sway, _drop);

  /// A leaf's or frond's flutter down ([fallIn], [DebrisFall.flutter]):
  /// from [flutterHeight] art pixels up, over [flutterTime] seconds (each
  /// a range, picked per piece), rocking [flutterSwings] times each way
  /// by up to [flutterSway] (calming as it nears the moss) and turning
  /// over at each end of a rock, drifting in [flutterDrift] from the
  /// window's side as it comes down. It falls steadily and slows as it
  /// nears the moss.
  static const flutterHeight = (44.0, 58.0), flutterTime = (2.2, 3.0);
  static const flutterSwings = (2, 3), flutterSway = (3.0, 5.0);
  static const flutterDrift = (5.0, 11.0);

  /// A twig's drop ([DebrisFall.drop]): from [dropHeight], quickening
  /// over [dropTime], swaying [dropSway] at most; then it bounces once
  /// ([bounceHeight], over [bounceTime]).
  static const dropHeight = (30.0, 38.0), dropTime = (0.6, 0.75);
  static const dropSway = 1.0;
  static const bounceHeight = 2.0, bounceTime = 0.22;

  /// A fluttering piece settles onto the moss: a pixel's hop over
  /// [settleTime].
  static const settleTime = 0.18;

  /// How long a piece spilling back over the rake's tines takes to hop
  /// over them ([tumble]), and how high it hops.
  static const tumbleTime = 0.28, tumbleHeight = 3.0;

  /// Called once a falling piece lands on the moss, where it lies.
  void Function(ui.Offset at)? onLanded;

  _Fall? _fall;
  double _hopFor = 0, _hopHeight = 0;
  double? _hopping;
  double _drop = 0, _sway = 0;

  /// Whether it's still on its way onto the moss: waiting its turn,
  /// falling or settling ([fallIn]).
  bool get dropping => _fall != null;

  /// Whether it's waiting its turn to fall in, not shown yet.
  bool get waiting => (_fall?.t ?? 0) < 0;

  /// How high above where it lies it's drawn (whole art pixels), as it
  /// falls in or hops.
  double get lift => _drop;

  /// How big its shadow on the moss is, as a share of its full size: none
  /// while it waits to fall, small high up and growing as it comes down,
  /// in quarters so the art is relit only so often.
  double get shadowShare {
    final f = _fall;
    if (f == null) return 1;
    if (f.t < 0) return 0;
    final k = 1 - _drop / f.height;
    return math.max(0.25, (k.clamp(0.0, 1.0) * 4).ceil() / 4);
  }

  /// It's just appeared on the moss (a plant shed it, or it's the new
  /// day's litter): after [delay] seconds (not shown until then) it falls
  /// onto where it lies as its kind falls ([DebrisKind.fall]), on whole
  /// art pixels, and calls [onLanded]. Its fall is its own, seeded by its
  /// id, so pieces falling together don't fall alike.
  void fallIn({double delay = 0}) {
    final r = math.Random(debris.id * 7919 + 17);
    double pick((double, double) range) =>
        range.$1 + (range.$2 - range.$1) * r.nextDouble();
    final flutter = kind.fall == DebrisFall.flutter;
    _fall = _Fall(
      flutter: flutter,
      t: -delay,
      time: pick(flutter ? flutterTime : dropTime),
      height: pick(flutter ? flutterHeight : dropHeight),
      swings: flutter
          ? flutterSwings.$1 +
                r.nextInt(flutterSwings.$2 - flutterSwings.$1 + 1)
          : 1,
      sway: flutter ? pick(flutterSway) : dropSway,
      drift: flutter ? pick(flutterDrift) : 0,
      phase: r.nextBool() ? 1 : -1,
    );
    _hopping = null;
    _stepFall(0);
  }

  /// It spilled back over the rake's tines to where it lies: it hops up
  /// [tumbleHeight] and down in a half sine over [tumbleTime], on whole
  /// art pixels, without swaying.
  void tumble() {
    if (_fall != null) return;
    _hop(tumbleHeight, tumbleTime);
  }

  void _hop(double height, double time) {
    _hopping = 0;
    _hopHeight = height;
    _hopFor = time;
    _stepHop(0);
  }

  void _stepHop(double dt) {
    final t0 = _hopping;
    if (t0 == null) return;
    final t = t0 + dt;
    if (t >= _hopFor) {
      _hopping = null;
      _drop = 0;
    } else {
      _hopping = t;
      _drop = (_hopHeight * math.sin(t / _hopFor * math.pi)).roundToDouble();
    }
    _sway = 0;
    _follow();
  }

  void _stepFall(double dt) {
    final f = _fall;
    if (f == null) return;
    f.t += dt;
    if (f.t < 0) {
      _drop = f.height;
      _sway = 0;
    } else if (f.t >= f.time) {
      _fall = null;
      _drop = _sway = 0;
      _flipped = null;
      if (f.flutter) {
        _hop(1, settleTime);
      } else {
        _hop(bounceHeight, bounceTime);
      }
      onLanded?.call(debris.at);
      return;
    } else {
      final k = f.t / f.time;
      if (f.flutter) {
        // Steady at first, slowing to land.
        _drop = (f.height * (1 - math.sin(k * math.pi / 2))).roundToDouble();
        final rock = math.sin(k * f.swings * 2 * math.pi) * f.phase;
        _sway = (f.sway * math.sqrt(1 - k) * rock - f.drift * (1 - k))
            .roundToDouble();
        // It turns over at each end of a rock: an even number of times
        // in all, so it lands as it lies.
        _flipped = (k * f.swings * 2 + 0.5).floor().isOdd;
      } else {
        _drop = (f.height * (1 - k * k)).roundToDouble();
        _sway = (f.sway * math.sin(k * math.pi * 2)).roundToDouble();
        _flipped = null;
      }
    }
    _follow();
  }

  /// Whether it's drawn turned over from how it lies, mid-flutter.
  bool? _flipped;

  /// Its canvas's top-left in the jar, on whole art pixels.
  ui.Offset get topLeft {
    final p = at - kind.middle;
    return ui.Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
  }

  void _follow() {
    final p = topLeft;
    position = Vector2(p.dx, p.dy);
    slot
      ..cell = kind.cell(debris.look, flip: debris.flip != (_flipped ?? false))
      ..offset = p
      ..depth = SceneLight.depthOfRow(debris.at.dy);
    if (_flying == null) updateDepth();
  }

  /// How fast launched debris falls, in art pixels a second each second:
  /// hardly at all, so it skims off flat and fast like an air hockey puck
  /// rather than arcing down.
  static const gravity = 30.0;

  /// How long a launched piece flies before it's gone, in seconds, if it
  /// hasn't left the jar's art by then.
  static const flightLife = 4.0;

  /// A launch goes [flingBoost] times as fast as the flick, and at least
  /// [flingMin] (art pixels a second), so even a little flick sends the
  /// heap shooting off the screen.
  static const flingBoost = 2.2, flingMin = 520.0;

  /// How far a launched heap fans out (radians either side of its way),
  /// and the little pop up off the moss it starts with (art pixels a
  /// second, up).
  static const flingSpread = 0.12, flingPop = 24.0;

  /// The velocity a piece flicked at [flick] (the rake's way times its
  /// speed) is launched at, given [r] and [s], each 0 to 1: boosted, fanned
  /// out a little and popped up off the moss.
  static ui.Offset flingOf(ui.Offset flick, double r, double s) {
    if (flick.distance == 0) return ui.Offset.zero;
    final speed =
        math.max(flick.distance * flingBoost, flingMin) * (0.9 + 0.2 * r);
    final angle = flick.direction + (s * 2 - 1) * flingSpread;
    return ui.Offset.fromDirection(angle, speed) +
        ui.Offset(0, -flingPop * (0.5 + r));
  }

  ui.Offset? _flying;
  ui.Offset _velocity = ui.Offset.zero;
  double _flown = 0;

  /// Whether it's been launched off the moss ([launch]).
  bool get launched => _flying != null;

  /// Launches it off the moss at [velocity] (art pixels a second): it
  /// skims off over everything on the ground and away, then it's
  /// removed. Its piece is already gone from the litter.
  void launch(ui.Offset velocity) {
    _flying = at;
    _velocity = velocity;
    _flown = 0;
    priority = Depth.guide - 2;
    _follow();
  }

  @override
  void update(double dt) {
    _stepFall(dt);
    _stepHop(dt);
    final p = _flying;
    if (p == null) return;
    _flown += dt;
    _flying = p + _velocity * dt;
    _velocity = _velocity.translate(0, gravity * dt);
    _follow();
    final bounds = ui.Offset.zero & TerrariumArt.size;
    if (_flown >= flightLife || !bounds.inflate(20).contains(_flying!)) {
      removeFromParent();
    }
  }

  @override
  double get footY => debris.at.dy - 1 / 16;

  @override
  void render(ui.Canvas canvas) {
    if (!waiting) slot.render(canvas);
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}

/// A piece's fall onto the moss ([DebrisSprite.fallIn]): its own pace,
/// height and rocking, and how far in it is ([t], seconds; below 0 while
/// it waits its turn).
class _Fall {
  _Fall({
    required this.flutter,
    required this.t,
    required this.time,
    required this.height,
    required this.swings,
    required this.sway,
    required this.drift,
    required this.phase,
  });

  final bool flutter;
  double t;
  final double time, height, sway, drift;
  final int swings, phase;
}
