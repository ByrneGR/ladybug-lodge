import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../../world/cat_visits.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// The cat's body frames, in the sheet's order (`art/source/draw_cat.py`).
enum CatPose {
  /// Asleep.
  rest,

  /// Asleep, its back risen a pixel on a breath in.
  breathe,

  /// Asleep, its right ear flicked back.
  ear,

  /// Its head lifted a pixel, eyes open.
  peek,

  /// Its head lifted, eyes half shut: a slow blink.
  blink,
}

/// What the room's cat is doing: the rules, no drawing.
///
/// It sleeps. It breathes in and out every [breathEvery] seconds, its back
/// up for the middle of each breath ([breathFrom] to [breathTo]); its tail
/// sways slowly ([swayEvery], at most [swayMost] pixels at the tip); now and
/// then its tail tip flicks ([flickEvery], for [flickFor]) and its ear
/// twitches twice ([earEvery], [twitches]); and once in a long while
/// ([peekEvery]) it lifts its head, looks at you, slow-blinks and settles
/// back ([peek]). Each at its own random pace. [still] (Reduce Motion)
/// holds it asleep, its tail hanging straight.
class CatNap {
  CatNap({math.Random? random}) : _random = random ?? math.Random() {
    _flickAt = _between(flickEvery);
    _earAt = _between(earEvery);
    _peekAt = _between(peekEvery);
  }

  final math.Random _random;

  static const breathEvery = 4.2;
  static const breathFrom = 0.3;
  static const breathTo = 0.7;

  static const swayEvery = 7.5;
  static const swayMost = 1.6;

  static const flickEvery = (7.0, 16.0);
  static const flickFor = 0.45;

  static const earEvery = (9.0, 22.0);

  /// When its ear is back, in seconds from the twitch's start.
  static const twitches = [(0.0, 0.16), (0.32, 0.48)];

  static const peekEvery = (60.0, 150.0);

  /// A peek: each pose until a time, in seconds from its start.
  static const peek = [
    (0.35, CatPose.blink),
    (2.4, CatPose.peek),
    (3.0, CatPose.blink),
    (3.5, CatPose.peek),
    (4.2, CatPose.blink),
  ];

  /// The tail's frames: [tailSways] sways, from furthest left to furthest
  /// right, then a flick.
  static const tailSways = 5;
  static const tailFlick = tailSways;

  /// Seconds since it was made.
  double time = 0;

  /// Holds it still (Reduce Motion).
  bool still = false;

  late double _flickAt;
  late double _earAt;
  late double _peekAt;
  double _flicked = double.negativeInfinity;
  double _twitched = double.negativeInfinity;
  double _peeked = double.negativeInfinity;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  void update(double dt) {
    time += dt;
    if (still) return;
    if (time >= _flickAt) flickNow();
    if (time >= _earAt) twitchNow();
    if (time >= _peekAt) peekNow();
  }

  /// Its tail tip flicks now.
  void flickNow() {
    _flicked = time;
    _flickAt = time + _between(flickEvery);
  }

  /// Its ear twitches now.
  void twitchNow() {
    _twitched = time;
    _earAt = time + _between(earEvery);
  }

  /// It lifts its head and slow-blinks now.
  void peekNow() {
    _peeked = time;
    _peekAt = time + _between(peekEvery);
  }

  /// Whether it's peeking (its head up).
  bool get peeking => !still && time - _peeked < peek.last.$1;

  CatPose get pose {
    if (still) return CatPose.rest;
    if (peeking) {
      final into = time - _peeked;
      for (final (until, pose) in peek) {
        if (into < until) return pose;
      }
    }
    final ear = time - _twitched;
    if (twitches.any((t) => ear >= t.$1 && ear < t.$2)) return CatPose.ear;
    final breath = (time % breathEvery) / breathEvery;
    return breath >= breathFrom && breath < breathTo
        ? CatPose.breathe
        : CatPose.rest;
  }

  /// The tail's frame: a sway (0 to [tailSways] - 1, the middle hanging
  /// straight) or [tailFlick].
  int get tail {
    const middle = tailSways ~/ 2;
    if (still) return middle;
    if (time - _flicked < flickFor) return tailFlick;
    final sway = swayMost * math.sin(2 * math.pi * time / swayEvery);
    return (middle + sway.round()).clamp(0, tailSways - 1);
  }
}

