import 'dart:math' as math;
import 'dart:ui';

/// What a [MoveIn] is doing.
enum MovePhase {
  /// Running up the floor beside the planter from off-screen below, the
  /// thing held up overhead between them, their backs to us.
  runIn,

  /// Springing up from the floor onto the rim, thing and all.
  hop,

  /// Turning to carry it between them across the moss.
  turn,

  /// Carrying it like a couch along the paths to its plot.
  carry,

  /// Setting it down.
  setDown,

  /// A quick cheer beside it.
  cheer,

  /// Scampering back off: Chip first, Randy on his heels, getting going
  /// along the moss, a running hop down off the rim, then dashing off down
  /// the screen toward us, off-screen.
  scamper,

  /// Gone.
  gone,
}

/// Where a mover is and what it shows: its feet on the ground, how high
/// over them it's drawn, its frame (its manifest's), which way it faces
/// and the row it sorts by.
typedef MoverPose = ({
  Offset at,
  double lift,
  String frame,
  bool left,
  double sortY,
});

/// Where the thing they carry is: its foot on the ground under it, how
/// high it's held over that, and the row it sorts by.
typedef LoadPose = ({Offset at, double lift, double sortY});

/// The carpenter ants moving a light thing in (the boombox: a thing whose
/// manifest says `delivered`), like movers, after v1's: no building, just
/// the two of them carrying it in together, slowly, as movers do with
/// something heavy (it sags on their hands each step, [heft]; they heave
/// it up onto the rim), setting it down and scampering off quickly, the
/// contrast the joke. Randy (ant 0) and Chip (ant 1) run up the floor
/// beside the planter's nearer side from off-screen below ([offRow]) with
/// it held up overhead between them, their backs to us (`climb1` and
/// `climb2`, as they carry the ladder: Randy a step up the screen, Chip
/// nearer, [behind] rows apart, so it's level on their hands), spring up
/// onto the rim together ([hopTime], [hopHeight]: Chip from [floor] to
/// [rim]), turn ([turnTime]) and carry it between them along [way] like a
/// couch, [gap] apart, its foot [lugLift] off the moss: Randy in front
/// walking backward, facing it, Chip behind pushing on (`lug1` to `lug4`),
/// to its plot ([way]'s end, where its foot goes). There they set it down
/// ([setDownTime], `lugdown`), cheer a moment ([cheerTime], `happy`, a
/// hop) and scamper back off the way they came, after v1's movers: Chip,
/// nearer the way out, turns and goes first and Randy (already facing it)
/// a beat after ([followAfter]), each getting going over [getGoing] up to
/// [scamperPace], bouncing a little each step ([scurryHop]), out of step
/// with each other; at the rim a running hop down to the floor
/// ([hopDownTime], falling as it goes: [hopDownRise] up first), keeping
/// their pace, then dashing off down the screen toward us, arms pumping
/// (`dash1`, `dash2`), off-screen. In art pixels and seconds; the points
/// are given beside the side they come in by ([fromLeft]).
class MoveIn {
  MoveIn({
    required List<Offset> way,
    required this.floor,
    required this.rim,
    required this.offRow,
    required this.fromLeft,
    this.gap = 78,
    this.runPace = 84,
    this.carryPace = 48,
    this.scamperPace = 150,
    this.dashPace = 200,
    this.strides = const [4.5, 5.5],
  }) : _way = _extend(way.isEmpty ? [rim] : way, gap / 2);

  /// The load's path on the moss, from where Chip lands on the rim to
  /// where its foot is set down, extended past that by half the [gap], so
  /// the one in front has somewhere to stand.
  final List<Offset> _way;

  /// Chip's feet at the planter's corner on the floor, where they spring
  /// from, and where he lands on the rim.
  final Offset floor;
  final Offset rim;

  /// The row they run in from and off to: off the screen's bottom.
  final double offRow;

  /// Whether they come in beside the planter's left side.
  final bool fromLeft;

  /// How far apart their feet are carrying it across the moss, art pixels.
  final double gap;

  /// How fast they trudge in on the floor and carry it across the moss
  /// (slowly: it's heavy) and scamper off, art pixels a second.
  final double runPace;
  final double carryPace;
  final double scamperPace;

  /// How fast they dash off down the floor, out in the open, picking up
  /// from [scamperPace] as they land, art pixels a second.
  final double dashPace;

