import 'dart:math' as math;
import 'dart:ui';

import 'critters.dart';

/// Where a tuck-in is.
enum TuckPhase {
  /// Sleepy beside the bed, waiting to be tucked in: the player pulls the
  /// covers back.
  sleepy,

  /// The covers are back: it hops onto the mattress and walks up it.
  climbing,

  /// Lying in bed with the covers back: the player pulls them up.
  inBed,

  /// The covers just pulled up to its chin: it snuggles down and smiles
  /// as its eyes close.
  tucked,

  /// Asleep, for the bed's nap time.
  asleep,

  /// Never tucked in, it dozed off beside the bed.
  dozing,

  /// Awake: it hops out (or up, beside it) and the covers go back.
  waking,

  /// Over: it's back beside the bed.
  done,
}

/// What just happened in a tuck-in ([TuckIn.takeEvent]), for the game to
/// pay and the screen to show.
enum TuckEvent {
  /// It's by the bed, sleepy, waiting to be tucked in.
  sleepy,

  /// The covers snapped back.
  opened,

  /// It's lying in bed, waiting for the covers.
  inBed,

  /// The covers snapped up to its chin.
  tucked,

  /// It fell asleep, tucked in: a whole block.
  asleep,

  /// It dozed off beside the bed, never tucked in: [Nursling.dozeShare].
  dozed,

  /// It woke up and is getting out.
  woke,
}

/// A bug's nap in a bed, after its plan (`docs/tuck-in-plan.md`): sleepy,
/// it waits beside the bed ([from]); the player pulls the covers back
/// with a swipe ([drag], [release]: past halfway they snap open); it
/// climbs in, walks up the mattress and lies down with its head on the
/// pillow; the player pulls the covers up to its chin; it snuggles down,
/// smiles and falls asleep for [napTime]; then it wakes and hops out.
/// Left sleepy for [sleepyTime], it dozes off beside the bed instead.
/// Nothing is ever lost: a cover let go short slides back.
///
/// [cover] is where the quilt is: 0 up over the bed, 1 pulled all the way
/// back. The bug's feet are where it shows them ([feet]: beside the bed,
/// on the mattress, or lying with its mouth on the pillow, [lying]); it
/// sorts just in front of the bed ([at]) and is drawn [lift] above that.
/// Timing is real seconds, but naps and waiting count the garden's
/// ([rate]: its play speed).
class TuckIn {
  TuckIn({
    required this.from,
    required this.bedFoot,
    required this.climbOn,
    required this.climbTo,
    required this.lying,
    required this.napTime,
    required this.sleepyTime,
    this.gentle = false,
  });

  /// Where it waits beside the bed, its feet on the ground.
  final Offset from;

  /// The bed's foot (its plot's): it sorts just in front of it in bed.
  final Offset bedFoot;

  /// Where its feet step onto the mattress, and where they are as it lies
  /// down at the top of it.
  final Offset climbOn, climbTo;

  /// Where its feet are drawn lying in bed, so its mouth is on the pillow.
  final Offset lying;

  /// How long it naps, and how long it waits sleepy before dozing off
  /// beside the bed, in the garden's time.
  final Duration napTime, sleepyTime;

  /// With Reduce Motion: no hops or walking up the bed, and the covers
  /// snap at once.
  final bool gentle;

  /// The garden's play speed, set each frame: naps and waiting run by it.
  double rate = 1;

  /// How far a finger pulls for the covers to go all the way, in art
  /// pixels: longer than the quilt slides, so the swipe has room.
  static const swipe = 36.0;

  /// How fast the covers slide to where they're going when let go, a
  /// share a second.
  static const slideSpeed = 4.0;

  /// Let go past this share of the way, the covers go the rest.
  static const snapAt = 0.5;

  /// A beat after the covers open before it climbs in.
  static const climbDelay = 0.35;

  /// Hopping onto the mattress, walking up it and lying down.
  static const hopTime = 0.45, walkTime = 0.9, lieTime = 0.35;

