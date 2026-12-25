import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import 'debris_sprite.dart';
import 'depth.dart';
import 'layers/rope_basket.dart';

/// The raked pile flung out the window as one bundle, the basket's
/// target (`docs/rope-basket-plan.md`): its pieces fly as one clump,
/// tumbling round each other ([offsets], turning [spinRate] a second),
/// along one flight ([DebrisSprite.sweptAt] to the sill, then
/// [DebrisSprite.outsideAt] off into the view, keeping its size longer
/// than a lone piece, [halfAt], [speckAt]), trailing a wide comet's tail
/// of glints and shedding gold sparks. Near the basket it's drawn in
/// ([RopeBasket.pullOf] with [pullReach]) and drops in whole
/// ([RopeBasket.catchBundle]): one hit, all or nothing.
///
/// [TerrariumGame] steps it ([step]) before the scene moves, so its pieces
/// are drawn where it is this frame. It draws only its tail and sparks.
class PileBundle extends Component {
  PileBundle({
    required this.from,
    required ui.Offset gate,
    required List<DebrisSprite> pieces,
    this.basket,
  }) : way = _unit(gate - from),
       _pieces = pieces,
       super(priority: Depth.guide - 3) {
    final n = pieces.length;
    for (final (i, p) in pieces.indexed) {
      final r = math.Random(p.debris.id * 7919 + 31);
      final a = i / math.max(1, n) * 2 * math.pi + r.nextDouble() * 0.6;
      final reach = n <= 1
          ? 0.0
          : i == 0 && n >= 5
          ? 0.0
          : math.min(spreadMost, 3.0 + n * 0.8) *
                (0.75 + r.nextDouble() * 0.25);
      _offsets.add(ui.Offset(math.cos(a), math.sin(a)) * reach);
      p.rideIn(this);
    }
    _place();
  }

  static ui.Offset _unit(ui.Offset v) =>
      v.distance == 0 ? const ui.Offset(0, -1) : v / v.distance;

  /// Where the pile lay (its middle), and the way it was flung: toward
  /// where it crosses the sill ([DebrisSprite.windowGate]), dead straight,
  /// so it passes the basket's height on the line the finger flicked.
  final ui.Offset from, way;

  /// The basket it may drop into.
  final RopeBasket? basket;

  final List<DebrisSprite> _pieces;
  final _offsets = <ui.Offset>[];

  /// How far from the bundle's middle its pieces ride, at most, and how
  /// far out its halo of magic turns.
  static const spreadMost = 8.0, haloReach = 17.0;

  /// How fast it tumbles, radians a second, as it sets off (slowing with
  /// it out the window).
  static const spinRate = 9.0;

  /// Out the window it stays whole till [halfAt], half size till
  /// [speckAt], and is gone by [life] seconds.
  static const halfAt = 0.42, speckAt = 1.0, life = 2.6;

  /// Near the basket: drawn in from [pullReach], in at [catchReach], both
  /// less the smaller the basket ([RopeBasket.reach]).
  static const pullReach = 30.0, catchReach = 9.0;

  /// Its tail's length (points), and how often it sheds a spark.
  static const tailLength = 12, sparkEvery = 0.03;

  /// Seconds since it was flung.
  double get time => _t;
  double _t = 0;

  /// Where its middle is now.
  ui.Offset get at => _at;
  late ui.Offset _at = from;

  /// Once through the window: where, which way and how fast it went
  /// through, and how long since.
  ui.Offset? _outFrom, _outWay;
  double _outSpeed = 0, _outT = 0;
  bool get outside => _outFrom != null;

  /// How far the basket has drawn it aside.
  ui.Offset _pull = ui.Offset.zero;

  double _spin = 0, _scale = 1, _alpha = 1;
  double _shed = 0;

  /// Whether it dropped into the basket.
  bool get caught => _caught;
  bool _caught = false;

  /// Whether it's done: caught, or gone into the distance (its sparks
  /// still fading).
  bool get done => _done;
  bool _done = false;

  final _tail = <ui.Offset>[];
  final _sparks = <_Spark>[];
  final _random = math.Random(5);

  /// Moves it on [dt] seconds, and its pieces with it.
  void step(double dt) {
    _stepSparks(dt);
    if (_done) {
      if (_sparks.isEmpty) removeFromParent();
      return;
    }
    _t += dt;
    final was = _at;
    if (_outFrom case final o?) {
      _outT += dt;
      final now = DebrisSprite.outsideAt(
        o,
        _outWay!,
        _outT,
        speed: _outSpeed,
        half: halfAt,
        speck: speckAt,
        life: life,
      );
      if (basket case final b?) {
        final near = b.pullOf(
          now.at + _pull,
          dt,
          reach: pullReach * b.reach,
          catchAt: catchReach * b.reach,
        );
        if (near.inside) {
          _dropIn(b);
          return;
        }
        _pull += near.pull;
      }
      _at = now.at + _pull;
      _scale = now.scale;
      _alpha = now.alpha;
      final pace = DebrisSprite.outPaceAt(_outT, _outSpeed);
      _spin += dt * spinRate * (0.35 + 0.65 * pace);
      if (_outT >= life) {
        _done = true;
        for (final p in _pieces) {
          p.removeFromParent();
        }
      }
    } else {
      _at = DebrisSprite.sweptAt(from, way, _t, straight: true);
      if (_t > DebrisSprite.windup) _spin += dt * spinRate;
      if (_at.dy < RopeBasket.opening.bottom) {
        final went = _at - was;
        _outFrom = _at;
        _outWay = went.distance == 0 ? way : went / went.distance;
        _outSpeed = dt > 0 && went.distance > 0
            ? went.distance / dt
            : DebrisSprite.sweepSpeed;
        priority = Depth.outside;
      }
    }
    if (_t > DebrisSprite.windup) {
      _tail.add(_at);
      final keep = outside
          ? (tailLength * DebrisSprite.outPaceAt(_outT, _outSpeed)).ceil()
          : tailLength;
      while (_tail.length > keep) {
        _tail.removeAt(0);
      }
      _shed += dt;
      while (_shed >= sparkEvery && _scale > 0) {
        _shed -= sparkEvery;
        _sparks.add(
          _Spark(
            at:
                _at +
                ui.Offset(
                  (_random.nextDouble() * 2 - 1) * 6 * _scale,
                  (_random.nextDouble() * 2 - 1) * 6 * _scale,
                ),
            v: ui.Offset((_random.nextDouble() * 2 - 1) * 20, 10),
            life: 0.3 + _random.nextDouble() * 0.3,
            gold: _random.nextBool(),
            outside: outside,
          ),
        );
      }
    }
    _place();
  }

