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
/// rising and falling and beaming at the top. A tap ([tap]) while it's
/// coming down or on the leaf ([goodTap]) sends the next bounce higher
/// ([boostHeight]); [streakForFlip] good taps in a row send it higher still
/// with a spin in the air ([flipHeight], [spinning]): the flip is its
/// finale, a backflip off the leaf that carries it over to [from], where it
/// sticks the landing in a hero's crouch ([landing], [stickTime]) and the
/// go's over. A tap a moment late,
/// just after it's left the leaf ([lateGrace]), still counts: the bounce
/// it's already on eases up into the higher one. Each good tap and each
/// streak lost is a [BounceEvent] ([takeEvents]), for the scene's combo
/// effects. Taps make it more fun, not more of anything: a go fills the
/// same block however it's tapped. With Reduce Motion ([gentle]) it
/// bounces low, taps don't send it higher and there's no spin.
class Bounce {
  Bounce({
    required this.from,
    required this.onto,
    required this.surface,
    this.gentle = false,
    this.bounces = defaultBounces,
  });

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

  /// A bounce: how long its feet are on the leaf, and in the air.
  static const contactTime = 0.16, airTime = 0.7;

  /// How high a bounce goes: plain, gentle (Reduce Motion), after a good
  /// tap, after two in a row, and after [streakForFlip] in a row.
  static const height = 10.0,
      gentleHeight = 3.0,
      boostHeight = 18.0,
      superHeight = 23.0,
      flipHeight = 32.0;

  /// How much longer a boosted bounce stays up, for its height.
  static const boostAir = 1.3, superAir = 1.45, flipAir = 1.8;

  /// Good taps in a row for a flip.
  static const streakForFlip = 3;

  /// A tap is good from this share of the way down a bounce, or on the
  /// leaf.
  static const goodFrom = 0.5;

  /// A tap this many seconds after it leaves the leaf still counts for
  /// that landing (if it wasn't tapped already): a finger reacting to the
  /// landing comes a little after it. A bounce caught that late eases into
  /// its new height over [blendTime].
  static const lateGrace = 0.14, blendTime = 0.18;

  /// How many half turns a flip spins.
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

  /// The next bounce's level, and the one in the air now (0 plain, then
  /// the good taps in a row that sent it up: [streakForFlip] a flip).
  int _next = 0, _now = 0;

  /// The level the bounce in the air was at before a late tap raised it,
  /// and when (seconds into the air), easing between them.
  int _was = 0;
  double? _raisedAt;

  int _streak = 0;

  /// Whether this bounce has been tapped (from leaving the leaf to leaving
  /// it again), whether that tap was a late one for the landing before,
  /// and whether the landing it just left was tapped in time.
  bool _tappedThis = false, _tappedLate = false, _landingTapped = false;

  final List<BounceEvent> _events = [];

  /// Good taps in a row ([streakForFlip] makes a flip).
  int get streak => _streak;

  /// How many of the combo's pips are lit: the good taps in a row, or all
  /// of them from the tap that makes a flip till it lands.
  int get combo => flipComing ? streakForFlip : _streak;

  /// Whether a flip is on its way: the last good tap made one, or it's
  /// flipping now.
  bool get flipComing =>
      _next == streakForFlip || (_phase == _Phase.air && _now == streakForFlip);

  /// The bounce in the air's level (0 plain, [streakForFlip] a flip).
  int get level => _phase == _Phase.air ? _now : 0;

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

  /// Whether this bounce in the air is the flip off the leaf.
  bool get _flipping => _phase == _Phase.air && _now == streakForFlip;

  /// Whether it's on the trampoline (not hopping on or off).
  bool get onIt => _phase == _Phase.contact || _phase == _Phase.air;

  /// Whether the leaf is pressed down: its feet are on it.
  bool get sag => _phase == _Phase.contact && _bounce > 0;

  /// How many bounces it has landed.
  int get landed => _bounce;

  static double _airOf(int level) => switch (level) {
    0 => airTime,
    1 => airTime * boostAir,
    2 => airTime * superAir,
    _ => airTime * flipAir,
  };

  double _heightOf(int level) => gentle
      ? gentleHeight
      : switch (level) {
          0 => height,
          1 => boostHeight,
          2 => superHeight,
          _ => flipHeight,
        };

