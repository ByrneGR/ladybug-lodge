import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';

/// A go on the trampoline: a critter standing beside it ([from]) hops up
/// onto its leaf ([onto], its plot's foot, with the leaf [surface] art
/// pixels above it), bounces [bounces] times, then hops back down where it
/// came from.
///
/// Each bounce is a crouch on the leaf ([contactTime], the leaf sagging,
/// [sag]) and an arc up [height] art pixels over [airTime], stretched
/// rising and falling and beaming at the top. Its landings keep a steady
/// [beat]: a bounce takes one, however high, and a trick two.
///
/// It's a game of keeping it in the middle of the leaf. Each bounce
/// carries it to the left, the middle or the right of it ([lane],
/// [laneGap] apart, picked by [random]; none without one), seen as it
/// flies ([drift]), and the button on its side, which nudges it back ([want]: left
/// for the left, middle for the middle, right for the right) pressed
/// ([hit]) while it's coming down or on the leaf sends the next bounce
/// higher ([boostHeight]); right as it touches down ([perfectWithin])
/// it's perfect: a little higher still ([perfectLift]). The wrong button,
/// or the right one off the beat, is a miss.
///
/// The streak is a ladder of tricks: every [streakForFlip] good taps in a
/// row is a trick, a spin in the air ([flipHeight], [spinning]) that comes
/// back down on the leaf, and the streak carries on. Each trick is a tier
/// up: higher, longer and with another turn ([trickLift], [trickAir],
/// [spinMore]), and the bounces between them a little higher too
/// ([tierLift]), up to the [topTier]th; the tricks after are as big.
///
/// The run goes on till a mistake, and its score is the hits in a row
/// ([streak]; [best], the most this go). It warms up first: a miss in its
/// first [warmUp] landings only costs the streak, and it bounces on.
/// After them a miss ends the run ([ending]): its next bounce is a flip
/// off the leaf that carries it over to [from], where it sticks the
/// landing in a hero's crouch ([landing], [stickTime]), or a plain hop
/// off if it never did a trick, and taps do nothing more. A streak still
/// going keeps the go going past its [bounces]; left alone, it hops off
/// after them. It gets faster as it goes: each hit in a row past
/// [steadyFor] quickens the beat ([tempo], [speedUp], up to [topTempo]).
///
/// A tap a moment late, just after it's left the leaf ([lateGrace]), still
/// counts: the bounce it's already on eases up into the higher one. Each
/// good press, each miss and each streak lost is a [BounceEvent]
/// ([takeEvents]), for the scene's combo effects and the screen's words. Taps make it more fun, not more of anything:
/// a go fills the same block however it's tapped. With Reduce Motion
/// ([gentle]) it bounces low, taps don't send it higher and there's no
/// spin.
class Bounce {
  Bounce({
    required this.from,
    required this.onto,
    required this.surface,
    this.gentle = false,
    this.bounces = defaultBounces,
    this.random,
  });

  /// What picks the side of the leaf each bounce comes down on (null: it
  /// keeps to the middle).
  final math.Random? random;

  /// Where it stands beside the trampoline, and its plot's foot.
  final Offset from, onto;

  /// How high the leaf is over [onto], in art pixels.
  final double surface;

  /// With Reduce Motion: low bounces, no boost or spin.
  final bool gentle;

  /// How many times it bounces before hopping off.
  final int bounces;

  static const defaultBounces = 12;

  /// How long hopping on (and off) takes, and how high over the leaf the
  /// hop arcs.
  static const hopTime = 0.5, hopArc = 6.0;

  /// The beat its landings keep, in seconds: a bounce is one, a trick
  /// [trickBeats].
  static const beat = 1.0;
  static const trickBeats = 2;

  /// A bounce: how long its feet are on the leaf, and in the air.
  static const contactTime = 0.16, airTime = beat - contactTime;

  /// How far to a side of the leaf's middle a bounce can land, in art
  /// pixels.
  static const laneGap = 13.0;

  /// How high a bounce goes: plain, gentle (Reduce Motion), after a good
  /// tap, after two in a row, and after [streakForFlip] in a row.
  static const height = 15.0,
      gentleHeight = 3.0,
      boostHeight = 24.0,
      superHeight = 30.0,
      flipHeight = 40.0;

  /// Good taps in a row for a flip, and for each trick after it.
  static const streakForFlip = 3;

  /// The biggest trick: the tricks after it are as big.
  static const topTier = 4;

  /// The warm-up: a miss before this many landings only costs the streak;
  /// from then on it ends the run.
  static const warmUp = 10;