  /// How far each goes a walk frame, art pixels (its manifest's
  /// `stride`).
  final List<double> strides;

  /// How much longer their strides are scampering off: at [scamperPace]
  /// their legs keep to about two dozen frames a second, as v1's movers'
  /// did, rather than blurring.
  static const scamperStride = 1.4;

  /// How far up the screen Randy runs from Chip on the floor, rows: Chip,
  /// taller, holds it as high on screen from a step nearer.
  static const behind = 16.0;

  /// How high over Randy's feet it's held overhead (his hands, from
  /// behind), and over the moss carried like a couch (both their hands,
  /// out in front of them).
  static const overhead = 46.0;
  static const lugLift = 22.0;

  /// How far it sags on their hands as each foot lands, coming in: it's
  /// heavy.
  static const heft = 2.0;

  /// How far up the screen they trudge in a step on the floor, rows (a
  /// `climb` frame each).
  static const runStep = 9.0;

  /// The hop onto the rim, a heave with the weight on them: a long
  /// crouch to gather themselves, the spring, how high its arc goes over
  /// the straight line (not far), and the landing, the load sagging
  /// [landSag] on their hands and coming back up.
  static const crouchTime = 0.4;
  static const hopTime = 0.55;
  static const hopHeight = 9.0;
  static const landTime = 0.3;
  static const landSag = 5.0;

  static const turnTime = 0.35;
  static const setDownTime = 0.55;

  /// The cheer: Randy hops for joy at once, Chip wipes his brow (`phew`,
  /// for [phewShare] of it) and then hops.
  static const cheerTime = 1.0;
  static const phewShare = 0.45;
  static const cheerHop = 5.0;

  /// Scampering off: how long Randy waits after Chip sets off, how long
  /// each takes to get up to [scamperPace], and how high each step bounces.
  static const followAfter = 0.15;
  static const getGoing = 0.3;
  static const scurryHop = 3.0;

  /// The running hop down off the rim, going: how long it takes and how
  /// far up it springs before it falls.
  static const hopDownTime = 0.42;
  static const hopDownRise = 4.0;

  /// How far out from the floor's corner they run off, art pixels.
  static const offOut = 40.0;

  double _clock = 0;

  /// Whether it's held still (Reduce Motion): no hops.
  bool still = false;

  /// Where Randy stands on the floor, beside Chip.
  Offset get _randyFloor => floor.translate(0, -behind);
  Offset get _randyRim => rim.translate(_in * 3, -behind);

  /// +1 in toward the planter from the side they come by, -1 out.
  double get _in => fromLeft ? 1 : -1;

  double get _runTime => (offRow - floor.dy) / runPace;
  double get _hopAll => crouchTime + hopTime + landTime;
  double get _start => gap / 2;
  double get _end => _length - gap / 2;
  double get _length => _lengthOf(_way);
  double get _carryTime => math.max(0, _end - _start) / carryPace;

  /// When each phase starts, seconds in.
  double get _hopAt => _runTime;
  double get _turnAt => _hopAt + _hopAll;
  double get _carryAt => _turnAt + turnTime;
  double get _setDownAt => _carryAt + _carryTime;
  double get _cheerAt => _setDownAt + setDownTime;
  double get _scamperAt => _cheerAt + cheerTime;

  /// How long it takes from the start till it's set down: the thing's
  /// there from then.
  double get deliveredIn => _cheerAt;

  /// When ant [i] sets off, after the cheer: Chip first.
  double _setOffOf(int i) => i == 0 ? followAfter : 0;

  /// How long ant [i] takes to get back along the moss to the rim.
  double _backTime(int i) => _timeFor(_alongOf(i, _end));

  /// How long ant [i] takes to scamper off from the cheer's end.
  double _scamperTime(int i) =>
      _setOffOf(i) +
      _backTime(i) +
      hopDownTime +
      _dashTimeFor((_offOf(i) - _downOf(i)).distance);

  /// How far a dasher gets [t] seconds after landing on the floor, picking
  /// up from [scamperPace] to [dashPace] over [getGoing].
  double _dashOf(double t) {
    final a = still ? 0.0 : getGoing;
    final (v0, v1) = (scamperPace, dashPace);
    if (t <= 0) return 0;
    if (t < a) return v0 * t + (v1 - v0) * t * t / (2 * a);
    return v0 * a + (v1 - v0) * a / 2 + v1 * (t - a);
  }