/// The cat's frames on its feet, facing right, in the sheet's order
/// (`art/source/draw_cat_moves.py`): sixteen of walking, then these.
enum CatMove {
  walk0,
  walk1,
  walk2,
  walk3,
  walk4,
  walk5,
  walk6,
  walk7,
  walk8,
  walk9,
  walk10,
  walk11,
  walk12,
  walk13,
  walk14,
  walk15,
  stand,
  standBlink,

  /// Low on all fours: gathering to jump, landing, lying down.
  crouch,
  crouchBlink,

  /// In the air: reaching up, then coming down.
  leap,
  fall,

  /// A long stretch, its front down and eyes shut.
  stretch,

  /// Standing, its tail swished over.
  swish,
  sit,

  /// Sat washing its face, a paw to its mouth, then its cheek.
  wash,
  washCheek,

  /// From standing down to the crouch.
  lower1,
  lower2,
  lower3,

  /// From the crouch to curled up, its tail swinging down over the edge.
  curl1,
  curl2,
  curl3,
  curl4,
  curl5,

  /// Curled up as it sleeps, its head still lifted.
  curled,
}

/// One thing the cat does on its way in or out: stands in a pose, walks
/// or jumps, for [length] seconds.
sealed class CatBeat {
  const CatBeat(this.length);

  final double length;
}

/// Holds [move] at [x].
class CatHold extends CatBeat {
  const CatHold(this.move, this.x, super.length);

  final CatMove move;
  final double x;
}

/// Walks from [from] to [to].
class CatWalk extends CatBeat {
  CatWalk(this.from, this.to) : super((to - from) / CatVisit.speed);

  final double from;
  final double to;
}

/// Jumps from out of sight past the left of the screen to [at] ([arriving]),
/// or from [at] out past its right.
class CatJump extends CatBeat {
  const CatJump(this.at, {required this.arriving}) : super(CatVisit.jumpFor);

  final double at;
  final bool arriving;
}

/// Curled up where it sleeps, in [pose], or napping as [CatNap] has it.
class CatCurl extends CatBeat {
  const CatCurl(super.length, [this.pose]);

  final CatPose? pose;
}

/// One visit of the cat's: it jumps up onto the left of
/// the window frame from out of sight, walks along to its spot (now
/// and then stopping at either end to look about, wash or stretch), curls up and sleeps
/// [napFor], then gets up, stretches, and jumps down and off to the right.
///
/// What it does on the way is picked by when it [arrivedAt], so the cat is
/// where it should be whenever the jar opens, with only that saved
/// ([CatVisits], which says when it comes).
class CatVisit {
  CatVisit(this.arrivedAt)
    : coming = _arrival(math.Random(arrivedAt.millisecondsSinceEpoch)),
      going = _leaving();

  /// When it jumped up; its times are in seconds from here.
  final DateTime arrivedAt;

  /// How long it sleeps, seconds: an hour.
  static const napFor = 3600.0;

  /// How fast it walks, pixels a second, and how far it goes on with each
  /// frame (`draw_cat_moves.py`'s `STEP`: its planted feet don't slide).
  static const speed = 22.0;
  static const step = 1.0;
  static const walkFrames = 16;

  /// The frames from standing down to the crouch and from the crouch to
  /// curled up, and how long it's in each, seconds.
  static const lowering = [CatMove.lower1, CatMove.lower2, CatMove.lower3];
  static const curling = [
    CatMove.curl1,
    CatMove.curl2,
    CatMove.curl3,
    CatMove.curl4,
    CatMove.curl5,
  ];
  static const lowerEach = 0.08;
  static const curlEach = 0.13;

  /// Seconds a jump takes.
  static const jumpFor = 0.9;

  /// Where its cell's left is as it lands, as it sleeps (so its head lies
  /// down where it was), and as it jumps off.
  static const landX = 28.0;
  static const bedX = 237.0;
  static const edgeX = 250.0;

  /// How likely it is to stop and do something at each end of its walk in,
  /// and how far past where it landed the first may be.
  static const stopChance = 0.6;
  static const stopWithin = 14;

  /// What it does on the way to its nap, and after it.
  final List<CatBeat> coming;
  final List<CatBeat> going;

  static double lengthOf(List<CatBeat> beats) =>
      beats.fold(0, (sum, b) => sum + b.length);