  /// The beat quickens by [speedUp] of its pace for each hit in a row
  /// past [steadyFor], up to [topTempo] times as fast.
  static const steadyFor = 3, speedUp = 0.015, topTempo = 2.0;

  /// How many times as fast as [beat] it bounces after [streak] hits in a
  /// row.
  static double tempoAt(int streak) =>
      math.min(topTempo, 1 + speedUp * math.max(0, streak - steadyFor));

  /// Each trick after the first: how much higher and how many more half
  /// turns. The bounces between tricks go [tierLift] higher a trick done.
  static const trickLift = 5.0, spinMore = 2;
  static const tierLift = 2.0;

  /// A tap within this many seconds of touching down, either side, is
  /// perfect, and sends the next bounce [perfectLift] higher.
  static const perfectWithin = 0.1, perfectLift = 2.0;

  /// The highest a bounce goes: the top trick off a perfect tap.
  static const topHeight = flipHeight + trickLift * (topTier - 1) + perfectLift;

  /// A tap is good from this share of the way down a bounce, or on the
  /// leaf.
  static const goodFrom = 0.5;

  /// A tap this many seconds after it leaves the leaf still counts for
  /// that landing (if it wasn't tapped already): a finger reacting to the
  /// landing comes a little after it. A bounce caught that late eases into
  /// its new height over [blendTime].
  static const lateGrace = 0.18, blendTime = 0.18;

  /// How many half turns a flip spins ([spinMore] more a trick after).
  static const spinHalves = 4;

  /// Sticking a flip's landing on the moss: how long in all, squashed flat
  /// for [stickSquash], then held low in a hero's crouch till
  /// [stickRise], then a wink to finish.
  static const stickTime = 1.0, stickSquash = 0.14, stickRise = 0.6;

  /// Where it sorts: just in front of the trampoline, so it's drawn over
  /// its leaf.
  static const inFront = Offset(0, 1);

  double _time = 0;
  int _bounce = 0;
  _Phase _phase = _Phase.hopOn;

  /// The next bounce, and the one in the air now.
  _Hop _next = _plain, _now = _plain;

  /// The bounce in the air as it was before a late tap raised it, and when
  /// (seconds into the air), easing between them.
  _Hop _was = _plain;
  double? _raisedAt;

  int _streak = 0, _best = 0;

  /// How many times as fast as [beat] it's bouncing: set by the streak as
  /// it lands ([tempoAt]).
  double _tempo = 1;

  /// The side of the leaf it left and the one it's coming down on (or is
  /// on): -1 left, 0 the middle, 1 right. [_same] is how many landings
  /// running have been on [_laneTo].
  int _laneFrom = 0, _laneTo = 0, _same = 1;

  /// The biggest trick earned this go, and whether its run is over (a
  /// miss after the warm-up): the next bounce is its flip off.
  int _tricks = 0;
  bool _ending = false;

  /// Whether this bounce has been tapped (from leaving the leaf to leaving
  /// it again), whether that tap was a late one for the landing before,
  /// and whether the landing it just left was tapped in time.
  bool _tappedThis = false, _tappedLate = false, _landingTapped = false;

  final List<BounceEvent> _events = [];

  /// Good taps in a row (every [streakForFlip] makes a trick).
  int get streak => _streak;

  /// The most good taps in a row this go: its score.
  int get best => _best;

  /// How many times as fast as [beat] it's bouncing.
  double get tempo => _tempo;

  /// Whether it's still warming up: a miss only costs the streak.
  bool get warmingUp => _bounce < warmUp;

  /// The biggest trick earned this go (the first a flip), up to [topTier].
  int get tricks => _tricks;

  /// Whether its run is over: a miss after the warm-up, so it comes off
  /// next and taps do nothing.
  bool get ending => _ending;

  /// Whether a trick is on its way: the last good tap made one, or it's
  /// spinning now.
  bool get flipComing =>
      _next.step == streakForFlip ||
      (_phase == _Phase.air && _now.step == streakForFlip);

  /// The bounce in the air's level (0 plain, [streakForFlip] a trick), and
  /// which trick it is (0: not one).
  int get level => _phase == _Phase.air ? _now.step : 0;
  int get tier =>
      _phase == _Phase.air && _now.step == streakForFlip ? _now.tier : 0;

  /// What's happened since last asked: good taps, streaks lost, flips.
  List<BounceEvent> takeEvents() {
    final events = List.of(_events);
    _events.clear();
    return events;
  }

  /// Whether it's done and back beside the trampoline.
  bool get done => _phase == _Phase.done;