  /// How long a dasher takes to go [d] from landing: [_dashOf]'s inverse.
  double _dashTimeFor(double d) {
    final a = still ? 0.0 : getGoing;
    final (v0, v1) = (scamperPace, dashPace);
    final ramp = v0 * a + (v1 - v0) * a / 2;
    if (d <= 0) return 0;
    if (d >= ramp) return a + (d - ramp) / v1;
    final k = (v1 - v0) / (2 * a);
    return (-v0 + math.sqrt(v0 * v0 + 4 * k * d)) / (2 * k);
  }

  /// How far a scamperer gets [t] seconds after setting off, getting going
  /// over [getGoing] then at [scamperPace].
  double _runOf(double t) {
    final a = still ? 0.0 : getGoing;
    if (t <= 0) return 0;
    if (t < a) return scamperPace * t * t / (2 * a);
    return scamperPace * (t - a / 2);
  }

  /// How long a scamperer takes to go [d] from setting off: [_runOf]'s
  /// inverse.
  double _timeFor(double d) {
    final a = still ? 0.0 : getGoing;
    if (d <= 0) return 0;
    if (d < scamperPace * a / 2) return math.sqrt(2 * a * d / scamperPace);
    return d / scamperPace + a / 2;
  }

  /// Where ant [i] lands on the floor hopping down, and where it runs off
  /// to from there.
  Offset _downOf(int i) => i == 0 ? _randyFloor : floor;
  Offset _offOf(int i) => Offset(_downOf(i).dx - _in * offOut, offRow);

  MovePhase get phase {
    final t = _clock;
    if (t < _hopAt) return MovePhase.runIn;
    if (t < _turnAt) return MovePhase.hop;
    if (t < _carryAt) return MovePhase.turn;
    if (t < _setDownAt) return MovePhase.carry;
    if (t < _cheerAt) return MovePhase.setDown;
    if (t < _scamperAt) return MovePhase.cheer;
    if (t < _scamperAt + math.max(_scamperTime(0), _scamperTime(1))) {
      return MovePhase.scamper;
    }
    return MovePhase.gone;
  }

  bool get gone => phase == MovePhase.gone;

  /// Whether it's set down: the thing stands on its plot.
  bool get delivered => _clock >= _cheerAt;

  void update(double dt) => _clock += dt;

  /// Where along the way ant [i]'s feet are when the load's are [s]:
  /// Randy ahead, Chip behind.
  double _alongOf(int i, double s) => i == 0 ? s + gap / 2 : s - gap / 2;

  /// The load's place along the way now, carrying.
  double get _s {
    final t = (_clock - _carryAt).clamp(0.0, _carryTime);
    return _start + t * carryPace;
  }

  /// Where the formation is in the hop: 0 on the floor, 1 on the rim, and
  /// how high off the straight line between.
  ({double k, double arc}) get _hop {
    final t = _clock - _hopAt;
    if (t < crouchTime) return (k: 0, arc: 0);
    final h = ((t - crouchTime) / hopTime).clamp(0.0, 1.0);
    final k = h * h * (3 - 2 * h);
    return (k: k, arc: still ? 0 : hopHeight * math.sin(math.pi * h));
  }

  /// Where ant [i] is on the floor running in, [behind] the other.
  Offset _runAt(int i) {
    final row = offRow + (floor.dy - offRow) * (_clock / _runTime).clamp(0, 1);
    return Offset(floor.dx, row - (i == 0 ? behind : 0));
  }