  /// How high the hop on and off arcs.
  static const hopArc = 6.0;

  /// From the covers coming up to its eyes closed.
  static const tuckTime = 1.4;

  /// Getting out: the covers going back, then the hop down.
  static const wakeTime = 1.2;

  /// How long between drowsy blinks waiting, and how long one lasts.
  static const drowseEvery = 2.6, drowseFor = 0.9;

  TuckPhase get phase => _phase;
  TuckPhase _phase = TuckPhase.sleepy;

  double get cover => _cover;
  double _cover = 0;

  /// Whether a finger is on the covers.
  bool get held => _held;
  bool _held = false;

  double _time = 0;

  /// Garden seconds waited sleepy, or asleep.
  double _garden = 0;

  final _events = <TuckEvent>[TuckEvent.sleepy];

  /// The next thing that happened, oldest first; null once they're all
  /// taken.
  TuckEvent? takeEvent() => _events.isEmpty ? null : _events.removeAt(0);

  /// Whether a finger can move the covers now: back while it's sleepy,
  /// up while it's lying in bed.
  bool get grabbable =>
      (_phase == TuckPhase.sleepy && _cover < 1) ||
      (_phase == TuckPhase.inBed && _cover > 0);

  /// Whether the bed calls for a finger now ([grabbable], none on it):
  /// it glows (`BedGlow`) so the player knows to swipe.
  bool get beckons => grabbable && !_held;

  /// Seconds (the screen's, not the garden's) it has been in its [phase].
  double get phaseTime => _time;

  /// Rows the covers ride up past its chin as they snap up, settling with
  /// a little bounce: one row for a moment after [TuckPhase.tucked], then
  /// none (none when [gentle]).
  /// Asleep, they rise that row again as it breathes in ([breathingIn]).
  int get settle =>
      (!gentle &&
              _phase == TuckPhase.tucked &&
              _time >= settleFrom &&
              _time < settleTo) ||
          breathingIn
      ? 1
      : 0;

  /// Asleep, it breathes slowly, once every [breathEvery] seconds from
  /// [breathFrom]: breathing in for [breathIn] of each, the covers lifted
  /// a row over its chin.
  static const breathEvery = 3.2, breathIn = 0.45, breathFrom = 0.8;

  /// How far through a breath it is [t] seconds into its sleep (0 to 1),
  /// or null before the first.
  static double? breathAt(double t) =>
      t < breathFrom ? null : ((t - breathFrom) % breathEvery) / breathEvery;

  /// Whether it's breathing in now, asleep in bed (never with [gentle]).
  bool get breathingIn {
    if (gentle || _phase != TuckPhase.asleep) return false;
    final k = breathAt(_time);
    return k != null && k < breathIn;
  }

  /// Now and then it smiles in its sleep, dreaming something nice: for
  /// [dreamFor] seconds from [dreamFrom] into every [dreamEvery].
  static const dreamEvery = 11.0, dreamFrom = 6.5, dreamFor = 1.8;

  /// Whether it's smiling in its sleep now, asleep in bed (never with
  /// [gentle]).
  bool get dreaming =>
      !gentle &&
      _phase == TuckPhase.asleep &&
      _time % dreamEvery >= dreamFrom &&
      _time % dreamEvery < dreamFrom + dreamFor;

  /// When the covers' bounce past its chin starts and ends, in seconds
  /// after they reach it.
  static const settleFrom = 0.03, settleTo = 0.15;

  /// Whether it's done and back beside the bed.
  bool get done => _phase == TuckPhase.done;

  /// Whether it's lying in bed (its head on the pillow, its body under
  /// where the covers go).
  bool get lyingDown => switch (_phase) {
    TuckPhase.inBed || TuckPhase.tucked || TuckPhase.asleep => true,
    TuckPhase.waking => _time < wakeTime / 2,
    _ => false,
  };