  /// Whether it's flipped off and is sticking the landing beside it.
  bool get landing => _phase == _Phase.stick;

  /// Whether this bounce in the air is a spin off the leaf, its finale.
  bool get flyingOff => _phase == _Phase.air && _now.off;

  /// Whether it's on the trampoline (not hopping on or off).
  bool get onIt => _phase == _Phase.contact || _phase == _Phase.air;

  /// Whether the leaf is pressed down: its feet are on it.
  bool get sag => _phase == _Phase.contact && _bounce > 0;

  /// How many bounces it has landed.
  int get landed => _bounce;

  static double _airOf(_Hop hop) =>
      hop.step == streakForFlip ? beat * trickBeats - contactTime : airTime;

  double _heightOf(_Hop hop) => gentle
      ? gentleHeight
      : switch (hop.step) {
              0 => height,
              1 => boostHeight + tierLift * hop.tier,
              2 => superHeight + tierLift * hop.tier,
              _ => flipHeight + trickLift * (hop.tier - 1),
            } +
            (hop.perfect ? perfectLift : 0);

  /// How far a late tap's raise has eased in, 0 to 1.
  double get _blend {
    final at = _raisedAt;
    if (at == null) return 1;
    final k = ((_time - at) / (blendTime * _tempo)).clamp(0.0, 1.0);
    return k * k * (3 - 2 * k);
  }

  double _lerp(double a, double b) => a + (b - a) * _blend;

  double get _airTime => _lerp(_airOf(_was), _airOf(_now));
  double get _height => _lerp(_heightOf(_was), _heightOf(_now));

  /// How far through the phase it's in, 0 to 1.
  double get _share => switch (_phase) {
    _Phase.hopOn || _Phase.hopOff => _time / hopTime,
    _Phase.stick => _time / stickTime,
    _Phase.contact => _time / contactTime,
    _Phase.air => _time / _airTime,
    _Phase.done => 1.0,
  }.clamp(0.0, 1.0);

  /// How far through the bounce in the air it is, 0 to 1 (0 off it).
  double get airShare => _phase == _Phase.air ? _share : 0;

  /// The side of the leaf it's on, or coming down on: -1 left, 0 the
  /// middle, 1 right.
  int get lane => _laneTo;

  /// How far to the side of the leaf's middle it is now, in art pixels:
  /// it crosses from one side to another as it flies, easing in and out.
  double get drift {
    if (_phase != _Phase.air) return _laneTo * laneGap;
    final k = _share;
    final eased = k * k * (3 - 2 * k);
    return (_laneFrom + (_laneTo - _laneFrom) * eased) * laneGap;
  }

  /// The button that's right for a press now (-1 left, 0 middle, 1
  /// right): the one on the side of the landing the press would count
  /// for, which nudges it back to the middle.
  int get want => _late ? _laneFrom : _laneTo;

  /// [lateGrace] on its own clock, which runs [tempo] times as fast: the
  /// grace is as long for the finger however fast it bounces.
  double get _grace => lateGrace * _tempo;

  /// Whether a press now would be a late one, for the landing it's just
  /// left.
  bool get _late =>
      _phase == _Phase.air &&
      _bounce > 0 &&
      _time < _grace &&
      !_landingTapped &&
      _raisedAt == null;

  /// The point on the ground it's over (it sorts by this).
  Offset get at {
    final on = onto + inFront;
    return switch (_phase) {
      _Phase.hopOn => Offset.lerp(from, on, _share)!,
      _Phase.hopOff => Offset.lerp(on + Offset(drift, 0), from, _share)!,
      _Phase.done || _Phase.stick => from,
      _Phase.air when flyingOff => Offset.lerp(
        on + Offset(_laneFrom * laneGap, 0),
        from,
        _spinShare,
      )!,
      _ => on + Offset(drift, 0),
    };
  }

  /// How high its feet are over [at].
  double get lift {
    final k = _share;
    return switch (_phase) {
      _Phase.hopOn => surface * k + hopArc * math.sin(math.pi * k),
      _Phase.hopOff => surface * (1 - k) + hopArc * math.sin(math.pi * k),
      _Phase.contact => surface - inFront.dy - (sag ? 1 : 0),
      // The finale comes down onto the moss beside it, not the leaf.
      _Phase.air when flyingOff =>
        (surface - inFront.dy) * (1 - _spinShare) +
            _height * math.sin(math.pi * k),
      _Phase.air => surface - inFront.dy + _height * math.sin(math.pi * k),
      _Phase.done || _Phase.stick => 0,
    };
  }

