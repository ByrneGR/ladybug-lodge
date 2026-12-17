import 'dart:math' as math;
import 'dart:ui';

import 'cheer.dart';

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

  /// How long a shot hangs in the air: [shotBase], plus a second per
  /// [shotSpeed] art pixels it goes, plus [shotPowerTime] at full power,
  /// from [shotLeast] to [shotMost] in all. It's a lob: time for the bug to
  /// run under it.
  static const shotBase = 0.75, shotSpeed = 240.0, shotPowerTime = 0.45;
  static const shotLeast = 0.8, shotMost = 2.5;

  /// A shot's gravity: how high it arcs for how long it's up (a peak of an
  /// eighth of it times its time squared).
  static const shotGravity = 240.0;

  /// How high a shot of [time] seconds arcs.
  static double peakOf(double time) => shotGravity * time * time / 8;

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

  /// Where a [BallTouch] meets it: a volley [volleyLow] to [volleyHigh]
  /// up, just before it lands; a bounce kick [bounceLow] to [bounceHigh]
  /// up on the way down of a bounce (or, one lower than that, [bounceFrom]
  /// to [bounceTo] of the way through it); a kick on the roll [rollFrom] to [rollTo]
  /// of the way through its roll, still going.
  static const volleyLow = 2.0, volleyHigh = 7.0;
  static const bounceLow = 2.0, bounceHigh = 10.0;
  static const bounceFrom = 0.35, bounceTo = 0.85;
  static const rollFrom = 0.15, rollTo = 0.55;

  /// How much quicker or slower than planned a shot may run, so it meets
  /// the bug just as it gets there ([pace]).
  static const paceLeast = 0.7, paceMost = 1.25;

  /// The slowest it may run where it is now: a lob only a little slow, a
  /// bounce a bit more, a roll a good deal (rolling slowly looks natural).
  double get paceFloor => _mode != BallMode.shot || _leg == 0
      ? paceLeast
      : _leg <= _bounces.length
      ? 0.6
      : 0.35;

  /// Floating: how long it takes to rise to its spot, how long it hangs
  /// there glowing, and how long it then blinks before its magic goes
  /// out.
  static const holdFor = 1.0, blinkFor = 3.0;

  /// Hit by a bug, it flies [liftBase] plus a second per [liftSpeed] it
  /// goes, up in an arc [arcBase] plus [arcPer] of the way it goes over a
  /// straight line, slowing as it goes, till its magic catches it.
  static const liftBase = 1.6, liftSpeed = 300.0;
  static const arcBase = 30.0, arcPer = 0.25;

  /// How long a hit flies [distance] (art pixels).
  static double liftTimeFor(double distance) => liftBase + distance / liftSpeed;

  /// How long this hit flies before it can be caught.
  double get liftFor => _liftFor;
  double _liftFor = liftBase;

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

  /// Whether a finger can catch it now: lying still, or hit up by a bug,
  /// from just after it's hit ([catchFrom]), still flying or floating. Held,
  /// it stops where it is and charges.
  bool get catchable =>
      _mode == BallMode.lying ||
      (_mode == BallMode.floating && _t >= math.min(catchFrom, _liftFor));

  /// Whether it's still flying off from a bug's hit.
  bool get flying => _mode == BallMode.floating && _t < _liftFor;

  /// How soon after a bug hits it a finger can catch it.
  static const catchFrom = 0.25;

  /// Whether it's glowing with magic: on its way to a bug, or floating.
  bool get magic => _mode == BallMode.shot || _mode == BallMode.floating;

  /// Whether it's floating and blinking, its magic running out.
  bool get blinking =>
      !_charging && _mode == BallMode.floating && _t >= _liftFor + holdFor;

  /// The share of its magic left while it floats (1 till it blinks, 0 as
  /// it goes out); 1 otherwise.
  double get magicLeft => _mode != BallMode.floating
      ? 1
      : (1 - (_t - _liftFor - holdFor) / blinkFor).clamp(0.0, 1.0);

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
  double _arc = 0;
  double _blink = 0;

  // A shot's way along the moss, its speed in the air, its bounces' speeds
  // up and their gravity, how long it rolls, and which leg it's on (0 the
  // arc, then each bounce, then the roll).
  Offset _way = Offset.zero;
  double _speed = 0, _fall = gravity, _roll = 0;
  List<double> _bounces = const [];
  int _leg = 0;

  /// Where the shot meets the bug ([shoot]'s `touch`).
  BallTouch get touch => _touch;
  BallTouch _touch = BallTouch.rest;

  // When, in the shot's own seconds, it meets the bug (null: it doesn't).
  double? _contactAt;

  /// How fast the shot runs (1 as planned): the game eases it between
  /// [paceLeast] and [paceMost] so it meets the bug as it gets there.
  double pace = 1;

  /// Seconds of the shot (at [pace] 1) till it meets the bug, or null if
  /// it doesn't or has.
  double? get contactIn => switch (_contactAt) {
    final c? when _mode == BallMode.shot && _t < c => c - _t,
    _ => null,
  };

  /// How many times it's touched down on the moss (for its puffs of dust).
  int get touchdowns => _touchdowns;
  int _touchdowns = 0;

  /// How long a shot takes in all, from the throw to rolling to a stop.
  double get shotTime => _bouncesEnd + _roll;

  /// When its bounces are over and it starts to roll, in the shot's own
  /// seconds.
  double get _bouncesEnd =>
      _for + _bounces.fold(0.0, (t, v) => t + 2 * v / _fall);

  /// When it meets the bug, in the shot's own seconds (null if it doesn't).
  double? get contactTime => _contactAt;

  /// Shot to [to] with [power] (0 to 1): it arcs over (from where it is,
  /// however high), quicker and higher the harder it's thrown, comes down
  /// short, bounces on and rolls to a stop ([still], with Reduce Motion: it
  /// just lands).
  ///
  /// With [touch] [BallTouch.rest] it stops at [to]. Otherwise it's at [to]
  /// at the moment it meets the bug ([contactTime], when [update] says
  /// [BallEvent.contact]), still moving, and would go on past it: a
  /// [BallTouch.header] [contactHeight] up as it comes down; a
  /// [BallTouch.volley] just off the moss before it lands; a
  /// [BallTouch.bounce] mid-bounce; a [BallTouch.roll] rolling. [share]
  /// (0 to 1) picks just where within that, and [rollFor] how long it
  /// rolls, if not its usual. Returns false, changing nothing, if this
  /// throw can't meet it that way (a header it never gets high enough
  /// for, a bounce or roll with Reduce Motion).
  bool shoot(
    Offset to, {
    double power = 0.3,
    bool still = false,
    BallTouch touch = BallTouch.rest,
    double share = 0.5,
    double contactHeight = 0,
    double? rollFor,
  }) {
    final gap = (to - at).distance;
    final arcFor =
        (shotBase + gap / shotSpeed + shotPowerTime * power.clamp(0.0, 1.0))
            .clamp(shotLeast, shotMost);
    final peak = peakOf(arcFor);
    // Its bounces fall as its arc does, and start from how fast it comes
    // down.
    final fall = 8 * peak / (arcFor * arcFor);
    final down = (height + 4 * peak) / arcFor;
    final bounces = [
      if (!still)
        for (
          var v = down * firstBounce;
          v * v / (2 * fall) >= minHop;
          v *= bounceKeep
        )
          v,
    ];
    final roll = still ? 0.0 : rollFor ?? rollTime + rollPer * power;
    final share01 = share.clamp(0.0, 1.0);
    double? arcAt(double up) {
      final s = _descending(height, peak, up);
      return s == null ? null : s * arcFor;
    }

    final contact = switch (touch) {
      BallTouch.rest => null,
      BallTouch.header => arcAt(contactHeight),
      BallTouch.volley => arcAt(volleyLow + (volleyHigh - volleyLow) * share01),
      BallTouch.bounce when bounces.isNotEmpty => () {
        // The first bounce, or (the other half of [share]) the second.
        final i = share01 < 0.5 || bounces.length < 2 ? 0 : 1;
        var t = arcFor;
        for (var j = 0; j < i; j++) {
          t += 2 * bounces[j] / fall;
        }
        final f = (share01 * 2) % 1, v = bounces[i];
        // Low enough to kick, coming down.
        final up = bounceLow + (bounceHigh - bounceLow) * f;
        if (v * v > 2 * fall * up) {
          return t + (v + math.sqrt(v * v - 2 * fall * up)) / fall;
        }
        return t + (bounceFrom + (bounceTo - bounceFrom) * f) * 2 * v / fall;
      }(),
      BallTouch.roll when roll > 0 =>
        arcFor +
            bounces.fold(0.0, (t, v) => t + 2 * v / fall) +
            roll * (rollFrom + (rollTo - rollFrom) * share01),
      _ => null,
    };
    if (touch != BallTouch.rest && contact == null) return false;
    _from = at;
    _to = to;
    _fromHeight = height;
    _power = power;
    _charging = false;
    _charge = 0;
    _way = gap > 0 ? (to - at) / gap : Offset.zero;
    _for = arcFor;
    _peak = peak;
    _fall = fall;
    _bounces = bounces;
    _roll = roll;
    _touch = touch;
    _contactAt = contact;
    // Its speed along the moss, so that the arc, the bounces (each
    // keeping [grip] of it) and the roll bring it to [to] just as it meets
    // the bug (or, meeting none, to stop there).
    _speed = 1;
    final along = _shotAt(contact ?? shotTime).$1;
    _speed = along > 0 ? gap / along : 0;
    pace = 1;
    _leg = 0;
    _t = 0;
    _shift = 0;
    rise = 0;
    _mode = BallMode.shot;
    return true;
  }

  /// Where on its arc (0 to 1), coming down, a shot from [from] up with a
  /// peak of [peak] is [up] high; null if it never gets that high.
  static double? _descending(double from, double peak, double up) {
    // from (1 - s) + 4 peak s (1 - s) = up, the later root.
    final a = -4 * peak, b = 4 * peak - from, c = from - up;
    final disc = b * b - 4 * a * c;
    if (disc < 0 || peak <= 0) return null;
    final s = (-b - math.sqrt(disc)) / (2 * a);
    final top = b / (-2 * a);
    return s > top && s > 0 && s < 1 ? s : null;
  }

  /// Met the bug but not played (it wasn't there in time): it stops where
  /// it is, dropping if it's up.
  void stopHere() {
    _contactAt = null;
    _touch = BallTouch.rest;
    _to = at;
    rise = 0;
    pace = 1;
    _mode = height > 0 ? BallMode.dropping : BallMode.lying;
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

  /// Hit by a bug: it flies in an arc over [liftFor] to float [up] high
  /// over [over], then hangs there, then blinks.
  void lift(Offset over, {double up = floatHeight}) {
    _from = at;
    _to = over;
    _fromHeight = height;
    _floatHeight = up;
    final d = (over - at).distance;
    _liftFor = liftTimeFor(d);
    _arc = arcBase + arcPer * d;
    _contactAt = null;
    _touch = BallTouch.rest;
    pace = 1;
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
        var t = _t + dt * pace;
        // It stops just where it meets the bug, for the game to play.
        final meets = switch (_contactAt) {
          final c? => _t < c && t >= c,
          null => false,
        };
        if (meets) t = _contactAt!;
        _t = t;
        final (d, h, leg) = _shotAt(_t);
        final was = at;
        final done = leg > _bounces.length + 1;
        at = done ? _to : _from + _way * d;
        rolled += (at - was).distance;
        height = h;
        BallEvent? event;
        if (leg != _leg) {
          final from = _leg;
          _leg = leg;
          if (done) {
            height = 0;
            _mode = BallMode.lying;
            // Landing and stopping in one frame (a quick one, or no
            // bounces): it still landed.
            event = from == 0 ? BallEvent.landed : BallEvent.settled;
          } else {
            _touchdowns++;
            event = from == 0 ? BallEvent.landed : BallEvent.bounced;
          }
        }
        return meets ? BallEvent.contact : event;
      case BallMode.floating:
        _t += dt;
        if (_t < _liftFor) {
          // Off the bug fast, slowing as it flies (the air, then its magic
          // catching it), up in an arc and down onto where it floats.
          final u = _t / _liftFor;
          final e = 1 - math.pow(1 - u, 1.5).toDouble();
          at = Offset.lerp(_from, _to, e)!;
          height =
              _fromHeight +
              (_floatHeight - _fromHeight) * e +
              4 * _arc * e * (1 - e);
          _shift = 0;
          return null;
        }
        at = _to;
        final f = _t - _liftFor;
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

/// Where a thrown ball meets the bug playing with it ([Ball.shoot]).
enum BallTouch {
  /// It comes to rest, and the bug knocks it up from the moss.
  rest,

  /// Still high, coming down: the bug hops and heads it.
  header,

  /// Just off the moss before it lands: the bug kicks it out of the air.
  volley,

  /// Mid-bounce: the bug kicks it on the bounce.
  bounce,

  /// Rolling: the bug kicks it before it stops.
  roll,
}

/// What happened to a [Ball] in an [Ball.update].
enum BallEvent {
  /// A shot came down, bouncing on toward where it was going.
  landed,

  /// It bounced again, lower.
  bounced,

  /// A shot got to where it meets the bug ([Ball.touch]): the game has it
  /// played, or [Ball.stopHere]. Left alone, it carries on.
  contact,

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
  static const floatNear = 100.0, floatFar = 220.0;

  /// Kicked, it floats your way: toward the front of the jar, at least
  /// this share of the way it goes (the cosine off straight at you).
  static const kickAhead = 0.35;

  /// How long a bug tries to get to it before giving up, at least; for a
  /// long walk, [chaseSlack] more than its walk takes at [chasePace] of its
  /// scamper.
  static const chaseFor = 8.0, chaseSlack = 4.0, chasePace = 0.6;

  /// A throw lands where the bug's walk there is at most [detour] times as
  /// long as the throw, plus [detourSlack] (so not over a wall the long
  /// way round), unless there's nowhere like that.
  static const detour = 1.5, detourSlack = 40.0;

  /// How much quicker than its walk a bug scampers after it, at least,
  /// and at most, sprinting to meet a throw in time.
  static const scamper = 2.2, sprintMost = 5.0;

  /// How fast a bug may sprint to meet a throw with [touch]: racing under a
  /// high ball to head it, quickest of all.
  static double sprintFor(BallTouch touch) =>
      touch == BallTouch.header ? headerSprint : sprintMost;

  static const headerSprint = 6.5;

  /// How a bug meets a throw ([BallTouch]), at random, weighted: mostly
  /// it lands and the bug runs to it and kicks it on the bounce or the
  /// roll; the harder it's thrown, the higher it comes and the likelier a
  /// header. Only those it can
  /// get to in time are picked from.
  static double touchWeight(BallTouch touch, double power) {
    final p = power.clamp(0.0, 1.0);
    return switch (touch) {
      BallTouch.header => 0.05 + 1.2 * p * p,
      BallTouch.volley => 0.15,
      BallTouch.bounce => 0.7 - 0.1 * p,
      BallTouch.roll => 0.9 - 0.3 * p,
      BallTouch.rest => 0,
    };
  }

  /// How long before the ball meets it a bug springs ([Cheer]): a header
  /// at the top of its hop, a kick [kickShare] of the way up a hop
  /// [kickHop] high.
  static double leadOf(BallTouch touch) => switch (touch) {
    BallTouch.header => Cheer.crouchTime + Cheer.hopTime / 2,
    BallTouch.rest => 0,
    _ => Cheer.crouchTime + Cheer.hopTime * kickShare,
  };

  static const kickShare = 0.3, kickHop = 2.5;

  /// Planning a throw: a beat for a bug to settle once there, and the
  /// longest a ball rolls to wait for a far one.
  static const settleFor = 0.15, longestRoll = 5.0;

  /// How much longer than the bug's walk a slow roll's planned to last
  /// before it meets it, to be sure.
  static const rollMargin = 0.4;

  /// How slow a throw that meets a bug with [touch] is planned to run at
  /// worst ([Ball.pace], [Ball.paceFloor]), giving it a little longer to
  /// get there.
  static double planSlack(BallTouch touch) => switch (touch) {
    BallTouch.header || BallTouch.volley => 0.75,
    BallTouch.bounce => 0.7,
    _ => 0.7,
  };

  /// How quickly a throw's [Ball.pace] eases to meet the bug, and how far
  /// off its spot the bug may be and still play it.
  static const paceEase = 3.0, standSlack = 6.0;
}