  /// When its nap starts and ends, and when it's gone.
  late final double asleepAt = lengthOf(coming);
  late final double wakesAt = asleepAt + napFor;
  late final double goneAt = wakesAt + lengthOf(going);

  /// Seconds into the visit [at] is.
  double secondsAt(DateTime at) =>
      at.difference(arrivedAt).inMicroseconds / Duration.microsecondsPerSecond;

  static List<CatBeat> _arrival(math.Random random) {
    final beats = <CatBeat>[
      const CatJump(landX, arriving: true),
      const CatHold(CatMove.crouch, landX, 0.3),
      ..._rise(landX),
      ..._look(landX),
    ];
    // Now and then it does something before it sets off, and something else
    // before it lies down: at the frame's ends, as a phone's camera island
    // covers the middle of its way.
    final things = [_wash, _stretch, _look]..shuffle(random);
    var x = landX;
    if (random.nextDouble() < stopChance) {
      final to = landX + random.nextInt(stopWithin + 1);
      beats
        ..add(CatWalk(x, to))
        ..addAll(things[0](to));
      x = to;
    }
    beats.add(CatWalk(x, bedX));
    if (random.nextDouble() < stopChance) beats.addAll(things[1](bedX));
    return beats..addAll([
      const CatHold(CatMove.stand, bedX, 0.7),
      for (final m in lowering) CatHold(m, bedX, lowerEach),
      const CatHold(CatMove.crouch, bedX, 0.5),
      const CatHold(CatMove.crouchBlink, bedX, 0.3),
      const CatHold(CatMove.crouch, bedX, 0.2),
      for (final m in curling) CatHold(m, bedX, curlEach),
      const CatHold(CatMove.curled, bedX, curlEach),
      const CatCurl(1.2, CatPose.peek),
      const CatCurl(0.6, CatPose.blink),
    ]);
  }

  static List<CatBeat> _leaving() => [
    const CatCurl(0.7, CatPose.blink),
    const CatCurl(1.6, CatPose.peek),
    const CatCurl(0.4, CatPose.blink),
    const CatCurl(0.8, CatPose.peek),
    const CatHold(CatMove.curled, bedX, curlEach),
    for (final m in curling.reversed) CatHold(m, bedX, curlEach),
    const CatHold(CatMove.crouch, bedX, 0.3),
    ..._rise(bedX),
    const CatHold(CatMove.stand, bedX, 0.5),
    ..._stretch(bedX),
    ..._look(bedX),
    CatWalk(bedX, edgeX),
    const CatHold(CatMove.stand, edgeX, 0.5),
    ..._lower(edgeX),
    const CatHold(CatMove.crouch, edgeX, 0.7),
    const CatJump(edgeX, arriving: false),
  ];

  /// Down from standing to the crouch, and back up.
  static List<CatBeat> _lower(double x) => [
    for (final m in lowering) CatHold(m, x, lowerEach),
  ];

  static List<CatBeat> _rise(double x) => [
    for (final m in lowering.reversed) CatHold(m, x, lowerEach),
  ];

  /// Stands a moment, swishes its tail and slow-blinks.
  static List<CatBeat> _look(double x) => [
    CatHold(CatMove.stand, x, 0.5),
    CatHold(CatMove.swish, x, 0.5),
    CatHold(CatMove.stand, x, 0.6),
    CatHold(CatMove.standBlink, x, 0.25),
    CatHold(CatMove.stand, x, 0.4),
  ];

  /// Sits down and washes its face.
  static List<CatBeat> _wash(double x) => [
    CatHold(CatMove.sit, x, 0.7),
    for (var i = 0; i < 4; i++) ...[
      CatHold(CatMove.wash, x, 0.4),
      CatHold(CatMove.washCheek, x, 0.4),
    ],
    CatHold(CatMove.sit, x, 0.8),
    CatHold(CatMove.stand, x, 0.3),
  ];

  static List<CatBeat> _stretch(double x) => [
    CatHold(CatMove.stretch, x, 1.5),
    CatHold(CatMove.stand, x, 0.4),
  ];

