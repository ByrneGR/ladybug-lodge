import 'dart:math' as math;
import 'dart:ui';

/// What a [BuildVisit] is doing.
enum BuildPhase {
  /// Walking in along its way, from over the planter's rim.
  arriving,

  /// At the thing, hammering away.
  building,

  /// Built: it hops for joy, the hammer held up.
  cheering,

  /// Walking back out the way it came.
  leaving,

  /// Gone.
  done,
}

/// The carpenter ant's visit to build a thing: it climbs in over the
/// planter's front rim and walks its [way] to the thing (fading in as it
/// comes over the rim, [fadeOver]), faces it ([site]) and hammers
/// ([raiseFor], [strikeFor], [restFor]) until it's told the thing's built
/// ([finish]); then it hops for joy ([cheerFor], [hopHeight]) and walks
/// back out the way it came, fading as it goes over the rim. With [still]
/// (Reduce Motion) it walks but doesn't swing its hammer or hop. In art
/// pixels and seconds; [frame] is the manifest frame it shows.
class BuildVisit {
  BuildVisit({
    required List<Offset> way,
    required this.site,
    required this.speed,
    bool there = false,
    this.still = false,
  }) : _way = way.isEmpty ? [site] : way {
    if (there) {
      _along = _length(_way);
      _phase = BuildPhase.building;
      _left = site.dx < _way.last.dx;
    } else {
      _left = _way.length > 1 && _way[1].dx < _way.first.dx;
    }
  }

  final List<Offset> _way;

  /// Where the thing it's building stands: it faces it.
  final Offset site;

  /// How fast it walks, art pixels a second.
  final double speed;

  /// Whether it's held still (Reduce Motion): no swinging or hopping.
  final bool still;

  /// How far along its way it fades in from (and out to), art pixels.
  static const fadeOver = 18.0;

  /// How far it walks a walk frame, art pixels: its legs keep pace.
  static const stride = 3.0;

  /// The hammer's swing: held up, the strike, then a beat at rest.
  static const raiseFor = 0.32;
  static const strikeFor = 0.14;
  static const restFor = 0.24;

  /// Its hop for joy once it's built: how long it beams and how high the
  /// hop at its start goes.
  static const cheerFor = 1.4;
  static const hopFor = 0.42;
  static const hopHeight = 6.0;

  BuildPhase get phase => _phase;
  BuildPhase _phase = BuildPhase.arriving;

  /// How far along its way it is, art pixels.
  double _along = 0;
  double _clock = 0;
  bool _left = false;

  /// How many times its hammer has come down.
  int get strikes => _strikes;
  int _strikes = 0;

  /// Whether it faces left.
  bool get left => _left;

  /// Where its feet are now.
  Offset get at => _pointAt(_along);

  /// How high it is off the ground (hopping for joy).
  double get lift {
    if (_phase != BuildPhase.cheering || still || _clock >= hopFor) return 0;
    return hopHeight * math.sin(math.pi * _clock / hopFor);
  }

  bool get done => _phase == BuildPhase.done;

  /// How much it shows, 0 to 1: fading in over the rim, and out.
  double get opacity {
    if (_phase == BuildPhase.done) return 0;
    return (_along / fadeOver).clamp(0.0, 1.0);
  }

  /// The frame it shows now (its manifest's).
  String get frame => switch (_phase) {
    BuildPhase.arriving || BuildPhase.leaving => 'walk${_walkFrame + 1}',
    BuildPhase.building => still ? 'rest' : _swing,
    BuildPhase.cheering => 'happy',
    BuildPhase.done => 'rest',
  };

  int get _walkFrame => (_along / stride).floor() % 4;

  String get _swing {
    final t = _clock % (raiseFor + strikeFor + restFor);
    if (t < raiseFor) return 'raise';
    if (t < raiseFor + strikeFor) return 'strike';
    return 'rest';
  }

  /// The thing's built: it cheers, then goes.
  void finish() {
    if (_phase == BuildPhase.done || _phase == BuildPhase.leaving) return;
    if (_phase == BuildPhase.cheering) return;
    // Built before it got there: it goes straight back.
    if (_phase == BuildPhase.arriving) {
      _phase = BuildPhase.leaving;
      return;
    }
    _phase = BuildPhase.cheering;
    _clock = 0;
  }

  void update(double dt) {
    switch (_phase) {
      case BuildPhase.arriving:
        _walk(dt, forward: true);
        if (_along >= _length(_way)) {
          _phase = BuildPhase.building;
          _clock = 0;
          _left = site.dx < at.dx;
        }
      case BuildPhase.building:
        final cycle = raiseFor + strikeFor + restFor;
        final before = _clock % cycle;
        _clock += dt;
        final now = _clock % cycle;
        final strike = raiseFor;
        if (!still &&
            ((before < strike && now >= strike) ||
                (now < before && now >= strike))) {
          _strikes++;
        }
      case BuildPhase.cheering:
        _clock += dt;
        if (_clock >= cheerFor) _phase = BuildPhase.leaving;
      case BuildPhase.leaving:
        _walk(dt, forward: false);
        if (_along <= 0) _phase = BuildPhase.done;
      case BuildPhase.done:
        break;
    }
  }

  void _walk(double dt, {required bool forward}) {
    final before = at;
    final total = _length(_way);
    _along = (_along + (forward ? speed : -speed) * dt).clamp(0.0, total);
    final dx = at.dx - before.dx;
    if (dx.abs() > 0.01) _left = dx < 0;
  }

  Offset _pointAt(double along) {
    var left = along;
    for (var i = 1; i < _way.length; i++) {
      final a = _way[i - 1], b = _way[i];
      final d = (b - a).distance;
      if (left <= d && d > 0) return Offset.lerp(a, b, left / d)!;
      left -= d;
    }
    return _way.last;
  }

  static double _length(List<Offset> way) {
    var total = 0.0;
    for (var i = 1; i < way.length; i++) {
      total += (way[i] - way[i - 1]).distance;
    }
    return total;
  }
}
