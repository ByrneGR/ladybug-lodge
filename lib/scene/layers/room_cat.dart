import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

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

/// A calico asleep on top of the window frame, in the room
/// (`art/source/draw_cat.py`, `assets/images/room_cat.png`), there to make
/// the screen restful to look at for a long while. Its tail hangs down over the
/// frame in front of the view. [CatNap] says what it does. Drawn as
/// painted (the room is unlit), on whole pixels, over the window's view
/// and everything moving in it and under the light.
class RoomCat extends Component with HasGameReference<TerrariumGame> {
  RoomCat({required this.sheet, math.Random? random})
    : nap = CatNap(random: random),
      super(priority: Depth.roomCat);

  static const file = 'room_cat.png';

  /// The sheet's cells (`draw_cat.py`'s `BW`, `BH`, `TW`, `TH` and `TX`).
  static const bodySize = ui.Size(58, 30);
  static const tailSize = ui.Size(32, 23);
  static const tailIn = 4.0;

  /// Where its body's cell sits, in the game's pixels: its bottom row on the
  /// window frame's top ([frameTop]), left of where the frame curves down
  /// ([frameFlatTo]).
  static const bodyAt = ui.Offset(252, frameTop - 29);

  /// The window frame's top row in the room, and where it starts to curve
  /// down on the right (`room.png`).
  static const frameTop = -30.0;
  static const frameFlatTo = 312.0;

  /// Where its tail's cell sits, just under the body's.
  static ui.Offset get tailAt => bodyAt + ui.Offset(-tailIn, bodySize.height);

  /// Everything it's drawn over.
  static ui.Rect get bounds =>
      (bodyAt & bodySize).expandToInclude(tailAt & tailSize);

  final ui.Image sheet;
  final CatNap nap;

  @override
  void update(double dt) {
    nap.still = game.reduceMotion;
    nap.update(dt);
  }

  @override
  void render(ui.Canvas canvas) {
    final tail = nap.tail;
    canvas.drawImageRect(
      sheet,
      ui.Offset(tail * tailSize.width, bodySize.height) & tailSize,
      tailAt & tailSize,
      TerrariumGame.crisp,
    );
    canvas.drawImageRect(
      sheet,
      ui.Offset(nap.pose.index * bodySize.width, 0) & bodySize,
      bodyAt & bodySize,
      TerrariumGame.crisp,
    );
  }
}