  /// What it's doing [seconds] into the visit, and how long it's been
  /// at it; null before it's come and once it's gone.
  (CatBeat, double)? at(double seconds) {
    if (seconds < 0 || seconds >= goneAt) return null;
    if (seconds >= asleepAt && seconds < wakesAt) {
      return (const CatCurl(napFor), seconds - asleepAt);
    }
    final leaving = seconds >= wakesAt;
    var into = leaving ? seconds - wakesAt : seconds;
    final beats = leaving ? going : coming;
    for (final b in beats) {
      if (into < b.length) return (b, into);
      into -= b.length;
    }
    return (beats.last, beats.last.length);
  }
}

/// The calico that naps on top of the window frame, in the room, there to
/// make the screen restful to look at for a long while. [CatVisits]
/// says when it comes and [CatVisit] what it does then: curled up it's `room_cat.png`
/// (`art/source/draw_cat.py`), its tail hanging down over the frame in front
/// of the view, and [CatNap] says what it does; on its feet it's
/// `room_cat_moves.png` (`art/source/draw_cat_moves.py`, [CatMove]). Drawn as
/// painted (the room is unlit), on whole pixels, over the window's view
/// and everything moving in it and under the light. With Reduce Motion it's
/// just there asleep for its visit, then not.
class RoomCat extends Component with HasGameReference<TerrariumGame> {
  RoomCat({
    required this.sheet,
    required this.moves,
    this.onVisits,
    CatVisits visits = const CatVisits(),
    math.Random? random,
  }) : nap = CatNap(random: random),
       _random = random ?? math.Random(),
       _visits = visits,
       super(priority: Depth.roomCat) {
    if (visits.arrivedAt case final at?) _visit = CatVisit(at);
  }

  static const file = 'room_cat.png';
  static const movesFile = 'room_cat_moves.png';

  /// The sheet's cells (`draw_cat.py`'s `BW`, `BH`, `TW`, `TH` and `TX`).
  static const bodySize = ui.Size(58, 30);
  static const tailSize = ui.Size(32, 23);
  static const tailIn = 4.0;

  /// The moves' cells (`draw_cat_moves.py`'s `CW` and `CH`), its feet
  /// [moveBelow] rows above their bottom one (`BELOW`: where its tail hangs
  /// as it curls up), and the columns of them its feet stand between.
  static const moveSize = ui.Size(80, 73);
  static const moveBelow = 23.0;
  static const feet = (18.0, 62.0);

  /// Where its body's cell sits, in the game's pixels: its bottom row on the
  /// window frame's top ([frameTop]), left of where the frame curves down
  /// ([frameFlatTo]).
  static const bodyAt = ui.Offset(252, frameTop - 29);

  /// The window frame's top row in the room, and where it's flat between
  /// its curves down at either end (`room.png`).
  static const frameTop = -30.0;
  static const frameFlatFrom = 40.0;
  static const frameFlatTo = 312.0;

  /// Where its tail's cell sits, just under the body's.
  static ui.Offset get tailAt => bodyAt + ui.Offset(-tailIn, bodySize.height);

  /// How high a jump arcs, and how far under the frame it jumps up from
  /// and down to, by the screen's edge.
  static const jumpArc = 34.0;
  static const jumpDrop = 60.0;

  final ui.Image sheet;
  final ui.Image moves;
  final CatNap nap;
  final math.Random _random;

  /// When it comes; [onVisits] is called as they change, to save them.
  CatVisits get visits => _visits;
  CatVisits _visits;
  final void Function(CatVisits visits)? onVisits;

  /// Its last visit, on now or over; null if it's never come.
  CatVisit? _visit;

  /// Seconds until it arrives, while it's coming; null if it isn't.
  double? _arrivesIn;

  /// How long this session has been, seconds ([CatVisits.sessionLasts]).
  double _session = 0;

  /// Debug: how far its visit has been hurried on ([hurry]).
  Duration _hurried = Duration.zero;

  /// What it's doing and for how long it has been; null while it's away.
  (CatBeat, double)? get doing => _doing;
  (CatBeat, double)? _doing;

  /// The clock its visit runs by.
  DateTime get _time => game.calendarTime.add(_hurried);

  (CatBeat, double)? get _now => switch (_visit) {
    final v? => v.at(v.secondsAt(_time)),
    null => null,
  };

  /// The jar has opened, or come back from the background, [away] after it
  /// was last open (null if it never was): a new session, unless that's
  /// within [CatVisits.sameSession].
  void open({Duration? away}) {
    final same =
        away != null && !away.isNegative && away < CatVisits.sameSession;
    if (!same || _visits.coming) _newSession();
  }