  /// Whether it's on the bed at all (climbing in, lying, getting out).
  bool get onBed => switch (_phase) {
    TuckPhase.climbing ||
    TuckPhase.inBed ||
    TuckPhase.tucked ||
    TuckPhase.asleep ||
    TuckPhase.waking => true,
    _ => false,
  };

  /// A finger takes the covers. Returns whether it could ([grabbable]).
  bool grab() {
    if (!grabbable) return false;
    _held = true;
    return true;
  }

  /// The finger moved [dy] art pixels down: pulling the covers back
  /// (down) while it's sleepy, up while it's in bed. They never go the
  /// other way past where they started.
  void drag(double dy) {
    if (!_held) return;
    _cover = (_cover + dy / swipe).clamp(0.0, 1.0);
  }

  /// The finger let go: past [snapAt] the covers go the rest of the way,
  /// otherwise they slide back.
  void release() => _held = false;

  /// Where the covers are going when no finger holds them.
  double get _coverGoal => switch (_phase) {
    TuckPhase.sleepy => _cover >= snapAt && _opening ? 1 : 0,
    TuckPhase.climbing => 1,
    TuckPhase.inBed => _cover <= 1 - snapAt && _closing ? 0 : 1,
    TuckPhase.tucked || TuckPhase.asleep => 0,
    TuckPhase.waking => _time < wakeTime * 0.8 ? 1 : 0,
    TuckPhase.dozing || TuckPhase.done => 0,
  };

  /// Once let go past halfway, the covers are on their way: a finger
  /// can't catch them back.
  bool _opening = false, _closing = false;

  void update(double dt) {
    _time += dt;
    if (!_held) {
      if (_phase == TuckPhase.sleepy && _cover >= snapAt) _opening = true;
      if (_phase == TuckPhase.inBed && _cover <= 1 - snapAt) _closing = true;
      final goal = _coverGoal;
      final step = gentle ? 1.0 : slideSpeed * dt;
      _cover = goal > _cover
          ? math.min(goal, _cover + step)
          : math.max(goal, _cover - step);
    }
    switch (_phase) {
      case TuckPhase.sleepy:
        if (_opening && _cover >= 1) {
          _events.add(TuckEvent.opened);
          _to(TuckPhase.climbing);
          return;
        }
        if (_held || _cover > 0) return;
        _garden += dt * rate;
        if (_garden >= _seconds(sleepyTime)) {
          _events.add(TuckEvent.dozed);
          _to(TuckPhase.dozing);
        }
      case TuckPhase.climbing:
        if (gentle || _time >= climbDelay + hopTime + walkTime + lieTime) {
          _events.add(TuckEvent.inBed);
          _to(TuckPhase.inBed);
        }
      case TuckPhase.inBed:
        if (_closing && _cover <= 0) {
          _events.add(TuckEvent.tucked);
          _to(TuckPhase.tucked);
        }
      case TuckPhase.tucked:
        if (gentle || _time >= tuckTime) {
          _events.add(TuckEvent.asleep);
          _to(TuckPhase.asleep);
        }
      case TuckPhase.asleep || TuckPhase.dozing:
        _garden += dt * rate;
        if (_garden >= _seconds(napTime)) {
          _events.add(TuckEvent.woke);
          _to(TuckPhase.waking);
        }
      case TuckPhase.waking:
        if (gentle || _time >= wakeTime) _to(TuckPhase.done);
      case TuckPhase.done:
        break;
    }
  }

  /// Wakes it now (the jar's other things want it, or tests).
  void wake() {
    if (_phase == TuckPhase.asleep || _phase == TuckPhase.dozing) {
      _events.add(TuckEvent.woke);
      _to(TuckPhase.waking);
    }
  }

  bool _dozed = false;

  void _to(TuckPhase phase) {
    if (_phase == TuckPhase.dozing) _dozed = true;
    _phase = phase;
    _time = 0;
    _garden = 0;
    _held = false;
  }

