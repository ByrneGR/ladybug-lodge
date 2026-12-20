import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/pixel_fit.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/greeting.dart';
import 'package:little_critters/world/idle.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;
import 'pixel_fit_test.dart' show devices;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.planter;
  const dt = 1 / 60;

  test('the longer away, the bigger the hello', () {
    expect(Greeting.sizeFor(const Duration(seconds: 50)), isNull);
    expect(Greeting.sizeFor(const Duration(minutes: 5)), GreetSize.small);
    expect(Greeting.sizeFor(const Duration(hours: 1)), GreetSize.big);
    expect(Greeting.sizeFor(const Duration(days: 2)), GreetSize.huge);
    for (final id in Greeting.spots) {
      expect(map.nodes.any((n) => n.id == id), isTrue, reason: id);
    }
  });

  test('on every screen, the front has a spot to say hello clear of the tool '
      'bar', () {
    for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
      final fit = PixelFit.of(size, dpr);
      final clear = [
        for (final id in Greeting.spots)
          if (map.node(id).at.dy <
              fit.visible.bottom - Greeting.bottomKeep / fit.zoom)
            id,
      ];
      expect(clear, isNotEmpty, reason: name);
    }
  });

  test('its hops spring and land, higher each time, the last a turn', () {
    final joy = GreetJoy(GreetSize.huge);
    final beats = <GreetBeat>[];
    var spins = 0, highest = 0.0, lastHigh = 0.0;
    final highs = <double>[];
    while (!joy.done) {
      joy.update(dt);
      beats.addAll(joy.takeBeats());
      spins += joy.takeSpins();
      highest = math.max(highest, joy.lift);
      if (joy.lift == 0 && lastHigh > 0) {
        highs.add(highest);
        highest = 0;
      }
      lastHigh = joy.lift;
    }
    expect(beats, [
      GreetBeat.sprang,
      GreetBeat.landed,
      GreetBeat.sprang,
      GreetBeat.landed,
      GreetBeat.sprang,
      GreetBeat.landedLast,
    ]);
    expect(highs, hasLength(3));
    expect(highs[1], greaterThan(highs[0]));
    expect(highs[2], greaterThan(highs[1]));
    expect(spins.isOdd, isTrue, reason: 'it ends facing the other way');
    expect(GreetJoy(GreetSize.small).hops, 1);
    expect(GreetJoy(GreetSize.big).spins, isFalse);
  });

  test('no frame of it is held too briefly', () {
    for (final size in GreetSize.values) {
      final joy = GreetJoy(size);
      const step = 1 / 600;
      var held = 0.0;
      var was = joy.pose;
      while (!joy.done) {
        joy.update(step);
        if (joy.pose != was) {
          expect(
            held,
            greaterThanOrEqualTo(IdleAnimation.minHold - step),
            reason: '$size: $was',
          );
          was = joy.pose;
          held = 0;
        }
        held += step;
      }
    }
  });

  test('with Reduce Motion it beams without leaving the moss', () {
    final joy = GreetJoy(GreetSize.huge, hop: false);
    var spins = 0;
    while (!joy.done) {
      joy.update(dt);
      expect(joy.lift, 0);
      spins += joy.takeSpins();
      expect(joy.pose, anyOf(CritterPose.happy, CritterPose.blinkHalf));
    }
    expect(spins, 0);
  });

  Wander bug({String node = 'middleWest'}) =>
      Wander(map: map, node: node, random: math.Random(3), canFly: false);

  test('a small hello is a look up and a hop where it is', () {
    final w = bug();
    expect(w.greet(GreetSize.small), isTrue);
    expect(w.greeting, isTrue);
    expect(w.pose, CritterPose.surprised);
    var hopped = false;
    for (var t = 0.0; w.greeting && t < 10; t += dt) {
      w.update(dt);
      hopped |= w.lift > 0;
    }
    expect(hopped, isTrue);
    expect(w.greeting, isFalse);
    expect(w.at, map.node('middleWest').at, reason: 'it stayed put');
    expect(w.takeGreetBeats(), contains(GreetBeat.landedLast));
  });

  test('a big one hurries to the front and hops facing you', () {
    final w = bug(node: 'leftBend');
    const faceX = 176.0;
    expect(w.greet(GreetSize.big, to: 'frontLane', faceX: faceX), isTrue);
    expect(w.greet(GreetSize.big), isFalse, reason: 'already saying hello');
    var walked = false;
    var t = 0.0;
    while (w.greetJoy == null && t < 30) {
      w.update(dt);
      walked |= w.walking;
      t += dt;
    }
    expect(walked, isTrue);
    expect(w.node, 'frontLane');
    final beats = <GreetBeat>[];
    for (; w.greeting && t < 40; t += dt) {
      w.update(dt);
      beats.addAll(w.takeGreetBeats());
    }
    expect(beats.where((b) => b == GreetBeat.sprang), hasLength(2));
    expect(w.greeting, isFalse);
    expect(w.walking, isFalse, reason: 'it rests after');
  });

  test('a bug that is busy can not say hello, and a hello is not cut short '
      'by a tap', () {
    final w = bug();
    expect(w.cheer(toward: Facing.left), isTrue);
    expect(w.greet(GreetSize.small), isFalse);
    final v = bug();
    v.greet(GreetSize.small);
    expect(v.cheer(toward: Facing.left), isFalse);
  });

  test('the note names who is happy to see you', () {
    expect(Greeting.noteFor(['Dotty'], GreetSize.small), isNull);
    expect(
      Greeting.noteFor(['Dotty'], GreetSize.big),
      'Dotty is happy to see you!',
    );
    expect(
      Greeting.noteFor(['Dotty', 'Pip'], GreetSize.big),
      'Dotty and Pip are happy to see you!',
    );
    expect(Greeting.noteFor(['Dotty'], GreetSize.huge), 'Dotty missed you!');
    expect(
      Greeting.noteFor(['A', 'B', 'C'], GreetSize.huge),
      'Everyone missed you!',
    );
  });

  group('in the jar', () {
    setUp(() => Greeting.enabled = true);
    tearDown(() => Greeting.enabled = false);

    late FakeClock clock;

    TerrariumGame jar(Duration? away, {bool card = false}) {
      clock = FakeClock(planted.add(const Duration(hours: 6)));
      return TerrariumGame(
        critters: const [Critter('ladybug', node: 'middleWest')],
        content: testContent,
        now: clock.call,
        random: math.Random(1),
        lastOpen: away == null ? null : clock.time.subtract(away),
      )..holdsWelcome = card;
    }

    testWithGame<TerrariumGame>(
      'back after a while, the bug comes to say hello',
      () => jar(const Duration(hours: 1)),
      (game) async {
        await game.ready();
        final told = <GreetSize>[];
        final beats = <GreetBeat>[];
        game
          ..onGreeting = ((bugs, size) {
            expect(bugs, hasLength(1));
            told.add(size);
          })
          ..onGreetBeat = ((_, b) => beats.add(b));
        final w = game.critterSprites.single.wander;
        var greeted = false;
        for (var t = 0.0; t < 20 && (w.greeting || !greeted); t += dt) {
          game.update(dt);
          greeted |= w.greeting;
        }
        expect(told, [GreetSize.big]);
        expect(Greeting.spots, contains(w.node));
        expect(beats.last, GreetBeat.landedLast);
      },
    );

    testWithGame<TerrariumGame>(
      'it waits for the welcome-back card',
      () => jar(const Duration(hours: 1), card: true),
      (game) async {
        await game.ready();
        final w = game.critterSprites.single.wander;
        // The card shows only with something to tell; held or not, the
        // hello waits while there's one.
        if (game.welcomeBack != null) {
          for (var t = 0.0; t < 3; t += dt) {
            game.update(dt);
          }
          expect(w.greeting, isFalse);
          game.endWelcomeBack();
        }
        var greeted = false;
        for (var t = 0.0; t < 3 && !greeted; t += dt) {
          game.update(dt);
          greeted = w.greeting;
        }
        expect(greeted, isTrue);
      },
    );

    for (final away in [null, const Duration(minutes: 1)]) {
      testWithGame<TerrariumGame>(
        'no hello for ${away == null ? 'a first jar' : 'a moment away'}',
        () => jar(away),
        (game) async {
          await game.ready();
          final w = game.critterSprites.single.wander;
          for (var t = 0.0; t < 3; t += dt) {
            game.update(dt);
            expect(w.greeting, isFalse);
          }
        },
      );
    }

    testWithGame<TerrariumGame>(
      'back from the background, it says hello again',
      () => jar(null),
      (game) async {
        await game.ready();
        final w = game.critterSprites.single.wander;
        game.greetAfter(const Duration(minutes: 10));
        var greeted = false;
        for (var t = 0.0; t < 3 && !greeted; t += dt) {
          game.update(dt);
          greeted = w.greeting;
        }
        expect(greeted, isTrue);
      },
    );
  });
}