  /// Whether it's mid-trick, and how many half turns it has spun.
  bool get spinning =>
      _phase == _Phase.air && _now.step == streakForFlip && !gentle;
  int get spun => spinning ? (_spinShare * _halves).floor() : 0;

  /// How many half turns the trick in the air spins: always whole turns,
  /// so it lands facing as it left.
  int get _halves => spinHalves + spinMore * (_now.tier - 1);

  /// How far through its spin a flip is: a flip raised late spins in the
  /// time it has left.
  double get _spinShare {
    final at = _raisedAt;
    if (at == null) return _share;
    final from = at / _airTime;
    return ((_share - from) / (1 - from)).clamp(0.0, 1.0);
  }

  /// The frame it shows.
  CritterPose get pose {
    final k = _share;
    switch (_phase) {
      case _Phase.hopOn || _Phase.hopOff:
        return k < 0.15 || k > 0.85 ? CritterPose.crouch : CritterPose.stretch;
      case _Phase.contact:
        return _bounce == 0 ? CritterPose.crouch : CritterPose.squash;
      case _Phase.air:
        if (spinning) {
          // Facing straight out on each half turn's middle.
          final half = (_spinShare * _halves) % 1;
          return half > 0.25 && half < 0.75
              ? CritterPose.front
              : CritterPose.happy;
        }
        if (k < 0.3 || k > 0.75) return CritterPose.stretch;
        return _now.step == 0 ? CritterPose.happy : CritterPose.surprised;
      case _Phase.stick:
        final t = _time;
        if (t < stickSquash) return CritterPose.squash;
        if (t < stickRise) return CritterPose.crouch;
        return CritterPose.wink;
      case _Phase.done:
        return CritterPose.rest;
    }
  }

  /// A press of the button that's right just now ([want]).
  bool tap() => hit(want);

  /// A press of [button] (-1 left, 0 middle, 1 right): good if it's the
  /// one on its side, which nudges it back to the middle ([want]), and on the beat
  /// ([goodFrom] of the way down, on the leaf, or within [lateGrace] of
  /// leaving a landing that wasn't pressed for). It sends the next bounce
  /// higher (or a late one, this one), a trick every [streakForFlip] in a
  /// row; right as it touches down ([perfectWithin]) it's perfect. The
  /// wrong button, or any going up, is a miss and ends the streak. One
  /// counts a bounce, and a second press for a landing just pressed for is
  /// ignored, as is any once its run is over ([ending]) or it's spinning
  /// off. Returns whether it was good.
  bool hit(int button) {
    if (!onIt || _tappedThis || gentle || _ending || flyingOff) return false;
    final air = _phase == _Phase.air;
    final soon = air && _bounce > 0 && _time < _grace;
    // A landing pressed for in time and again just after: one press.
    if (soon && _landingTapped) return false;
    final late = soon && _raisedAt == null;
    final right = button == want;
    final good =
        right &&
        (_phase == _Phase.contact || (air && _share >= goodFrom) || late);
    _tappedThis = true;
    if (!good) {
      _events.add(const BounceEvent(BounceEventKind.miss, 0));
      _lose();
      _next = _plain;
      return false;
    }
    final within = perfectWithin * _tempo;
    final perfect =
        !late && (air ? _airTime - _time <= within : _time <= within);
    _streak++;
    _best = math.max(_best, _streak);
    final step = (_streak - 1) % streakForFlip + 1;
    final tier = math.min(_streak ~/ streakForFlip, topTier);
    final trick = step == streakForFlip;
    if (trick) _tricks = math.max(_tricks, tier);
    final _Hop hop = (step: step, tier: tier, perfect: perfect, off: false);
    if (late) {
      _tappedLate = true;
      _was = _now;
      _now = hop;
      _raisedAt = _time;
    } else {
      _next = hop;
    }
    _events.add(
      BounceEvent(
        BounceEventKind.good,
        step,
        tier: tier,
        perfect: perfect,
        streak: _streak,
      ),
    );
    return true;
  }

  /// The streak's over; after the warm-up, so is its run.
  void _lose() {
    if (_streak > 0) {
      _events.add(BounceEvent(BounceEventKind.lost, _streak, tier: _tricks));
    }
    _streak = 0;
    if (!warmingUp) _ending = true;
  }

  /// The side the next bounce comes down on: any of the three, but not
  /// the same one three times running.
  int _pick() {
    final r = random;
    if (r == null || gentle) return 0;
    var to = r.nextInt(3) - 1;
    if (to == _laneTo && _same >= 2) to = (to + 1 + r.nextInt(2) + 1) % 3 - 1;
    return to;
  }