  static double _seconds(Duration d) => d.inMicroseconds / 1e6;

  /// Where its feet are drawn now.
  Offset get feet {
    switch (_phase) {
      case TuckPhase.sleepy || TuckPhase.dozing || TuckPhase.done:
        return from;
      case TuckPhase.climbing:
        if (gentle) return lying;
        final t = _time - climbDelay;
        if (t < 0) return from;
        if (t < hopTime) return Offset.lerp(from, climbOn, t / hopTime)!;
        final w = (t - hopTime) / walkTime;
        if (w < 1) return Offset.lerp(climbOn, climbTo, _ease(w))!;
        return climbTo;
      case TuckPhase.inBed || TuckPhase.tucked || TuckPhase.asleep:
        return lying;
      case TuckPhase.waking:
        if (_dozed) return from;
        final k = ((_time - wakeTime / 2) / (wakeTime / 2)).clamp(0.0, 1.0);
        if (k <= 0) return lying;
        return Offset.lerp(climbOn, from, k)!;
    }
  }

  /// How high the hop on or off lifts it, over [feet].
  double get _hop {
    if (gentle) return 0;
    switch (_phase) {
      case TuckPhase.climbing:
        final t = (_time - climbDelay) / hopTime;
        return t > 0 && t < 1 ? hopArc * math.sin(math.pi * t) : 0;
      case TuckPhase.waking:
        if (_dozed) return 0;
        final k = (_time - wakeTime / 2) / (wakeTime / 2);
        return k > 0 && k < 1 ? hopArc * math.sin(math.pi * k) : 0;
      default:
        return 0;
    }
  }

  /// The point on the ground it sorts by: beside the bed, its feet; on
  /// it, just in front of the bed's foot (so it's drawn over the bed,
  /// under the covers).
  Offset get at {
    final f = feet;
    if (!onBed || (f - from).distance < 0.5) return f;
    return Offset(f.dx, bedFoot.dy + 1);
  }

  /// How high its feet are drawn over [at].
  double get lift => at.dy - feet.dy + _hop;

  /// The frame it shows.
  CritterPose get pose {
    switch (_phase) {
      case TuckPhase.sleepy:
        // Drowsy: its eyes droop now and then.
        final k = _time % drowseEvery;
        if (k < drowseFor) {
          return k < drowseFor / 4 || k > drowseFor * 3 / 4
              ? CritterPose.blinkHalf
              : CritterPose.blink;
        }
        return CritterPose.rest;
      case TuckPhase.climbing:
        if (gentle) return CritterPose.front;
        final t = _time - climbDelay;
        if (t < 0) return CritterPose.surprised;
        if (t < hopTime) {
          final k = t / hopTime;
          return k < 0.15 || k > 0.85
              ? CritterPose.crouch
              : CritterPose.stretch;
        }
        if (t < hopTime + walkTime) {
          final w = CritterPose.walk;
          return w[((t - hopTime) * 10).floor() % w.length];
        }
        return CritterPose.crouch;
      case TuckPhase.inBed:
        return CritterPose.front;
      case TuckPhase.tucked:
        if (_time < tuckTime * 0.35) return CritterPose.happy;
        return _time < tuckTime * 0.7
            ? CritterPose.blinkHalf
            : CritterPose.blink;
      case TuckPhase.asleep || TuckPhase.dozing:
        return dreaming ? CritterPose.happy : CritterPose.blink;
      case TuckPhase.waking:
        if (_time < wakeTime / 4) return CritterPose.blinkHalf;
        if (_time < wakeTime / 2) return CritterPose.happy;
        final k = (_time - wakeTime / 2) / (wakeTime / 2);
        if (_dozed) return CritterPose.happy;
        return k < 0.15 || k > 0.85 ? CritterPose.crouch : CritterPose.stretch;
      case TuckPhase.done:
        return CritterPose.rest;
    }
  }

  static double _ease(double t) => t * t * (3 - 2 * t);
}