  /// If it's away, sees whether it comes this session, and when.
  void _newSession() {
    _session = 0;
    if (_now != null) return;
    final next = _visits.opened(_random);
    if (!identical(next, _visits)) _save(next);
    if (!next.coming) return;
    final (from, to) = CatVisits.comesAfter;
    _arrivesIn ??= from + _random.nextDouble() * (to - from);
  }

  void _arrive() {
    _arrivesIn = null;
    _hurried = Duration.zero;
    final at = _time;
    _visit = CatVisit(at);
    _save(_visits.arrived(at));
  }

  void _save(CatVisits visits) {
    _visits = visits;
    onVisits?.call(visits);
  }

  /// Debug: has it set off now: up to leave if it's here, or on its way
  /// if it's away (or already leaving).
  void hurry() {
    final visit = _visit;
    final now = visit?.secondsAt(_time) ?? 0;
    if (visit == null || _now == null || now >= visit.wakesAt) {
      return _arrive();
    }
    _hurried += Duration(microseconds: ((visit.wakesAt - now) * 1e6).ceil());
  }

  @override
  void update(double dt) {
    // A long frame, as after the background, counts at most a second.
    final played = math.min(dt, 1.0);
    _session += played;
    if (_session >= CatVisits.sessionLasts) _newSession();
    if (_arrivesIn case final left?) {
      _arrivesIn = left - played;
      if (left <= played) _arrive();
    }
    _doing = _now;
    nap.still = game.reduceMotion;
    nap.update(dt);
  }

  /// Which frame it's in and where its cell's top left is, while it's on
  /// its feet; null curled up, away or with Reduce Motion. [screen] is what
  /// shows, in the game's pixels: jumps start and end just past its sides.
  static (CatMove, ui.Offset)? standing(
    (CatBeat, double)? doing,
    ui.Rect screen,
  ) {
    if (doing == null) return null;
    final (beat, into) = doing;
    final top = frameTop + 1 - moveSize.height + moveBelow;
    switch (beat) {
      case CatCurl():
        return null;
      case CatHold(:final move, :final x):
        return (move, ui.Offset(x, top));
      case CatWalk(:final from, :final to):
        final gone = math.min(CatVisit.speed * into, to - from);
        final frame = gone ~/ CatVisit.step % CatVisit.walkFrames;
        return (
          CatMove.values[frame],
          ui.Offset((from + gone).floorToDouble(), top),
        );
      case CatJump(:final at, :final arriving):
        final t = (into / beat.length).clamp(0.0, 1.0);
        final from = arriving ? screen.left - moveSize.width : at;
        final to = arriving ? at : math.max(screen.right, at);
        final drop = jumpDrop * (arriving ? 1 - t : t);
        final y = top + drop - jumpArc * 4 * t * (1 - t);
        // Rising until the arc's top, wherever the drop puts it.
        final slope =
            jumpDrop * (arriving ? -1 : 1) - jumpArc * 4 * (1 - 2 * t);
        return (
          slope < 0 ? CatMove.leap : CatMove.fall,
          ui.Offset(
            (from + (to - from) * t).roundToDouble(),
            y.roundToDouble(),
          ),
        );
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final doing = _doing;
    if (doing == null) return;
    final up = game.reduceMotion
        ? null
        : standing(doing, game.fit?.visible ?? TerrariumArt.roomRect);
    if (up != null) {
      canvas.drawImageRect(
        moves,
        ui.Offset(up.$1.index * moveSize.width, 0) & moveSize,
        up.$2 & moveSize,
        TerrariumGame.crisp,
      );
      return;
    }
    final pose = switch (doing.$1) {
      CatCurl(:final pose?) when !game.reduceMotion => pose,
      _ => nap.pose,
    };
    canvas.drawImageRect(
      sheet,
      ui.Offset(nap.tail * tailSize.width, bodySize.height) & tailSize,
      tailAt & tailSize,
      TerrariumGame.crisp,
    );
    canvas.drawImageRect(
      sheet,
      ui.Offset(pose.index * bodySize.width, 0) & bodySize,
      bodyAt & bodySize,
      TerrariumGame.crisp,
    );
  }
}
