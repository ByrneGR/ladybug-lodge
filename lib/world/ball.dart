import 'dart:math' as math;
import 'dart:ui';

/// The ball (`docs/ball-rally-plan.md`): the first toy, free, a magic ball
/// lying loose on the moss (no plot). A rally: the player taps it and it
/// arcs over ([shoot]) to a spot by a bug, which heads it back; the bug's
/// touch fills it with magic and it floats up ([lift]) to hang over a path
/// node, bobbing, then blinks ([blinking]); tapped while it can be
/// ([catchable]) it's shot again, and if not, its magic goes out and it
/// drops ([BallMode.dropping]) and lies there, an ordinary ball.
///
/// A throw is charged: a finger held on it ([startCharge]) powers it up
/// over [chargeTime] (a floating one holds still meanwhile, its magic
/// kept), and let go ([release]) the power says how far and high it goes
/// ([shoot]'s `power`).
///
/// Everything it does lands on a point it's given (a path node, or beside
/// one), so a bug can always get to it. All in art pixels and seconds.
/// [at] is the point on the moss under it; [height] is how far up it is.
class Ball {
  Ball(this.at);

  /// The point on the moss under it.
  Offset at;

  /// How far up it is, and (dropping) how fast it's rising.
  double height = 0, rise = 0;

  /// How far it has gone in all, for its spin.
  double rolled = 0;

  BallMode get mode => _mode;
  BallMode _mode = BallMode.lying;

  /// Its radius on the moss.
  static const radius = 5.0;

  /// A shot's speed over the moss, and its least and most time in the air.
  static const shotSpeed = 120.0;
  static const shotLeast = 0.5, shotMost = 1.3;

  /// How high a shot arcs: [shotPeak] plus [shotPeakPer] of how far it
  /// goes.
  static const shotPeak = 22.0, shotPeakPer = 0.12;

  /// Its fall, art pixels a second squared, dropping.
  static const gravity = 260.0;

  /// Dropping (its magic gone out): the share of its speed a bounce keeps,
  /// and under what speed it stops bouncing.
  static const bounciness = 0.5, stopBounce = 25.0;

  /// A shot's landing, like a real ball's: it comes down short of where
  /// it's going and bounces on toward it, each bounce lower and shorter,
  /// then rolls to a stop there. [firstBounce] of its speed coming down it
  /// keeps going up off the first, [bounceKeep] off each after; it keeps
  /// [grip] of its speed along the moss at each, bounces while a bounce
  /// would rise [minHop] or more, then rolls for [rollTime] (plus
  /// [rollPer] of its power), slowing to a stop.
  static const firstBounce = 0.55, bounceKeep = 0.5, grip = 0.65;
  static const minHop = 1.5, rollTime = 0.5, rollPer = 0.3;

  /// Floating: how long it takes to rise to its spot, how long it hangs
  /// there glowing, and how long it then blinks before its magic goes
  /// out.
  static const liftTime = 1.0, holdFor = 1.0, blinkFor = 3.0;

  /// How high it floats.
  static const floatHeight = 40.0;

  /// Its bob up and down and drift side to side while it floats: how far
  /// and how often (a second).
  static const bob = 1.5, bobRate = 0.7;
  static const drift = 2.5, driftRate = 0.3;

  /// Its blinks a second, as it starts blinking and as its magic goes out.
  static const blinkFrom = 2.0, blinkTo = 8.0;

  /// How long a held finger takes to charge it full.
  static const chargeTime = 1.2;

  /// How far it's charged (0 to 1), while a finger holds it.
  double get charge => _charge;
  double _charge = 0;

  /// Whether a finger is holding it, charging it.
  bool get charging => _charging;
  bool _charging = false;

  /// How long it's been charged full.
  double get fullFor => _fullFor;
  double _fullFor = 0;

  /// The power of its last throw (0 to 1).
  double get power => _power;
  double _power = 0;

  /// A finger down on it: it starts charging, if it can be thrown
  /// ([catchable]). Returns whether it did.
  bool startCharge() {
    if (!catchable || _charging) return false;
    _charging = true;
    _charge = 0;
    _fullFor = 0;
    return true;
  }

  /// The finger lifted: its charge, for the throw (it's no longer
  /// charging).
  double release() {
    final p = _charge;
    _charging = false;
    _charge = 0;
    _fullFor = 0;
    return p;
  }

  /// Whether it's anywhere but lying still.
  bool get moving => _mode != BallMode.lying;

  /// Whether a tap now throws it: lying still, or floating once it's up.
  bool get catchable =>
      _mode == BallMode.lying || (_mode == BallMode.floating && _t >= liftTime);

  /// Whether it's glowing with magic: on its way to a bug, or floating.
  bool get magic => _mode == BallMode.shot || _mode == BallMode.floating;

  /// Whether it's floating and blinking, its magic running out.
  bool get blinking =>
      !_charging && _mode == BallMode.floating && _t >= liftTime + holdFor;