  /// How far a late tap's raise has eased in, 0 to 1.
  double get _blend {
    final at = _raisedAt;
    if (at == null) return 1;
    final k = ((_time - at) / blendTime).clamp(0.0, 1.0);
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

  /// The point on the ground it's over (it sorts by this).
  Offset get at {
    final on = onto + inFront;
    return switch (_phase) {
      _Phase.hopOn => Offset.lerp(from, on, _share)!,
      _Phase.hopOff => Offset.lerp(on, from, _share)!,
      _Phase.done || _Phase.stick => from,
      _Phase.air when _flipping => Offset.lerp(on, from, _spinShare)!,
      _ => on,
    };
  }

  /// How high its feet are over [at].
  double get lift {
    final k = _share;
    return switch (_phase) {
      _Phase.hopOn => surface * k + hopArc * math.sin(math.pi * k),
      _Phase.hopOff => surface * (1 - k) + hopArc * math.sin(math.pi * k),
      _Phase.contact => surface - inFront.dy - (sag ? 1 : 0),
      // The flip comes down onto the moss beside it, not the leaf.
      _Phase.air when _flipping =>
        (surface - inFront.dy) * (1 - _spinShare) +
            _height * math.sin(math.pi * k),
      _Phase.air => surface - inFront.dy + _height * math.sin(math.pi * k),
      _Phase.done || _Phase.stick => 0,
    };
  }

  /// Whether it's mid-flip, and how many half turns it has spun.
  bool get spinning => _flipping && !gentle;
  int get spun => spinning ? (_spinShare * spinHalves).floor() : 0;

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
          final half = (_spinShare * spinHalves) % 1;
          return half > 0.25 && half < 0.75
              ? CritterPose.front
              : CritterPose.happy;
        }
        if (k < 0.3 || k > 0.75) return CritterPose.stretch;
        return _now == 0 ? CritterPose.happy : CritterPose.surprised;
      case _Phase.stick:
        final t = _time;
        if (t < stickSquash) return CritterPose.squash;
        if (t < stickRise) return CritterPose.crouch;
        return CritterPose.wink;
      case _Phase.done:
        return CritterPose.rest;
    }
  }

  /// A tap on it: good ([goodFrom] of the way down, on the leaf, or within
  /// [lateGrace] of leaving a landing that wasn't tapped) sends the next
  /// bounce higher (or a late one, this one), a flip after [streakForFlip]
  /// in a row; early (going up) ends the streak. One counts a bounce, and
  /// a second tap for a landing just tapped is ignored. Returns whether it
  /// was good.
  bool tap() {
    if (!onIt || _tappedThis || gentle) return false;
    final air = _phase == _Phase.air;
    final soon = air && _bounce > 0 && _time < lateGrace;
    // A landing tapped in time and tapped again just after: one tap.
    if (soon && _landingTapped) return false;
    final late = soon && _raisedAt == null;
    final good =
        _phase == _Phase.contact || (air && _share >= goodFrom) || late;
    _tappedThis = true;
    if (!good) {
      _lose();
      _next = 0;
      return false;
    }
    _streak++;
    final level = math.min(_streak, streakForFlip);
    if (level == streakForFlip) _streak = 0;
    if (late) {
      _tappedLate = true;
      _was = _now;
      _now = level;
      _raisedAt = _time;
    } else {
      _next = level;
    }
    _events.add(BounceEvent(BounceEventKind.good, level));
    return true;
  }

  void _lose() {
    if (_streak > 0) {
      _events.add(BounceEvent(BounceEventKind.lost, _streak));
    }
    _streak = 0;
  }

  /// Whether its next bounce is a flip: the last good tap made a streak.
  bool get flipsNext => _next == streakForFlip;

  /// Moves on by [dt] seconds.
  void update(double dt) {
    _time += dt;
    while (true) {
      switch (_phase) {
        case _Phase.hopOn when _time >= hopTime:
          _time -= hopTime;
          _phase = _Phase.contact;
        case _Phase.contact when _time >= contactTime:
          _time -= contactTime;
          if (_bounce >= bounces && _next != streakForFlip) {
            _phase = _Phase.hopOff;
            _streak = 0;
          } else {
            // A bounce with no tap on its way down or landing ends the
            // streak, unless a late one may still come.
            _landingTapped = _tappedThis && !_tappedLate;
            if (!_tappedThis && _bounce > 0 && _streak > 0) {
              _pendingLoss = true;
            }
            _tappedThis = false;
            _tappedLate = false;
            _phase = _Phase.air;
            _was = _next;
            _now = _next;
            _raisedAt = null;
            _next = 0;
          }
        case _Phase.air
            when _pendingLoss && (_time >= lateGrace || _tappedThis):
          // The landing went untapped and no late tap came for it.
          _pendingLoss = false;
          if (!_tappedLate) _lose();
        case _Phase.air when _time >= _airTime:
          _time -= _airTime;
          _bounce++;
          _raisedAt = null;
          if (_now == streakForFlip) {
            // Flipped off onto the moss: it sticks the landing.
            _events.add(const BounceEvent(BounceEventKind.landed, 3));
            _phase = _Phase.stick;
            _streak = 0;
            _now = 0;
            _next = 0;
          } else {
            _phase = _Phase.contact;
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

/// What happened on a [Bounce]: a good tap (its [level], 1 up to
/// [Bounce.streakForFlip], the flip), a streak of [level] lost, or a flip
/// landed.
class BounceEvent {
  const BounceEvent(this.kind, this.level);

  final BounceEventKind kind;
  final int level;

  @override
  String toString() => 'BounceEvent(${kind.name}, $level)';
}

enum BounceEventKind { good, lost, landed }

enum _Phase { hopOn, contact, air, hopOff, stick, done }