  /// The thing now, while it's carried; null once it's set down.
  LoadPose? get load {
    switch (phase) {
      case MovePhase.runIn:
        final r = _runAt(0);
        return (
          at: r,
          lift: overhead - _sagAt(r.dy, runStep),
          sortY: r.dy + 0.5,
        );
      case MovePhase.hop:
        final (:k, :arc) = _hop;
        final r = Offset.lerp(_randyFloor, _randyRim, k)!;
        return (
          at: r,
          lift: overhead + arc - _landSag,
          sortY: _randyFloor.dy + 0.5,
        );
      case MovePhase.turn:
        final k = _ease((_clock - _turnAt) / turnTime);
        final start =
            (_pointAt(_alongOf(0, _start)) + _pointAt(_alongOf(1, _start))) / 2;
        final at = Offset.lerp(_randyRim, start, k)!;
        return (
          at: at,
          lift: overhead + (lugLift - overhead) * k,
          sortY: math.min(at.dy, rim.dy) - 0.5,
        );
      case MovePhase.carry:
        final s = _s;
        // Between their hands, round corners too, easing onto the path's
        // point as it nears its plot, so it's set down right on it.
        final mid = (_pointAt(_alongOf(0, s)) + _pointAt(_alongOf(1, s))) / 2;
        final k = _ease(1 - (_end - s) / gap);
        final at = Offset.lerp(mid, _pointAt(s), k)!;
        return (
          at: at,
          lift: lugLift - _sagAt(_alongOf(1, s), 2 * strides.last),
          sortY: _rowsAt(s) - 0.5,
        );
      case MovePhase.setDown:
        final k = _ease((_clock - _setDownAt) / setDownTime);
        return (
          at: _pointAt(_end),
          lift: lugLift * (1 - k),
          sortY: _rowsAt(_end) - 0.5,
        );
      default:
        return null;
    }
  }

  /// How far the load sags on their hands [along] a gait whose feet land
  /// every [step]: most as a foot lands, none mid-stride. None held
  /// still.
  double _sagAt(double along, double step) =>
      still ? 0 : heft * (1 - math.sin(math.pi * along / step).abs());

  /// How far the load sags as they land on the rim, and comes back up.
  double get _landSag {
    final t = _clock - _hopAt - crouchTime - hopTime;
    if (still || t <= 0 || t >= landTime) return 0;
    return landSag * math.sin(math.pi * t / landTime);
  }

  /// The lower (nearer) of the rows the two stand on with the load at
  /// [s], less the higher: it sorts behind them both, so their hands hold
  /// its bottom.
  double _rowsAt(double s) =>
      math.min(_pointAt(_alongOf(0, s)).dy, _pointAt(_alongOf(1, s)).dy);

  /// Which way they carry it with the load at [s]: the way its stretch
  /// goes across, or the last one that went plainly across before it (in
  /// toward the planter if none).
  bool _goingLeft(double s) {
    var left = s;
    var index = 0;
    for (var i = 1; i < _way.length; i++) {
      final d = (_way[i] - _way[i - 1]).distance;
      index = i - 1;
      if (left <= d) break;
      left -= d;
    }
    for (var i = index; i >= 0; i--) {
      final step = _way[i + 1] - _way[i];
      if (step.dx.abs() > 0.35 * step.dy.abs() && step.dx.abs() > 0.01) {
        return step.dx < 0;
      }
    }
    return !fromLeft;
  }

  /// Ant [i] now.
  MoverPose pose(int i) {
    final randy = i == 0;
    final stride = strides[i.clamp(0, strides.length - 1)];
    switch (phase) {
      case MovePhase.runIn:
        final at = _runAt(i);
        return (
          at: at,
          lift: 0,
          frame: 'climb${(at.dy / runStep).floor() % 2 + 1}',
          left: false,
          sortY: at.dy,
        );
      case MovePhase.hop:
        final (:k, :arc) = _hop;
        final from = randy ? _randyFloor : floor;
        final to = randy ? _randyRim : rim;
        return (
          at: Offset.lerp(from, to, k)!,
          lift: arc,
          frame: 'climb1',
          left: false,
          sortY: from.dy,
        );
      case MovePhase.turn:
        final k = _ease((_clock - _turnAt) / turnTime);
        final from = randy ? _randyRim : rim;
        final at = Offset.lerp(from, _pointAt(_alongOf(i, _start)), k)!;
        final going = _goingLeft(_start);
        return (
          at: at,
          lift: 0,
          frame: k < 0.5 ? 'climb1' : 'lug1',
          left: randy ? !going : going,
          sortY: at.dy,
        );
      case MovePhase.carry:
        final s = _s;
        final along = _alongOf(i, s);
        final going = _goingLeft(s);
        final step = (along / stride).floor() % 4;
        return (
          at: _pointAt(along),
          lift: 0,
          // Randy walks backward: his steps run the other way.
          frame: 'lug${(randy ? 3 - step : step) + 1}',
          left: randy ? !going : going,
          sortY: _pointAt(along).dy,
        );
      case MovePhase.setDown:
        final k = (_clock - _setDownAt) / setDownTime;
        final at = _pointAt(_alongOf(i, _end));
        final going = _goingLeft(_end);
        return (
          at: at,
          lift: 0,
          frame: k < 0.35 ? 'lug1' : 'lugdown',
          left: randy ? !going : going,
          sortY: at.dy,
        );
      case MovePhase.cheer:
        final t = (_clock - _cheerAt) / cheerTime;
        final at = _pointAt(_alongOf(i, _end));
        final going = _goingLeft(_end);
        // Randy at once; Chip wipes his brow first, then hops.
        final phew = !randy && t < phewShare;
        final h = ((t - (randy ? 0 : phewShare)) * 2).clamp(0.0, 1.0);
        return (
          at: at,
          lift: still ? 0 : cheerHop * math.sin(math.pi * h),
          frame: phew ? 'phew' : 'happy',
          left: randy ? !going : going,
          sortY: at.dy,
        );
      case MovePhase.scamper:
      case MovePhase.gone:
        return _scamper(i, stride * scamperStride);
    }
  }

