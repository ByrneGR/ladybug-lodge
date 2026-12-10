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
  /// dropping in).
  ui.Offset get at => _flying ?? debris.at + _shift - ui.Offset(_sway, _drop);

  /// How long a shed piece takes to drop onto the moss ([dropIn]), in
  /// seconds, from how high (art pixels), swaying how far either way.
  static const dropTime = 0.6, dropHeight = 10.0, dropSway = 1.5;

  /// How long a piece spilling back over the rake's tines takes to hop
  /// over them ([tumble]), and how high it hops.
  static const tumbleTime = 0.28, tumbleHeight = 3.0;

  double? _dropping;
  double _drop = 0, _sway = 0;
  double _dropTime = dropTime;
  bool _hop = false;

  /// Whether it's still dropping onto the moss.
  bool get dropping => _dropping != null;

  /// A plant just shed it: it drops onto where it lies from [dropHeight]
  /// above, easing faster as it falls and swaying a little, on whole art
  /// pixels.
  void dropIn() {
    _dropping = 0;
    _dropTime = dropTime;
    _hop = false;
    _step(0);
  }

  /// It spilled back over the rake's tines to where it lies: it hops up
  /// [tumbleHeight] and down in a half sine over [tumbleTime], on whole
  /// art pixels, without swaying.
  void tumble() {
    _dropping = 0;
    _dropTime = tumbleTime;
    _hop = true;
    _step(0);
  }

  void _step(double dt) {
    final t0 = _dropping;
    if (t0 == null) return;
    final t = t0 + dt;
    if (t >= _dropTime) {
      _dropping = null;
      _drop = _sway = 0;
    } else {
      _dropping = t;
      final k = t / _dropTime;
      if (_hop) {
        _drop = (tumbleHeight * math.sin(k * math.pi)).roundToDouble();
        _sway = 0;
      } else {
        _drop = (dropHeight * (1 - k * k)).roundToDouble();
        _sway = (dropSway * math.sin(k * math.pi * 2)).roundToDouble();
      }
    }
    _follow();
  }

  /// Its canvas's top-left in the jar, on whole art pixels.
  ui.Offset get topLeft {
    final p = at - kind.middle;
    return ui.Offset(p.dx.roundToDouble(), p.dy.roundToDouble());
  }

  void _follow() {
    final p = topLeft;
    position = Vector2(p.dx, p.dy);
    slot
      ..cell = kind.cellOf(debris)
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
    _step(dt);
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
  void render(ui.Canvas canvas) => slot.render(canvas);

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