  /// Into the air on [hop], over to the side it'll come down on.
  void _launch(_Hop hop) {
    final to = hop.off ? _laneTo : _pick();
    _same = to == _laneTo ? _same + 1 : 1;
    _laneFrom = _laneTo;
    _laneTo = to;
    _tappedThis = false;
    _tappedLate = false;
    _phase = _Phase.air;
    _was = hop;
    _now = hop;
    _raisedAt = null;
    _next = _plain;
  }

  /// Whether its next bounce is a trick: the last good tap made a streak.
  bool get flipsNext => _next.step == streakForFlip;

  /// Moves on by [dt] seconds.
  void update(double dt) {
    // On the leaf its clock runs faster as the streak grows.
    _time += dt * (onIt ? _tempo : 1);
    while (true) {
      switch (_phase) {
        case _Phase.hopOn when _time >= hopTime:
          _time -= hopTime;
          _phase = _Phase.contact;
          _events.add(const BounceEvent(BounceEventKind.beat, 0));
        case _Phase.contact when _time >= contactTime:
          _time -= contactTime;
          if (_ending && _tricks > 0) {
            // Its run's over: a flip off the leaf.
            _landingTapped = false;
            _pendingLoss = false;
            _launch(_dismount);
          } else if (_ending || (_bounce >= bounces && _streak == 0)) {
            _phase = _Phase.hopOff;
          } else {
            // A bounce with no tap on its way down or landing ends the
            // streak, unless a late one may still come.
            _landingTapped = _tappedThis && !_tappedLate;
            if (!_tappedThis && _bounce > 0 && _streak > 0) {
              _pendingLoss = true;
            }
            _launch(_next);
          }
        case _Phase.air when _pendingLoss && (_time >= _grace || _tappedThis):
          // The landing went untapped and no late tap came for it.
          _pendingLoss = false;
          if (!_tappedLate) {
            _events.add(const BounceEvent(BounceEventKind.miss, 0));
            _lose();
          }
        case _Phase.air when _time >= _airTime:
          _time -= _airTime;
          _bounce++;
          _raisedAt = null;
          if (_now.off) {
            // Spun off onto the moss: it sticks the landing.
            _events.add(
              BounceEvent(BounceEventKind.landed, streakForFlip, tier: _tricks),
            );
            _phase = _Phase.stick;
            _streak = 0;
            _now = _plain;
            _next = _plain;
          } else {
            _phase = _Phase.contact;
            _tempo = gentle ? 1 : tempoAt(_streak);
            _events.add(const BounceEvent(BounceEventKind.beat, 0));
          }
        case _Phase.stick when _time >= stickTime:
          _time = 0;
          _phase = _Phase.done;
          return;
        case _Phase.hopOff when _time >= hopTime:
          _time = 0;
          _phase = _Phase.done;
          return;
        default:
          return;
      }
    }
  }

  /// A landing went untapped: the streak's lost unless a late tap comes
  /// within [lateGrace].
  bool _pendingLoss = false;
}

/// A bounce: its [step] up the streak (0 plain, [Bounce.streakForFlip] a
/// trick), the tricks earned by then ([tier]: for a trick, which it is),
/// whether a [perfect] tap sent it up, and whether it spins [off] the leaf.
typedef _Hop = ({int step, int tier, bool perfect, bool off});

const _Hop _plain = (step: 0, tier: 0, perfect: false, off: false);

/// The flip off that ends a run whose streak was lost.
const _Hop _dismount = (step: 3, tier: 1, perfect: false, off: true);

/// What happened on a [Bounce]: its feet touching down on the leaf (a
/// beat), a good press (its [level], 1 up to
/// [Bounce.streakForFlip], a trick; [perfect] if it came right as it
/// touched down), a miss (the wrong button, one off the beat, or a
/// landing let go by mid-streak), a streak of [level] lost, or its flip
/// off landed. [tier]
/// is the tricks earned by then: for a trick's tap, which trick it is.
class BounceEvent {
  const BounceEvent(
    this.kind,
    this.level, {
    this.tier = 0,
    this.perfect = false,
    this.streak = 0,
  });

  final BounceEventKind kind;
  final int level, tier;

  /// For a good press, how many there have been in a row, tricks and all.
  final int streak;
  final bool perfect;

  @override
  String toString() =>
      'BounceEvent(${kind.name}, $level, tier $tier'
      '${perfect ? ', perfect' : ''})';
}

enum BounceEventKind { beat, good, miss, lost, landed }

enum _Phase { hopOn, contact, air, hopOff, stick, done }