  /// Ant [i] scampering off: waiting its turn (Randy), getting going
  /// back along the moss to the rim, a running hop down to the floor,
  /// then dashing off down the screen and out.
  MoverPose _scamper(int i, double stride) {
    var t = _clock - _scamperAt - _setOffOf(i);
    final from = _alongOf(i, _end);
    if (t < 0) {
      // Randy, waiting for Chip to get out of his way, faces the way out.
      final at = _pointAt(from);
      return (
        at: at,
        lift: 0,
        frame: 'happy',
        left: i == 0 ? !_goingLeft(_end) : _goingLeft(_end),
        sortY: at.dy,
      );
    }
    final back = _backTime(i);
    if (t < back) {
      final run = _runOf(t);
      final along = from - run;
      final at = _pointAt(along);
      final ahead = _pointAt(math.max(0, along - 4));
      final left = (ahead.dx - at.dx).abs() > 0.01
          ? ahead.dx < at.dx
          : fromLeft;
      return (
        at: at,
        lift: _bounce(run, stride),
        frame: 'walk${(run / stride).floor() % 4 + 1}',
        left: left,
        sortY: at.dy,
      );
    }
    t -= back;
    final start = _pointAt(0);
    final down = _downOf(i);
    if (t < hopDownTime) {
      // Its feet go on at an even pace; it springs up a little and falls
      // to the floor, quicker and quicker, as off a step.
      final h = t / hopDownTime;
      final drop = down.dy - start.dy;
      return (
        at: Offset.lerp(start, down, h)!,
        lift: still ? 0 : (drop + 4 * hopDownRise) * h * (1 - h),
        frame: h < 0.5 ? 'walk2' : 'walk4',
        left: fromLeft,
        sortY: down.dy,
      );
    }
    t -= hopDownTime;
    final off = _offOf(i);
    final run = (off - down).distance;
    final d = math.min(run, _dashOf(t));
    final at = Offset.lerp(down, off, run > 0 ? d / run : 1)!;
    return (
      at: at,
      lift: d < run ? _bounce(d, stride) : 0,
      // Toward us, a step a frame, arms pumping.
      frame: 'dash${(d / (2 * stride)).floor() % 2 + 1}',
      left: fromLeft,
      sortY: at.dy,
    );
  }

  /// How high a scamperer bounces [run] along: up each step, down as its
  /// foot lands (a step is two walk frames).
  double _bounce(double run, double stride) =>
      still ? 0 : scurryHop * math.sin(math.pi * run / (2 * stride)).abs();

  static double _ease(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  Offset _pointAt(double along) {
    var left = along.clamp(0.0, _length);
    for (var i = 1; i < _way.length; i++) {
      final a = _way[i - 1], b = _way[i];
      final d = (b - a).distance;
      if (left <= d && d > 0) return Offset.lerp(a, b, left / d)!;
      left -= d;
    }
    return _way.last;
  }

  static double _lengthOf(List<Offset> way) {
    var total = 0.0;
    for (var i = 1; i < way.length; i++) {
      total += (way[i] - way[i - 1]).distance;
    }
    return total;
  }

  /// [way] with a stretch past its end, [by] long, the way its last
  /// stretch goes.
  static List<Offset> _extend(List<Offset> way, double by) {
    if (way.length < 2) return [...way, way.last.translate(by, 0)];
    final a = way[way.length - 2], b = way.last;
    final d = (b - a).distance;
    final dir = d > 0 ? (b - a) / d : const Offset(1, 0);
    return [...way, b + dir * by];
  }
}