  void _dropIn(RopeBasket b) {
    _caught = _done = true;
    _tail.clear();
    for (final p in _pieces) {
      p.dropIn();
    }
    b.catchBundle(_pieces.length);
  }

  /// Puts each piece where it rides now: round the middle, its place
  /// turning with the tumble (squashed as it winds up), each turning over
  /// every half turn of its own.
  void _place() {
    final wind = _t <= 0 || _t >= DebrisSprite.windup
        ? 0.0
        : math.sin(_t / DebrisSprite.windup * math.pi);
    final c = math.cos(_spin), s = math.sin(_spin);
    for (final (i, p) in _pieces.indexed) {
      final o = _offsets[i];
      final turned = ui.Offset(o.dx * c - o.dy * s, o.dx * s + o.dy * c);
      final squashed = ui.Offset(
        turned.dx * (1 + 0.25 * wind),
        turned.dy * (1 - 0.35 * wind),
      );
      p.ride(
        _at + squashed * _scale,
        outside: outside,
        scale: _scale,
        alpha: _alpha,
        flipped: ((_spin + i * 1.3) / math.pi).floor().isOdd,
      );
    }
  }

  void _stepSparks(double dt) {
    for (final s in _sparks) {
      s.t += dt;
      s.v = s.v * math.exp(-2 * dt) + const ui.Offset(0, 50) * dt;
      s.at += s.v * dt;
    }
    _sparks.removeWhere((s) => s.t >= s.life);
  }

  @override
  void render(ui.Canvas canvas) {
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    canvas.save();
    if (outside) canvas.clipRect(RopeBasket.opening);
    // The tail: two coarse pixels wide, cream at its head fading to
    // gold, leaving its newest points to the clump.
    final n = _tail.length;
    for (var i = 0; i < n - 2; i++) {
      final p = _tail[i];
      final k = (i + 1) / n;
      final wide = k > 0.4 && _scale >= 1;
      paint.color = (k > 0.6 ? Palette.cream3 : Palette.bark15).withValues(
        alpha: 0.9 * k * _alpha,
      );
      final x = TerrariumArt.snapCoarse(p.dx),
          y = TerrariumArt.snapCoarse(p.dy);
      canvas.drawRect(
        ui.Rect.fromLTWH(x, y, wide ? 2 * c : c, wide ? 2 * c : c),
        paint,
      );
    }
    if (!_done && _t > 0 && _scale > 0) _renderHalo(canvas, paint);
    for (final s in _sparks) {
      if (s.outside != outside) continue;
      paint.color = (s.gold ? Palette.bark15 : Palette.cream3).withValues(
        alpha: 1 - s.t / s.life,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(
          TerrariumArt.snapCoarse(s.at.dx),
          TerrariumArt.snapCoarse(s.at.dy),
          c,
          c,
        ),
        paint,
      );
    }
    canvas.restore();
  }

  /// A ring of magic round it, turning with its tumble: dashes of cream
  /// and gold on whole coarse pixels, swelling a little as it flies and
  /// halving out the window with it.
  void _renderHalo(ui.Canvas canvas, ui.Paint paint) {
    const c = TerrariumArt.coarse * 1.0;
    final r = (haloReach + 1.5 * math.sin(_t * 14)) * _scale;
    final steps = math.max(8, (r * 2 * math.pi / c).round());
    final seen = <(double, double)>{};
    for (var k = 0; k < steps; k++) {
      final a = k / steps * 2 * math.pi + _spin * 0.5;
      // Dashes: three on, one off, so it reads as turning.
      if (k % 4 == 3) continue;
      final x = TerrariumArt.snapCoarse(_at.dx + r * math.cos(a));
      final y = TerrariumArt.snapCoarse(_at.dy + r * math.sin(a));
      if (!seen.add((x, y))) continue;
      paint.color = (k.isEven ? Palette.cream3 : Palette.bark15).withValues(
        alpha: 0.85 * _alpha,
      );
      canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
    }
  }
}

class _Spark {
  _Spark({
    required this.at,
    required this.v,
    required this.life,
    required this.gold,
    required this.outside,
  });

  ui.Offset at, v;
  final double life;
  final bool gold, outside;
  double t = 0;
}