  /// The share of its magic left while it floats (1 till it blinks, 0 as
  /// it goes out); 1 otherwise.
  double get magicLeft => _mode != BallMode.floating
      ? 1
      : (1 - (_t - liftTime - holdFor) / blinkFor).clamp(0.0, 1.0);

  /// Whether its glow shows just now (it's off between blinks).
  bool get glowing => magic && (!blinking || _blink % 1 < 0.5);

  /// How far aside it's drawn from [at] as it drifts, floating.
  double get shift => _shift;
  double _shift = 0;

  /// Where it is in the air, as drawn: its middle.
  Offset get middle => at + Offset(_shift, -radius - height);

  // A shot's or a float's start, end and time.
  Offset _from = Offset.zero, _to = Offset.zero;
  double _fromHeight = 0, _for = 0, _t = 0, _peak = 0, _floatHeight = 0;
  double _blink = 0;

  // A shot's way along the moss, its speed in the air, its bounces' speeds
  // up and their gravity, how long it rolls, and which leg it's on (0 the
  // arc, then each bounce, then the roll).
  Offset _way = Offset.zero;
  double _speed = 0, _fall = gravity, _roll = 0;
  List<double> _bounces = const [];
  int _leg = 0;

  /// How many times it's touched down on the moss (for its puffs of dust).
  int get touchdowns => _touchdowns;
  int _touchdowns = 0;

  /// How long a shot takes in all, from the throw to rolling to a stop.
  double get shotTime =>
      _for + _bounces.fold(0.0, (t, v) => t + 2 * v / _fall) + _roll;

  /// Shot to [to] with [power] (0 to 1): it arcs over (from where it is,
  /// however high), quicker and higher the harder it's thrown, comes down
  /// short of [to], bounces on toward it and rolls to a stop there ([still],
  /// with Reduce Motion: it just lands there).
  void shoot(Offset to, {double power = 0.3, bool still = false}) {
    _from = at;
    _to = to;
    _fromHeight = height;
    _power = power;
    _charging = false;
    _charge = 0;
    final gap = (to - at).distance;
    _way = gap > 0 ? (to - at) / gap : Offset.zero;
    _for = (gap / (shotSpeed * (0.8 + 0.6 * power))).clamp(shotLeast, shotMost);
    _peak = shotPeak * (0.7 + 0.8 * power) + gap * shotPeakPer;
    // Its bounces fall as its arc does, and start from how fast it comes
    // down.
    _fall = 8 * _peak / (_for * _for);
    final down = (_fromHeight + 4 * _peak) / _for;
    _bounces = [
      if (!still)
        for (
          var v = down * firstBounce;
          v * v / (2 * _fall) >= minHop;
          v *= bounceKeep
        )
          v,
    ];
    _roll = still ? 0 : rollTime + rollPer * power;
    // Its speed along the moss, so the arc, the bounces (each keeping
    // [grip] of it) and the roll come to [to] just so.
    var along = _for, keep = 1.0;
    for (final v in _bounces) {
      keep *= grip;
      along += keep * 2 * v / _fall;
    }
    along += keep * grip * _roll / 2;
    _speed = gap / along;
    _leg = 0;
    _t = 0;
    _shift = 0;
    rise = 0;
    _mode = BallMode.shot;
  }

  /// Where a shot is [t] seconds in: how far along it's come, how high it
  /// is and which leg it's on (past the last, it's done).
  (double, double, int) _shotAt(double t) {
    if (t < _for) {
      final s = t / _for;
      return (_speed * t, _fromHeight * (1 - s) + 4 * _peak * s * (1 - s), 0);
    }
    var d = _speed * _for, speed = _speed, left = t - _for;
    for (var i = 0; i < _bounces.length; i++) {
      final v = _bounces[i], lasts = 2 * v / _fall;
      speed *= grip;
      if (left < lasts) {
        return (
          d + speed * left,
          math.max(0.0, v * left - _fall * left * left / 2),
          i + 1,
        );
      }
      d += speed * lasts;
      left -= lasts;
    }
    speed *= grip;
    final leg = _bounces.length + 1;
    if (left < _roll) {
      return (d + speed * (left - left * left / (2 * _roll)), 0, leg);
    }
    return (d + speed * _roll / 2, 0, leg + 1);
  }

  /// Headed up by a bug: it rises over [liftTime] to float [up] high over
  /// [over], then hangs there, then blinks.
  void lift(Offset over, {double up = floatHeight}) {
    _from = at;
    _to = over;
    _fromHeight = height;
    _floatHeight = up;
    _t = 0;
    _blink = 0;
    rise = 0;
    _mode = BallMode.floating;
  }

