import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/debris.dart';
import 'depth.dart';
import 'pile_bundle.dart';
import 'scene_light.dart';
import 'pixel_glow.dart';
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

  /// Where it's drawn: where it lies (or, swept off, where it's flying, or
  /// falling in).
  ui.Offset get at =>
      _flying ?? debris.at + _shift - ui.Offset(_sway, _drop + _heaped);

  /// How high it lies on the pieces under it ([DebrisHeap]), whole art
  /// pixels: it climbs toward it (or settles down off it) a pixel at a
  /// time at [climbSpeed], so pulling pieces together visibly heaps them
  /// up. [heapAt] sets where it's going.
  double get heaped => _heaped;
  double _heaped = 0, _heapTo = 0, _climb = 0;

  /// The row it sorts by in a heap ([DebrisHeap.rows]): in front of what
  /// it lies on. Null: its own.
  double? _heapRow;

  /// How fast it climbs onto a heap or settles off one, art pixels a
  /// second.
  static const climbSpeed = 30.0;

  /// It lies [lift] art pixels up on a heap, sorting by [row]; [now] puts
  /// it there at once (Reduce Motion, or nothing to see).
  void heapAt(double lift, double row, {bool now = false}) {
    _heapTo = lift;
    if (now) _heaped = lift;
    if (row != _heapRow) {
      _heapRow = row;
      if (_flying == null) updateDepth();
    }
    _follow();
  }

  void _stepHeap(double dt) {
    if (_heaped == _heapTo) {
      _climb = 0;
      return;
    }
    _climb += dt * climbSpeed;
    if (_climb < 1) return;
    final by = _climb.floorToDouble();
    _climb -= by;
    _heaped = _heaped < _heapTo
        ? math.min(_heapTo, _heaped + by)
        : math.max(_heapTo, _heaped - by);
    _follow();
  }

  /// A sawn-off leaf's or frond's flutter down ([fallIn]'s `from`,
  /// [DebrisFall.flutter]): rocking [flutterSwings] times each way by up
  /// to [flutterSway] (calming as it nears the moss) and turning over at
  /// each end of a rock. It falls steadily and slows as it nears the moss.
  static const flutterHeight = (44.0, 58.0);
  static const flutterSwings = (2, 3), flutterSway = (3.0, 5.0);

  /// Where a drift's pieces blow in from ([fallIn] with no `from`): off
  /// the screen, above its top ([blowFromTop] rows, up to [blowAboveAside]
  /// either side of where it'll lie) or past its left or right side
  /// ([blowSide] art pixels out from the art, [blowSideRows] down, so it's
  /// carried in well above the moss), by [blowWeights] (above, left,
  /// right: mostly the breeze's way, which runs a little right).
  static const blowFromTop = (-150.0, -120.0), blowAboveAside = (20.0, 90.0);
  static const blowSide = 70.0, blowSideRows = (40.0, 220.0);
  static const blowWeights = (above: 0.4, left: 0.42, right: 0.18);

  /// A blown-in piece travels about [blowSpeed] art pixels a second along
  /// its way in (a twig [blowTwigSpeed]), plus [blowSettle] seconds to
  /// come to rest, each piece [blowVary] quicker or slower.
  static const blowSpeed = 80.0, blowTwigSpeed = 130.0, blowSettle = 1.2;
  static const blowVary = 0.15;

  /// The longest a blown-in piece takes.
  static double get blowLongest {
    final far = ui.Offset(TerrariumArt.size.width + 2 * blowSide, 800);
    return (far.distance / blowSpeed + blowSettle) * (1 + blowVary);
  }

  /// A blown-in leaf or frond swings like a falling leaf once the wind
  /// lets it go: [blowSwings] times each way, out to [blowSway], dipping
  /// as it swings through the middle and floating up [blowBob] at each
  /// end, turning over there.
  static const blowSwings = (3, 4), blowSway = (7.0, 12.0), blowBob = 4.0;

  /// Higher than this (art pixels), a blown-in piece is drawn over
  /// everything on the ground ([Depth.guide]), not sorted among it.
  static const blowOverFrom = 24.0;

  /// A falling piece's shadow shows only from [shadowFrom] art pixels up
  /// ([shadowShare]).
  static const shadowFrom = 48.0;

  /// Where a blown-in piece is [k] of the way in (0 to 1), as its offset
  /// from where it lies: across (right is plus) and up. The wind carries
  /// it in quickly from [start] (its offset at 0) and lets go; meanwhile
  /// it sinks, slowly at first and slowing to land, and swings [swings]
  /// times each way out to [sway] (starting [phase]'s way), dipping
  /// mid-swing and floating up [bob] at each end. At 1 it's where it lies.
  static ui.Offset blownAt(
    ui.Offset start,
    double k, {
    required int swings,
    required double sway,
    required double bob,
    int phase = 1,
  }) {
    k = k.clamp(0.0, 1.0);
    final carry = math.pow(1 - k, 2.2).toDouble();
    final sink = k * k * (3 - 2 * k);
    final s = math.sin(k * swings * 2 * math.pi);
    final ramp = (k / 0.35).clamp(0.0, 1.0);
    final swing = ramp * ramp * (3 - 2 * ramp) * math.sqrt(1 - k);
    return ui.Offset(
      start.dx * carry + sway * swing * s * phase,
      start.dy * (1 - sink) + bob * swing * s * s,
    );
  }

  /// A sawn-off piece's flutter down from the plant ([fallIn]'s `from`):
  /// [fromTime] seconds for a fall of [flutterHeight]'s middle, in
  /// proportion (less, the lower it starts), from at least [minFromHeight].
  static const fromTime = (1.6, 2.0), minFromHeight = 6.0;

  /// A twig ([DebrisFall.drop]) doesn't swing: dropped from a plant it
  /// quickens down, swaying [dropSway] at most. Either way it bounces once
  /// as it lands ([bounceHeight], over [bounceTime]).
  static const dropSway = 1.0;
  static const bounceHeight = 2.0, bounceTime = 0.22;

  /// A fluttering piece settles onto the moss: a pixel's hop over
  /// [settleTime].
  static const settleTime = 0.18;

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
    final k = 1 - _drop / math.min(f.height, shadowFrom);
    return (k.clamp(0.0, 1.0) * 4).ceil() / 4;
  }

  /// Whether it's blowing in high in the air, drawn over the ground.
  bool get _overGround => (_fall?.blown ?? false) && _drop > blowOverFrom;

  /// It's just appeared on the moss (a plant shed it, or it's the new
  /// day's litter): after [delay] seconds (not shown until then) it falls
  /// onto where it lies as its kind falls ([DebrisKind.fall]), on whole
  /// art pixels, and calls [onLanded]. Its fall is its own, seeded by its
  /// id, so pieces falling together don't fall alike. Given [from] (a
  /// sawn-off piece: where its middle was on the plant), it starts there,
  /// drifting across to where it lies, quicker the lower it starts
  /// ([fromTime] for [flutterHeight]'s middle).
  void fallIn({double delay = 0, ui.Offset? from}) {
    final r = math.Random(debris.id * 7919 + 17);
    double pick((double, double) range) =>
        range.$1 + (range.$2 - range.$1) * r.nextDouble();
    final flutter = kind.fall == DebrisFall.flutter;
    _hopping = null;
    if (from == null) {
      final start = _blowStart(r, pick);
      final speed = flutter ? blowSpeed : blowTwigSpeed;
      _fall = _Fall(
        flutter: flutter,
        blown: true,
        t: -delay,
        time:
            (start.distance / speed + blowSettle) *
            (1 + (r.nextDouble() * 2 - 1) * blowVary),
        height: start.dy,
        swings: flutter
            ? blowSwings.$1 + r.nextInt(blowSwings.$2 - blowSwings.$1 + 1)
            : 1,
        sway: flutter ? pick(blowSway) : 0,
        drift: start.dx,
        phase: r.nextBool() ? 1 : -1,
      );
      _stepFall(0);
      return;
    }
    final height = math
        .max(minFromHeight, debris.at.dy - from.dy)
        .roundToDouble();
    final typical = (flutterHeight.$1 + flutterHeight.$2) / 2;
    _fall = _Fall(
      flutter: flutter,
      t: -delay,
      time: math.max(0.8, pick(fromTime) * height / typical),
      height: height,
      swings: flutter
          ? flutterSwings.$1 +
                r.nextInt(flutterSwings.$2 - flutterSwings.$1 + 1)
          : 1,
      sway: flutter ? pick(flutterSway) : dropSway,
      drift: (from.dx - debris.at.dx).roundToDouble(),
      phase: r.nextBool() ? 1 : -1,
    );
    _stepFall(0);
  }

  /// Where a drift's piece starts, off the screen ([blowWeights]), as its
  /// offset from where it lies: across (right is plus) and up.
  ui.Offset _blowStart(math.Random r, double Function((double, double)) pick) {
    final lies = debris.at;
    final w = blowWeights, roll = r.nextDouble();
    if (roll < w.above) {
      final aside = pick(blowAboveAside) * (r.nextBool() ? 1 : -1);
      return ui.Offset(
        aside.roundToDouble(),
        (lies.dy - pick(blowFromTop)).roundToDouble(),
      );
    }
    final x = roll < w.above + w.left
        ? -blowSide
        : TerrariumArt.size.width + blowSide;
    final y = math.min(pick(blowSideRows), lies.dy - shadowFrom);
    return ui.Offset(
      (x - lies.dx).roundToDouble(),
      (lies.dy - y).roundToDouble(),
    );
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
      _sway = f.blown ? -f.drift : 0;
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
    } else if (f.blown) {
      final k = f.t / f.time;
      final p = blownAt(
        ui.Offset(f.drift, f.height),
        k,
        swings: f.swings,
        sway: f.sway,
        bob: f.flutter ? blowBob : 0,
        phase: f.phase,
      );
      _sway = -p.dx.roundToDouble();
      _drop = p.dy.roundToDouble();
      // A leaf turns over at each end of a swing: an even number of times
      // in all, so it lands as it lies.
      _flipped = f.flutter ? (k * f.swings * 2 + 0.5).floor().isOdd : null;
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

  /// Whether it glows, still loose while a pile forms, saying "bring me
  /// to it": a soft outline a pixel out in [glowColor], glowing in and out
  /// over [glowPulse] seconds between [glowFaint] and [glowBright] (steady
  /// with Reduce Motion, [reduceMotion]).
  bool beckoning = false;

  /// Whether motion is reduced (the game's), so the glow holds still and
  /// joining doesn't hop.
  bool reduceMotion = false;

  static const glowColor = Palette.cream3;
  static const glowPulse = 1.2, glowFaint = 0.35, glowBright = 0.85;
  double _glowTime = 0;

  /// It just joined the pile ([joinPile]): how long ago, while it shows.
  double? _joined;

  /// Joining the pile, it hops [joinHop] art pixels over [joinTime]
  /// seconds and flashes cream, fading over [flashFor].
  static const joinHop = 4.0, joinTime = 0.26, flashFor = 0.4;

  /// It's just been brought onto the pile: a hop (not with Reduce Motion)
  /// and a flash of its outline.
  void joinPile() {
    _joined = 0;
    if (!reduceMotion && _fall == null && _sweep == null) {
      _hop(joinHop, joinTime);
    }
  }

  /// Whether it's flashing from joining the pile.
  bool get justJoined => _joined != null;

  /// Whether it's in the whole pile, ready to be flung off ([readyUp]):
  /// its outline glows gold, pulsing, and every [readyEvery] seconds it
  /// hops [readyHop] with the rest of the pile, a wave across it, as if it
  /// can't wait to go; its first hop, as the pile forms, is [readyLeap].
  /// Steady and still with Reduce Motion.
  bool get ready => _ready != null;
  double? _ready;
  static const readyColor = Palette.glow3;
  static const readyEvery = 1.2, readyHop = 2.0, readyLeap = 7.0;
  static const readyHopTime = 0.22, readyLeapTime = 0.34;

  /// The whole pile just formed with it in it, [delay] seconds into its
  /// wave: it leaps, then bounces now and then ([ready]).
  void readyUp({double delay = 0}) {
    _ready = -delay;
  }

  /// It's no longer in a whole pile.
  void readyDown() => _ready = null;

  void _stepReady(double dt) {
    final r0 = _ready;
    if (r0 == null) return;
    final r = r0 + dt;
    _ready = r;
    if (reduceMotion || _fall != null || _sweep != null) return;
    if (r0 < 0 && r >= 0) {
      _hop(readyLeap, readyLeapTime);
    } else if (r > 0 &&
        (r0 / readyEvery).floor() < (r / readyEvery).floor() &&
        _hopping == null) {
      _hop(readyHop, readyHopTime);
    }
  }

  /// How opaque its outline is now: a fading flash as it joins, or its
  /// beckoning glow.
  double get glow {
    var a = 0.0;
    if (beckoning) {
      a = reduceMotion
          ? glowBright
          : glowFaint +
                (glowBright - glowFaint) *
                    (1 - math.cos(2 * math.pi * _glowTime / glowPulse)) /
                    2;
    }
    if (_joined case final t?) a = math.max(a, 1 - t / flashFor);
    if (_ready case final r?) {
      a = math.max(
        a,
        reduceMotion
            ? glowBright
            : glowFaint +
                  (1 - glowFaint) *
                      (1 + math.cos(2 * math.pi * r / readyEvery)) /
                      2,
      );
    }
    return a;
  }

  static const _around = [
    ui.Offset(-1, 0),
    ui.Offset(1, 0),
    ui.Offset(0, -1),
    ui.Offset(0, 1),
  ];

  /// How wide the soft pool of light under a beckoning piece is (art
  /// pixels from its middle).
  static const poolReach = 9.0;

  /// Its silhouette moved a pixel each way, filled with [glowColor] at
  /// [glow]: its outline, once it's drawn over; beckoning, a soft pool of
  /// light on the moss under it too.
  void _renderGlow(ui.Canvas canvas) {
    final a = glow;
    if (a <= 0) return;
    if (beckoning) {
      // On the moss under it, on the jar's coarse grid.
      canvas
        ..save()
        ..translate(-position.x, -position.y);
      PixelOval.of(poolReach).draw(
        canvas,
        debris.at + _shift,
        fill: Palette.cream2.withValues(alpha: a * 0.35),
        rim: glowColor.withValues(alpha: a),
      );
      canvas.restore();
    }
    canvas.saveLayer(
      (ui.Offset.zero & ui.Size(size.x, size.y)).inflate(1),
      ui.Paint()
        ..colorFilter = ui.ColorFilter.mode(
          (ready ? readyColor : glowColor).withValues(alpha: a),
          ui.BlendMode.srcIn,
        ),
    );
    for (final d in _around) {
      canvas
        ..save()
        ..translate(d.dx, d.dy);
      slot.render(canvas);
      canvas.restore();
    }
    canvas.restore();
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
      ..cell = kind.cell(debris.look, flip: debris.flip != (_flipped ?? false))
      ..offset = p
      ..depth = outside ? 1 : SceneLight.depthOfRow(debris.at.dy);
    if (_flying != null) return;
    if (_overGround) {
      priority = Depth.guide - 2;
    } else {
      updateDepth();
    }
  }

  /// Swept off in a glowing pile ([sweepOff]): it waits [delay] seconds
  /// (the pile's pieces go one just after another), crouches back against
  /// the sweep for [windup] seconds, then whooshes off the way it was
  /// flung, whichever way that is (up, down toward the front, sideways or
  /// between), popping up [sweepPop] a second as it goes, so a fling down
  /// or sideways arcs. Starting at [sweepSpeed] its way, it speeds up
  /// [sweepPull] each second, swirling ([swirl], at [swirlRate]), turning
  /// over every [spinEvery] seconds and trailing glinting pixels
  /// ([trailLength]). The pile's pieces fan out across its way up to
  /// [sweepFan] of its speed, and each goes [sweepVary] faster or slower.
  /// Gone once it's [offBy] past the art, or after [flightLife].
  ///
  /// Flung up, or near enough ([windowFrom]), it goes out the window
  /// ([windowGate]): each piece heads for the sill, then sails off into
  /// the view ([outsideAt]). Its pop goes along its way then and it
  /// doesn't swirl (`straight` in [sweptAt]), so it flies dead straight
  /// along the line it was flung and passes the basket where the finger
  /// pointed, at any angle.
  static const windup = 0.12, windupBack = 3.0;
  static const sweepSpeed = 220.0, sweepPull = 820.0, sweepPop = 70.0;
  static const swirl = 5.0, swirlRate = 16.0, spinEvery = 0.05;
  static const sweepFan = 0.45, sweepVary = 0.15;
  static const trailLength = 7, flightLife = 2.5, offBy = 300.0;

  /// The pile it was swept off with: its way, the stagger and spread.
  _Sweep? _sweep;
  ui.Offset? _flying;
  final _trail = <ui.Offset>[];

  /// Whether it dropped into the basket ([PileBundle]).
  bool get caught => _caught;
  bool _caught = false;

  /// Whether it's been swept off the moss ([sweepOff]).
  bool get launched => _sweep != null;

  /// Whether it's flown out the window and is off in the view
  /// ([outsideAt]).
  bool get outside => _sweep?.out != null;

  /// The window's opening, which a piece flung up flies out of.
  static ui.Rect get opening => TerrariumArt.windowPanes.first;

  /// How near straight up a fling must be to go out the window: the
  /// cosine of the angle from up (55°), so a fling only roughly up does.
  static const windowFrom = 0.57;

  /// How far inside the opening's sides a piece crosses the sill, and how
  /// far a pile's pieces spread along it (at the fan's ends).
  static const gateMargin = 24.0, gateSpread = 36.0;

  /// Where a piece lying at [from], flung [way], crosses the window's
  /// sill on its way out: where its way meets the sill, kept within the
  /// opening, so a fling only roughly up still goes out. [fan] (-1 to 1,
  /// of [sweepFan]) spreads a pile's pieces along it. Null if [way] isn't
  /// up enough ([windowFrom]).
  static ui.Offset? windowGate(
    ui.Offset from,
    ui.Offset way, {
    double fan = 0,
  }) {
    if (-way.dy < windowFrom) return null;
    final sill = opening.bottom;
    final x =
        from.dx +
        way.dx / -way.dy * (from.dy - sill) +
        fan / sweepFan * gateSpread;
    return ui.Offset(
      x.clamp(opening.left + gateMargin, opening.right - gateMargin),
      sill,
    );
  }

  /// Out the window, a piece sails off into the view: it carries on the
  /// way it went out at the [speed] it crossed the sill at ([outSpeed] if
  /// not said), easing to a drift as it recedes, at most [outReach] on,
  /// so the fling's speed carries through the window and never stops
  /// dead. It drifts right with the breeze ([breeze]) and up ([rise]),
  /// rocks ([outSway] at [outSwayRate], easing in over [swayIn]) and
  /// tumbles slower as it slows, from [spinEvery] to [outSpinEvery]. It
  /// shrinks: whole, then half ([halfAt]), then a speck ([speckAt]),
  /// fading over its last [outFade] of [outLife] seconds.
  static const outSpeed = 190.0, outReach = 80.0, breeze = 14.0;
  static const rise = 6.0, outSway = 3.0, outSwayRate = 5.0, swayIn = 0.3;
  static const outSpinEvery = 0.16;
  static const halfAt = 0.22, speckAt = 0.7, outFade = 0.5, outLife = 2.2;

  /// How quickly a piece out the window slows, going [speed] as it
  /// crosses the sill: its speed falls off by e each 1 / this seconds.
  static double recedeOf(double speed) => math.max(speed, outSpeed) / outReach;

  /// How far a piece out the window has slowed [t] seconds on, from 1 at
  /// the sill to 0 at a drift.
  static double outPaceAt(double t, double speed) =>
      math.exp(-recedeOf(speed) * t);

  /// Where a piece that went out the window at [from], going [way] (a
  /// unit step) at [speed], is [t] seconds on, and how it's drawn: its
  /// [scale] (1, 0.5, or 0 for a speck) and [alpha].
  static ({ui.Offset at, double scale, double alpha}) outsideAt(
    ui.Offset from,
    ui.Offset way,
    double t, {
    double phase = 0,
    double speed = outSpeed,
    double half = halfAt,
    double speck = speckAt,
    double life = outLife,
  }) {
    final k = recedeOf(speed);
    final travel = speed / k * (1 - math.exp(-k * t));
    final swayK = 1 - math.exp(-t / swayIn);
    final at =
        from +
        way * travel +
        ui.Offset(
          breeze * t + outSway * swayK * math.sin(t * outSwayRate + phase),
          -rise * t,
        );
    final scale = t < half
        ? 1.0
        : t < speck
        ? 0.5
        : 0.0;
    final alpha = ((life - t) / outFade).clamp(0.0, 1.0);
    return (at: at, scale: scale, alpha: alpha);
  }

  /// Its piece was swept off the moss in a glowing pile, [way] a unit
  /// step: it flies off ([windup], then whooshing off its way). [n] and
  /// [of] say which piece of the pile it is, to fan them out; [delay]
  /// staggers them.
  void sweepOff(ui.Offset way, {int n = 0, int of = 1, double delay = 0}) {
    final r = math.Random(debris.id * 7919 + 31);
    final fan = of <= 1 ? 0.0 : (n / (of - 1) * 2 - 1) * sweepFan;
    final gate = windowGate(at, way, fan: fan);
    final toGate = gate == null ? null : gate - at;
    _sweep = _Sweep(
      from: at,
      way: toGate == null || toGate.distance == 0
          ? way
          : toGate / toGate.distance,
      fan: gate == null ? fan : 0,
      window: gate != null,
      t: -delay,
      pace: 1 + (r.nextDouble() * 2 - 1) * sweepVary,
      phase: r.nextDouble() * 2 * math.pi,
    );
    _launch();
  }

  /// Clears what it was doing on the moss as it's flung.
  void _launch() {
    _fall = null;
    _hopping = _ready = null;
    _drop = _sway = 0;
    _flying = at;
    _heaped = _heapTo = 0;
    priority = Depth.guide - 2;
    _follow();
  }

  /// Where the swept piece is [t] seconds into its flight (after the
  /// wait), from where it lay. [straight], out the window, its pop goes
  /// along its way rather than up and it doesn't swirl, so its path never
  /// leaves its line.
  static ui.Offset sweptAt(
    ui.Offset from,
    ui.Offset way,
    double t, {
    double pace = 1,
    double phase = 0,
    double fan = 0,
    bool straight = false,
  }) {
    if (t <= 0) return from;
    if (t < windup) {
      final k = math.sin(t / windup * math.pi / 2);
      return from - way * (windupBack * k);
    }
    final f = (t - windup) * pace;
    final across = ui.Offset(-way.dy, way.dx);
    final dir = way + across * fan;
    final v0 =
        dir * sweepSpeed +
        (straight ? way * sweepPop : const ui.Offset(0, -sweepPop));
    final a = dir * sweepPull;
    final side = ui.Offset.fromDirection(v0.direction + math.pi / 2);
    final wobble = straight
        ? 0.0
        : swirl * math.min(1.0, f * 3) * math.sin(f * swirlRate + phase);
    return from - way * windupBack + v0 * f + a * (f * f / 2) + side * wobble;
  }

  /// The bundle it rides in, flung out the window with the rest of the
  /// pile ([PileBundle]), which moves it ([ride]).
  PileBundle? _bundle;

  /// It was flung out the window in [bundle] with the rest of the pile.
  void rideIn(PileBundle bundle) {
    _bundle = bundle;
    _sweep = _Sweep(
      from: at,
      way: bundle.way,
      fan: 0,
      window: true,
      t: 0,
      pace: 1,
      phase: 0,
    );
    _launch();
  }

  /// Its bundle has it at [to]: [outside] once through the window, drawn
  /// at [scale] and [alpha] there, turned over if [flipped].
  void ride(
    ui.Offset to, {
    required bool outside,
    double scale = 1,
    double alpha = 1,
    bool flipped = false,
  }) {
    final s = _sweep;
    if (s == null) return;
    if (outside && s.out == null) {
      s.out = _Out(from: to, way: s.way, speed: 0, spin: 0);
      priority = Depth.outside;
    }
    if (s.out case final out?) {
      out
        ..scale = scale
        ..alpha = alpha;
    }
    _flying = to;
    _flipped = flipped;
    _follow();
  }

  /// Its bundle dropped into the basket.
  void dropIn() {
    _caught = true;
    removeFromParent();
  }

  void _stepSweep(double dt) {
    final s = _sweep;
    if (s == null || _bundle != null) return;
    s.t += dt;
    if (s.t <= 0) return;
    if (s.out case final out?) {
      _stepOutside(s, out, dt);
      return;
    }
    _trail.add(_flying!);
    if (_trail.length > trailLength) _trail.removeAt(0);
    _flying = sweptAt(
      s.from,
      s.way,
      s.t,
      pace: s.pace,
      phase: s.phase,
      fan: s.fan,
      straight: s.window,
    );
    final flown = s.t - windup;
    _flipped = flown > 0 && (flown / spinEvery).floor().isOdd;
    if (s.window && _flying!.dy < opening.bottom) {
      // Through the opening: behind the sill, off into the view, going on
      // as fast as it came, tumbling as it was.
      final went = _flying! - _trail.last;
      s.out = _Out(
        from: _flying!,
        way: went.distance == 0 ? s.way : went / went.distance,
        speed: dt > 0 && went.distance > 0 ? went.distance / dt : sweepSpeed,
        spin: math.max(0, flown) / spinEvery,
      );
      priority = Depth.outside;
      _follow();
      return;
    }
    _follow();
    final bounds = ui.Offset.zero & TerrariumArt.size;
    if (s.t >= flightLife || !bounds.inflate(offBy).contains(_flying!)) {
      removeFromParent();
    }
  }

  void _stepOutside(_Sweep s, _Out out, double dt) {
    out.t += dt;
    final now = outsideAt(
      out.from,
      out.way,
      out.t,
      phase: s.phase,
      speed: out.speed,
    );
    // Its trail of glints runs out behind it as it slows.
    _trail.add(_flying!);
    final keep = (trailLength * outPaceAt(out.t, out.speed)).floor();
    while (_trail.length > keep) {
      _trail.removeAt(0);
    }
    _flying = now.at;
    out
      ..scale = now.scale
      ..alpha = now.alpha;
    // Tumbling slower as it slows.
    final pace = outPaceAt(out.t, out.speed);
    out.spin += dt / (outSpinEvery + (spinEvery - outSpinEvery) * pace);
    _flipped = out.spin.floor().isOdd;
    _follow();
    if (out.t >= outLife) removeFromParent();
  }

  /// A speck's colors, far off: a piece turning over in the light.
  static const _speck = [Palette.bark5, Palette.bark7];

  void _renderOutside(ui.Canvas canvas, _Out out) {
    canvas.save();
    canvas.clipRect(opening.shift(-topLeft));
    _renderTrail(canvas);
    if (out.alpha < 1) {
      canvas.saveLayer(
        null,
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, out.alpha),
      );
    }
    final mid = at - topLeft;
    if (out.scale == 0) {
      const c = TerrariumArt.coarse * 1.0;
      final p = ui.Offset(
        TerrariumArt.snapCoarse(at.dx) - topLeft.dx,
        TerrariumArt.snapCoarse(at.dy) - topLeft.dy,
      );
      canvas.drawRect(
        p & const ui.Size(c, c),
        ui.Paint()
          ..isAntiAlias = false
          ..color = _speck[(_flipped ?? false) ? 1 : 0],
      );
    } else {
      final cell = slot.batch.sheet.cell;
      final w = (cell.width * out.scale).roundToDouble();
      final h = (cell.height * out.scale).roundToDouble();
      final dst = ui.Rect.fromLTWH(
        (mid.dx - kind.middle.dx * out.scale).roundToDouble(),
        (mid.dy - kind.middle.dy * out.scale).roundToDouble(),
        w,
        h,
      );
      slot.batch.renderPart(canvas, slot, ui.Offset.zero & cell, dst);
    }
    if (out.alpha < 1) canvas.restore();
    canvas.restore();
  }

  @override
  void update(double dt) {
    _stepFall(dt);
    _stepHop(dt);
    _stepSweep(dt);
    _stepReady(dt);
    _stepHeap(dt);
    _glowTime = beckoning ? _glowTime + dt : 0;
    if (_joined case final t?) _joined = t + dt >= flashFor ? null : t + dt;
  }

  @override
  double get footY => (_heapRow ?? debris.at.dy) - 1 / 16;

  @override
  void render(ui.Canvas canvas) {
    if (waiting) return;
    if (_sweep?.out case final out?) return _renderOutside(canvas, out);
    _renderTrail(canvas);
    if (_sweep == null) _renderGlow(canvas);
    slot.render(canvas);
  }

  /// Its trail of glints, faint at the tail, on whole coarse pixels.
  void _renderTrail(ui.Canvas canvas) {
    if (_trail.isEmpty) return;
    const c = TerrariumArt.coarse * 1.0;
    final paint = ui.Paint()..isAntiAlias = false;
    final origin = ui.Offset(position.x, position.y);
    for (final (i, p) in _trail.indexed) {
      final k = (i + 1) / (_trail.length + 1);
      paint.color = (i.isEven ? Palette.cream3 : Palette.cream2).withValues(
        alpha: 0.85 * k,
      );
      final x = TerrariumArt.snapCoarse(p.dx) - origin.dx;
      final y = TerrariumArt.snapCoarse(p.dy) - origin.dy;
      canvas.drawRect(ui.Rect.fromLTWH(x, y, c, c), paint);
    }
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
    this.blown = false,
    required this.t,
    required this.time,
    required this.height,
    required this.swings,
    required this.sway,
    required this.drift,
    required this.phase,
  });

  final bool flutter;

  /// Whether a drift blew it in ([DebrisSprite.blownAt]): [drift] and
  /// [height] are where it starts, across (right is plus) and up.
  final bool blown;
  double t;
  final double time, height, sway, drift;
  final int swings, phase;
}

/// A piece's flight off the moss, swept off in a pile
/// ([DebrisSprite.sweepOff]): where it lay, its way, how far in ([t],
/// seconds; below 0 while it waits), its pace and swirl.
class _Sweep {
  _Sweep({
    required this.from,
    required this.way,
    required this.fan,
    required this.window,
    required this.t,
    required this.pace,
    required this.phase,
  });

  final ui.Offset from, way;
  double t;
  final double fan, pace, phase;

  /// Whether it's going out the window ([DebrisSprite.windowGate]).
  final bool window;

  /// Once through the window, its flight off into the view.
  _Out? out;
}

/// A piece's flight off into the view, out the window
/// ([DebrisSprite.outsideAt]): where it went through and which way, how
/// long since ([t]), and how it's drawn now.
class _Out {
  _Out({
    required this.from,
    required this.way,
    required this.speed,
    required this.spin,
  });

  final ui.Offset from, way;

  /// How fast it crossed the sill, in art pixels a second.
  final double speed;

  /// How many half turns it's tumbled, counting from its flight in.
  double spin;
  double t = 0, scale = 1, alpha = 1;
}