  /// Moves on [dt] ([still] with Reduce Motion: no bob, drift or bounce).
  /// Returns what happened, if anything.
  BallEvent? update(double dt, {bool still = false}) {
    if (_charging) {
      final was = _charge;
      _charge = (_charge + dt / chargeTime).clamp(0.0, 1.0);
      if (_charge >= 1) _fullFor += dt;
      if (_mode == BallMode.floating) {
        // Held, it hangs still where it is.
        _shift = 0;
        return was < 1 && _charge >= 1 ? BallEvent.charged : null;
      }
      if (was < 1 && _charge >= 1) return BallEvent.charged;
    }
    switch (_mode) {
      case BallMode.lying:
        return null;
      case BallMode.shot:
        _t += dt;
        final (d, h, leg) = _shotAt(_t);
        final was = at;
        final done = leg > _bounces.length + 1;
        at = done ? _to : _from + _way * d;
        rolled += (at - was).distance;
        height = h;
        if (leg == _leg) return null;
        final from = _leg;
        _leg = leg;
        if (done) {
          height = 0;
          _mode = BallMode.lying;
          // Landing and stopping in one frame (a quick one, or no bounces):
          // it still landed.
          return from == 0 ? BallEvent.landed : BallEvent.settled;
        }
        _touchdowns++;
        return from == 0 ? BallEvent.landed : BallEvent.bounced;
      case BallMode.floating:
        _t += dt;
        if (_t < liftTime) {
          final s = _t / liftTime;
          final e = 1 - (1 - s) * (1 - s);
          at = Offset.lerp(_from, _to, e)!;
          height = _fromHeight + (_floatHeight - _fromHeight) * e;
          _shift = 0;
          return null;
        }
        at = _to;
        final f = _t - liftTime;
        // The bob and drift ease in as it gets there.
        final ease = math.min(1.0, f / 0.5);
        height =
            _floatHeight +
            (still ? 0 : bob * ease * math.sin(f * bobRate * 2 * math.pi));
        _shift = still
            ? 0
            : drift * ease * math.sin(f * driftRate * 2 * math.pi);
        if (!blinking) return null;
        final left = magicLeft;
        if (left <= 0) {
          _shift = 0;
          rise = 0;
          _mode = BallMode.dropping;
          return BallEvent.fizzled;
        }
        final before = _blink.floor();
        _blink += dt * (blinkFrom + (blinkTo - blinkFrom) * (1 - left));
        return _blink.floor() > before ? BallEvent.blinked : null;
      case BallMode.dropping:
        rise -= gravity * dt;
        height += rise * dt;
        if (height > 0) return null;
        height = 0;
        if (!still && -rise > stopBounce) {
          rise = -rise * bounciness;
          _touchdowns++;
          return BallEvent.bounced;
        }
        rise = 0;
        _mode = BallMode.lying;
        return BallEvent.settled;
    }
  }
}

/// What a [Ball] is doing.
enum BallMode { lying, shot, floating, dropping }

/// What happened to a [Ball] in an [Ball.update].
enum BallEvent {
  /// A shot came down, bouncing on toward where it was going.
  landed,

  /// It bounced again, lower.
  bounced,

  /// It blinked, floating.
  blinked,

  /// A finger holding it charged it full.
  charged,

  /// Its magic went out; it's dropping.
  fizzled,

  /// It's come to rest on the moss.
  settled,
}

/// A bug's game of ball: [returns] of the ball back to the player fill a
/// block of Happy (if it's rested [rest] since its last game and not full
/// of Happy); a tired or full bug still plays.
abstract final class BallGame {
  /// Returns a game.
  static const returns = 3;

  /// How long between games that count, while the jar is open.
  static const rest = Duration(seconds: 45);

  /// How far a throw goes, with no charge and charged full (it lands by a
  /// path node about that far from where it was, [spread] either way).
  static const near = 80.0, far = 280.0, spread = 20.0;

  /// How far a throw with [power] goes.
  static double reachOf(double power) =>
      near + (far - near) * power.clamp(0.0, 1.0);

  /// How far from where it lies a throw goes, at least: never a dribble,
  /// however quick the tap.
  static const least = near - spread;

  /// How far beside the node the bug stands on the ball lands, at least
  /// (further for a bug whose head reaches further forward:
  /// `TerrariumGame._besideOf`).
  static const beside = 12.0;

  /// The gap between its face and the ball, landed.
  static const besideGap = 1.0;

  /// How much further than that from the ball a bug's feet may be to head
  /// it.
  static const reachSlack = 10.0;

  /// How far from where it's headed it floats, at least and at most (or,
  /// with no path node that far, the nearest to it).
  static const floatNear = 60.0, floatFar = 150.0;

  /// How long a bug tries to get to it before giving up, at least; for a
  /// long walk, [chaseSlack] more than its walk takes at [chasePace] of its
  /// scamper.
  static const chaseFor = 8.0, chaseSlack = 4.0, chasePace = 0.6;

  /// A throw lands where the bug's walk there is at most [detour] times as
  /// long as the throw, plus [detourSlack] (so not over a wall the long
  /// way round), unless there's nowhere like that.
  static const detour = 1.5, detourSlack = 40.0;

  /// How much quicker than its walk a bug scampers after it.
  static const scamper = 2.2;
}
