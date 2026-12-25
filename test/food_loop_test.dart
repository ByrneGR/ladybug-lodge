import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/ball_sprite.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/field_book.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/grazing.dart';
import 'package:little_critters/world/letters.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/shelf.dart';
import 'package:little_critters/world/stats.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

/// `docs/food-loop-plan.md`: bugs eat plants at every stage, nectar and
/// misting shelved, Scout's letter on the first egg, and the ball.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ladybug = testContent.critter('ladybug');
  final fittonia = testContent.plant('fittonia');
  final arrived = DateTime.utc(2026, 12, 16, 9);
  const dt = 1 / 30;

  group('shelved', () {
    test('nectar is shelved in the game, but grown plants are misted', () {
      expect(Shelf.nectar, isTrue);
      for (final p in testContent.plants) {
        expect(p.nectar, isNull, reason: p.id);
        expect(p.nectarAsMade, isNotNull, reason: '${p.id} keeps its own');
      }
      final grown = Plant(
        'fittonia',
        plot: Garden.startingPlot,
        stage: fittonia.stages.length - 1,
      );
      expect(grown.canMist(fittonia, arrived), isTrue);
    });

    test('every stage out of its egg grazes, a meal a bite', () {
      for (final stage in ladybug.stages.skip(ladybug.firstAfterEgg)) {
        expect(stage.sipsNectar, isFalse, reason: stage.name);
        expect(Grazing.grazes(ladybug, stage), isTrue, reason: stage.name);
      }
    });
  });

  group('the starter plant', () {
    test('a fittonia grows up in about four minutes and its bites come '
        'back a watering an hour', () {
      var grow = Duration.zero;
      for (final s in fittonia.stages) {
        grow += s.growTime ?? Duration.zero;
      }
      expect(grow.inSeconds, closeTo(240, 2));
      expect(fittonia.bites!.perSide * 2, 4);
      expect(fittonia.bites!.regrowTime, const Duration(hours: 1));
      expect(
        testContent.plant('fern').bites!.regrowTime,
        greaterThanOrEqualTo(fittonia.bites!.regrowTime),
      );
    });
  });

  group('food is finite', () {
    final last = fittonia.stages.length - 1;
    Plant nibbled(Bitten bites) => Plant(
      'fittonia',
      plot: Garden.startingPlot,
      stage: last,
      growth: fittonia.growthTo(last),
      bites: bites,
      bitesAt: arrived,
    );

    test('a watering grows back one bite at once, then it wants water '
        'again once dry', () {
      final regrow = fittonia.bites!.regrowTime;
      var p = nibbled(const Bitten(2, 1)).watered(fittonia, arrived);
      expect(p.bittenAt(fittonia, arrived).total, 2, reason: 'one back now');
      expect(p.dryIn(fittonia, arrived), regrow);
      expect(p.canWater(fittonia, arrived), isFalse, reason: 'still wet');
      final later = arrived.add(const Duration(hours: 3));
      expect(p.bittenAt(fittonia, later).total, 2, reason: 'no more');
      expect(p.canWater(fittonia, later), isTrue);
      p = p.watered(fittonia, later);
      expect(p.bittenAt(fittonia, later).total, 1);
    });

    late FakeClock clock;
    testWithGame<TerrariumGame>(
      'watered in the jar, a nibbled one grows a bite back in frames as it '
      'soaks in, then pops',
      () {
        clock = FakeClock(arrived);
        return TerrariumGame(
          content: testContent,
          plants: [nibbled(const Bitten(1, 1))],
          now: clock.call,
          random: math.Random(3),
        );
      },
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.bitten, const Bitten(1, 1));
        game.startWatering();
        final tap = game.wateringTapAt(sprite.foot.translate(0, -2));
        expect(tap.kind, WateringTapKind.watered);
        expect(tap.note, 'Fittonia · Grew a bite back');
        expect(
          soilNote(fittonia, sprite.plant, arrived),
          startsWith('Nibbled · Water again in'),
        );
        for (var t = 0.0; t < PlantSprite.soakDelay + 0.1; t += dt) {
          game.update(dt);
        }
        expect(sprite.regrowing, isTrue, reason: 'its leaf grows back');
        expect(sprite.bitten, const Bitten(1, 1), reason: 'not at once');
        // The jar's grow check meanwhile doesn't skip it.
        await game.grow();
        expect(sprite.regrowing, isTrue);
        final frames = fittonia.bites!.regrowFrames;
        final takes = (frames - 1) / PlantSprite.framesPerSecond;
        expect(takes, inInclusiveRange(1.5, 4.0), reason: 'as growing is');
        for (var t = 0.0; t < takes; t += dt) {
          game.update(dt);
        }
        expect(sprite.regrowing, isFalse);
        expect(sprite.bitten, const Bitten(0, 1));
        expect(sprite.popping, isTrue);
      },
    );

    test('each bite growing back is a frame of overlays after its other '
        'looks', () {
      for (final kind in [fittonia, testContent.plant('fern')]) {
        final b = kind.bites!;
        expect(b.regrowFrames, greaterThan(1), reason: kind.id);
        expect(kind.looks, hasLength(kind.lookCount));
        for (final (left, side) in [(true, 'left'), (false, 'right')]) {
          for (var bite = 1; bite <= b.perSide; bite++) {
            for (final k in [1, b.regrowFrames - 1]) {
              final cell = kind.regrowCellOf(
                left: left,
                bite: bite,
                k: k,
                color: 0,
              )!;
              expect(
                kind.looks[cell].sprite,
                endsWith('_grown_regrow_${side}_${bite}_$k.png'),
              );
            }
          }
        }
      }
      expect(
        testContent
            .plant('mushroom')
            .regrowCellOf(left: true, bite: 1, k: 1, color: 0),
        isNull,
        reason: 'no frames: it just pops back',
      );
    });

    testWithGame<TerrariumGame>(
      'a bite eaten while one grows back stops it and shows what\'s left',
      () {
        clock = FakeClock(arrived);
        return TerrariumGame(
          content: testContent,
          plants: [nibbled(const Bitten(1, 0))],
          now: clock.call,
          random: math.Random(3),
        );
      },
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        game.startWatering();
        game.wateringTapAt(sprite.foot.translate(0, -2));
        for (var t = 0.0; t < PlantSprite.soakDelay + 0.3; t += dt) {
          game.update(dt);
        }
        expect(sprite.regrowing, isTrue);
        sprite.eat(
          sprite.plant.eaten(fittonia, arrived, PlantSide.right),
          arrived,
        );
        expect(sprite.regrowing, isFalse);
        expect(sprite.bitten, const Bitten(0, 1));
      },
    );

    test('a bite eaten while it soaks doesn\'t make the watering grow back '
        'more', () {
      final regrow = fittonia.bites!.regrowTime;
      final half = arrived.add(regrow ~/ 2);
      final p = nibbled(const Bitten(1, 0))
          .watered(fittonia, arrived)
          .eaten(fittonia, half, PlantSide.right);
      expect(p.bittenAt(fittonia, arrived.add(regrow * 10)).total, 1);
    });

    test('a grown bug is hungry again in an hour', () {
      expect(ladybug.grown.mealTime, const Duration(hours: 1));
    });
  });

  group("Scout's letter", () {
    test('a first egg comes with it, and it never says what\'s inside', () {
      final egg = Nursery.starting(arrived).critters.single;
      expect(egg.letter, Letters.scout);
      final words = Letters.body(Letters.scout, food: 'Fittonia').join(' ');
      expect(words, contains('fittonia'));
      expect(words.toLowerCase(), isNot(contains('ladybug')));
      expect(
        Letters.body(Letters.scout, food: 'Fittonia').last,
        contains('seeing me again'),
      );
      expect(egg.letterRead().letter, isNull);
      final json = egg.toJson();
      expect(
        Nursery.fromJson({
          'critters': [json],
        })!.critters.single.letter,
        Letters.scout,
      );
    });

    test('kept letters save and load with the book', () {
      final book = FieldBook.empty
          .crossOff('plant:fern', arrived)
          .keep(Keepsake(letter: Letters.scout, egg: arrived, readAt: arrived));
      final back = FieldBook.fromJson(book.toJson());
      expect(back.has('plant:fern'), isTrue);
      expect(back.keepsakes.single.letter, Letters.scout);
      expect(back.keepsakes.single.egg, arrived);
      expect(FieldBook.fromJson({'keepsakes': 'x'}).keepsakes, isEmpty);
    });

    late FakeClock clock;
    final books = <FieldBook>[];
    testWithGame<TerrariumGame>(
      'the egg waits for its letter to be read, then wants warming; the '
      'letter goes to the book',
      () {
        clock = FakeClock(arrived);
        books.clear();
        return TerrariumGame(
          content: testContent,
          plants: const [],
          nursery: Nursery.starting(arrived),
          now: clock.call,
          random: math.Random(3),
          book: FieldBook.empty,
          onBookChanged: books.add,
        );
      },
      (game) async {
        await game.ready();
        final egg = game.critterSprites.single;
        game.update(dt);
        expect(game.letterOf(egg), Letters.scout);
        expect(game.wantsWarming(egg), isFalse, reason: 'its letter first');
        final letter = game.eggLetters.single;
        game.update(dt);
        expect(letter.showing, isTrue);
        expect(game.letterAt(letter.box.center), egg);
        expect(game.letterAt(egg.at - const Offset(0, 10)), egg);
        expect(game.foodOf(egg), 'Fittonia');

        var stirred = 0;
        game.onEggStirred = (_) => stirred++;
        game.readLetter(egg);
        expect(game.letterOf(egg), isNull);
        expect(books.last.keepsakes.single.letter, Letters.scout);
        expect(books.last.keepsakes.single.egg, arrived);
        for (var t = 0.0; t < 1; t += dt) {
          game.update(dt);
        }
        expect(stirred, 1, reason: 'it stirs, wanting warming');
        expect(game.wantsWarming(egg), isTrue);
        expect(letter.showing, isFalse, reason: 'it hopped off and faded');
        expect(game.letterAt(egg.at - const Offset(0, 10)), isNull);
      },
    );
  });

  group('the ball', () {
    final y = (MossEdges.back + MossEdges.front) / 2;
    final mid = (MossEdges.leftAt(y) + MossEdges.rightAt(y)) / 2;

    test('a shot arcs over, bounces on and rolls to a stop where it was '
        'sent', () {
      final ball = Ball(Offset(mid, y));
      final to = Offset(mid + 90, y + 10);
      ball.shoot(to);
      expect(ball.catchable, isFalse, reason: 'not in the air');
      final events = <BallEvent>[];
      var top = 0.0, left = (to - ball.at).distance;
      Offset? landedAt;
      for (var t = 0.0; t < 6; t += dt) {
        final e = ball.update(dt);
        if (e != null) events.add(e);
        if (e == BallEvent.landed) landedAt = ball.at;
        expect(ball.height, greaterThanOrEqualTo(0));
        top = math.max(top, ball.height);
        // Always on toward where it's going, never back.
        final now = (to - ball.at).distance;
        expect(now, lessThanOrEqualTo(left + 1e-9));
        left = now;
      }
      expect(events.first, BallEvent.landed);
      expect(events.last, BallEvent.settled);
      expect(events.where((e) => e == BallEvent.bounced), isNotEmpty);
      expect(top, greaterThan(Ball.peakOf(Ball.shotLeast)));
      // It came down well short, and carried on.
      expect((to - landedAt!).distance, greaterThan(15));
      expect(ball.at, to);
      expect(ball.mode, BallMode.lying);
    });

    test('dropped in, it falls straight down and bounces lower and lower '
        'to a stop', () {
      final at = Offset(mid, y);
      final ball = Ball(at)..drop();
      expect(ball.height, Ball.dropHeight);
      // The top of each hop after a touchdown.
      final tops = <double>[];
      var top = 0.0, bounced = false;
      for (var t = 0.0; t < 6 && ball.moving; t += dt) {
        final e = ball.update(dt);
        expect(ball.at, at, reason: 'straight down');
        if (e == BallEvent.bounced) {
          if (bounced) tops.add(top);
          bounced = true;
          top = 0;
        }
        top = math.max(top, ball.height);
      }
      tops.add(top);
      expect(ball.mode, BallMode.lying);
      expect(tops.length, greaterThanOrEqualTo(3));
      expect(tops.first, lessThan(Ball.dropHeight / 2));
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], lessThan(tops[i - 1] * 0.6), reason: 'each lower');
      }
    });

    test('a harder throw bounces more and carries further', () {
      (int, double) bounces(double power) {
        final ball = Ball(Offset(mid - 100, y))
          ..shoot(Offset(mid + 100, y), power: power);
        Offset? landedAt;
        while (ball.mode == BallMode.shot) {
          if (ball.update(dt) == BallEvent.landed) landedAt = ball.at;
        }
        return (ball.touchdowns, (ball.at - landedAt!).distance);
      }

      final (soft, softCarry) = bounces(0);
      final (hard, hardCarry) = bounces(1);
      expect(hard, greaterThanOrEqualTo(soft));
      expect(soft, greaterThanOrEqualTo(2));
      expect(hardCarry, greaterThan(softCarry));
    });

    test('with Reduce Motion a shot just lands where it was sent', () {
      final ball = Ball(Offset(mid, y));
      final to = Offset(mid + 90, y + 10);
      ball.shoot(to, power: 1, still: true);
      final events = <BallEvent>[];
      for (var t = 0.0; t < 3; t += dt) {
        if (ball.update(dt, still: true) case final e?) events.add(e);
      }
      expect(events, [BallEvent.landed]);
      expect(ball.at, to);
      expect(ball.touchdowns, 0);
    });

    test('knocked back by a bug, it flies off in an arc, bounces and rolls '
        'to a stop where it was sent, catchable all the way', () {
      final ball = Ball(Offset(mid, y));
      final to = Offset(mid - 150, y + 20);
      ball.knock(to);
      expect(ball.hit, isTrue);
      final events = <BallEvent>[];
      var t = 0.0, catchableAt = -1.0, top = 0.0;
      for (; t < 10 && ball.mode != BallMode.lying; t += dt) {
        final e = ball.update(dt);
        if (e != null) events.add(e);
        top = math.max(top, ball.height);
        if (ball.catchable && catchableAt < 0) catchableAt = t;
        if (catchableAt >= 0) {
          expect(ball.catchable, isTrue, reason: 'catchable all the way');
        }
      }
      // Up in an arc, then it bounces on and rolls to a stop: no hanging
      // in the air.
      expect(top, greaterThan(20));
      expect(events.first, BallEvent.landed);
      expect(events, contains(BallEvent.bounced));
      expect(events.last, BallEvent.settled);
      expect(t, greaterThan(2), reason: 'it flows on a while');
      expect(catchableAt, closeTo(Ball.catchFrom, 2 * dt));
      expect(ball.at, to);
      expect(ball.height, 0);
      expect(ball.catchable, isTrue, reason: 'lying, it can be thrown');
      // Thrown, it's the player's throw, not catchable on its way.
      ball.shoot(Offset(mid, y));
      expect(ball.hit, isFalse);
      ball.update(Ball.catchFrom + dt);
      expect(ball.catchable, isFalse);
    });

    test('held and pulled back, it charges as far as it\'s pulled; caught '
        'on its way back, it stops where it is', () {
      final ball = Ball(Offset(mid, y));
      expect(ball.pull(1), isFalse, reason: 'not held');
      expect(ball.startCharge(), isTrue);
      expect(ball.startCharge(), isFalse, reason: 'already held');
      // Holding alone charges nothing: it's the pull.
      ball.update(5);
      expect(ball.charge, 0);
      expect(ball.pull(0.4), isFalse);
      expect(ball.charge, 0.4);
      expect(ball.pull(3), isTrue, reason: 'just charged full');
      expect(ball.pull(1), isFalse);
      ball.update(dt);
      expect(ball.fullFor, greaterThan(0));
      // Eased back in, it's less charged.
      ball.pull(0.5);
      expect(ball.charge, 0.5);
      expect(ball.fullFor, 0);
      ball.pull(1);
      expect(ball.charge, 1);
      expect(ball.release(), 1);
      expect(ball.charging, isFalse);
      // Just hit, it can't be held; on its way, it can, and held it stops
      // where it is as long as it's held.
      ball.knock(Offset(mid + 150, y));
      expect(ball.startCharge(), isFalse);
      for (var t = 0.0; t < 0.6; t += dt) {
        ball.update(dt);
      }
      expect(ball.flying, isTrue);
      expect(ball.startCharge(), isTrue);
      final caughtAt = ball.at, caughtHeight = ball.height;
      for (var t = 0.0; t < 10; t += dt) {
        ball.update(dt);
      }
      expect(ball.at, caughtAt);
      expect(ball.height, caughtHeight);
      expect(ball.mode, BallMode.shot);
      ball.pull(1);
      expect(ball.release(), 1);
      ball.shoot(Offset(mid, y), power: 1);
      expect(ball.power, 1);
    });

    test('caught on its way back, it charges as it would lying: no trail '
        'of sparks rising off it', () {
      final ball = Ball(Offset(mid, y));
      final sprite = BallSprite(ball);
      ball.knock(Offset(mid + 200, y));
      // Let the hit's burst and its trail go by.
      for (var t = 0.0; t < 0.7; t += dt) {
        ball.update(dt);
        sprite.update(dt);
      }
      expect(ball.flying, isTrue);
      expect(sprite.sparkles, greaterThan(0), reason: 'it trails, flying');
      expect(ball.startCharge(), isTrue);
      for (var t = 0.0; t < BallSprite.sparkleLife + dt; t += dt) {
        ball.update(dt);
        sprite.update(dt);
      }
      // Only the few sparks it draws in, each gone in [drawIn].
      expect(
        sprite.sparkles,
        lessThanOrEqualTo((4 + 30 * ball.charge) * BallSprite.drawIn + 1),
      );
      // Let go, one burst as it's thrown.
      ball.release();
      ball.shoot(Offset(mid, y), power: 1);
      final before = sprite.sparkles;
      sprite.update(dt);
      final burst = sprite.sparkles - before;
      expect(burst, greaterThan(6));
      ball.update(dt);
      sprite.update(dt);
      expect(sprite.sparkles - before - burst, lessThan(4), reason: 'once');
    });

    late FakeClock clock;
    final saved = <Nursery>[];
    final gardens = <Garden>[];
    testWithGame<TerrariumGame>(
      'a rally: the bug knocks it back, a game makes it happier, not '
      'caught it rolls to a stop',
      () {
        clock = FakeClock(arrived);
        saved.clear();
        gardens.clear();
        return TerrariumGame(
          content: testContent,
          plants: const [],
          nursery: Nursery([
            Nursling('ladybug', stage: 1, checkedAt: arrived, name: 'Dotty'),
          ]),
          now: clock.call,
          random: math.Random(5),
          onNurseryChanged: saved.add,
          onGardenChanged: gardens.add,
        );
      },
      (game) async {
        await game.ready();
        final bug = game.critterSprites.single;
        expect(game.ball, isNull);
        game.giveBall();
        final ball = game.ball!;
        expect(gardens.last.ball, ball.at);
        var games = 0, returns = 0, rests = 0;
        game.onBallGame = (_) => games++;
        Offset? headedAt;
        game.onBallReturned = (_) {
          returns++;
          headedAt = ball.at;
        };
        game.onBallRested = () => rests++;
        // Let it land, then throw it and catch it each time it comes back,
        // before it stops.
        for (var t = 0.0; t < 3; t += dt) {
          game.update(dt);
        }
        expect(game.throwBall(), isTrue);
        expect(game.rallier, bug);
        // Chasing it, a plant watered beside it doesn't stop it to look.
        game.update(dt);
        expect(bug.wander.playing, isTrue);
        expect(bug.wander.notice(bug.wander.at + const Offset(8, 0)), isFalse);
        expect(bug.wander.noticing, isNull);
        var t = 0.0;
        for (; t < 120 && games < 2; t += dt) {
          game.update(dt);
          if (ball.flying &&
              ball.catchable &&
              (ball.at - headedAt!).distance > BallGame.backLeast * 0.7) {
            // The bug knocks it well away, never just up.
            expect(game.throwBall(), isTrue);
          }
        }
        expect(rests, 0);
        expect(returns, 2 * BallGame.returns, reason: 'it played two games');
        expect(games, 2);
        // The first game made it happier; the second, too soon, didn't.
        expect(saved.last.critters.single.stats.blocks(Stat.happy), 2);
        expect(
          saved.last.critters.single.rested(gardenTimeOf(game), BallGame.rest),
          isFalse,
        );
        // Not caught: it rolls to a stop, and the rally's over.
        for (var t = 0.0; t < 10 && ball.moving; t += dt) {
          game.update(dt);
        }
        expect(rests, 1);
        expect(game.rallier, isNull);
        expect(bug.wander.playing, isFalse);
        expect(ball.mode, BallMode.lying);
        expect(gardens.last.ball, ball.at, reason: 'saved where it lies');
      },
    );

    test('a shot meets the bug where it is, still going: a header high, a '
        'volley low, a kick on the bounce or the roll', () {
      for (final touch in [
        BallTouch.header,
        BallTouch.volley,
        BallTouch.bounce,
        BallTouch.roll,
      ]) {
        for (final share in [0.1, 0.6, 0.9]) {
          final ball = Ball(Offset(mid - 90, y));
          final to = Offset(mid + 60, y + 8);
          expect(
            ball.shoot(
              to,
              power: 0.8,
              touch: touch,
              share: share,
              contactHeight: 50,
            ),
            isTrue,
            reason: '$touch',
          );
          var met = 0;
          Offset? at;
          double? up;
          var before = ball.at;
          var step = 0.0;
          for (var t = 0.0; t < 8 && ball.mode == BallMode.shot; t += dt) {
            before = ball.at;
            if (ball.update(dt) == BallEvent.contact) {
              met++;
              at = ball.at;
              up = ball.height;
              step = (ball.at - before).distance;
              break;
            }
          }
          expect(met, 1, reason: '$touch $share');
          expect((at! - to).distance, lessThan(0.01), reason: '$touch');
          expect(step, greaterThan(0), reason: '$touch: still moving');
          switch (touch) {
            case BallTouch.header:
              expect(up, closeTo(50, 0.01));
              expect(ball.touchdowns, 0);
            case BallTouch.volley:
              expect(up, inInclusiveRange(Ball.volleyLow, Ball.volleyHigh));
              expect(ball.touchdowns, 0, reason: 'before it lands');
            case BallTouch.bounce:
              expect(up, greaterThan(0));
              expect(ball.touchdowns, greaterThan(0));
            case BallTouch.roll:
              expect(up, 0);
              expect(ball.touchdowns, greaterThan(0));
            case BallTouch.rest:
          }
        }
      }
      // A soft throw never gets high enough for a tall header.
      expect(
        Ball(Offset(mid - 40, y)).shoot(
          Offset(mid + 40, y),
          power: 0,
          touch: BallTouch.header,
          contactHeight: 200,
        ),
        isFalse,
      );
    });

    for (final (stage, name) in [(1, 'baby'), (3, 'grown')]) {
      testWithGame<TerrariumGame>(
        'the $name bug meets throws on the move: headers off its head, kicks '
        'and tail smacks struck just as the ball gets there, the harder the '
        'likelier a header',
        () => TerrariumGame(
          content: testContent,
          plants: const [],
          nursery: Nursery([
            Nursling(
              'ladybug',
              stage: stage,
              checkedAt: arrived,
              arrivedAt: arrived,
              name: 'Dotty',
            ),
          ]),
          now: FakeClock(arrived).call,
          random: math.Random(11),
        ),
        (game) async {
          await game.ready();
          game.giveBall();
          final ball = game.ball!;
          final bug = game.critterSprites.single;
          for (var t = 0.0; t < 3; t += dt) {
            game.update(dt);
          }
          var headed = 0;
          final touches = <(double, BallTouch)>[];
          final moves = <String>{};
          var power = 0.0;
          game.onBallReturned = (_) => headed++;
          Offset? kickedFrom;
          game.onBallTouched = (touch, move) {
            touches.add((power, touch));
            moves.add(move.name);
            final headed = touch == BallTouch.header && move.steps.isEmpty;
            kickedFrom = headed ? null : ball.at;
            final w = bug.wander;
            expect(bug.stage.name, name);
            if (headed) {
              // Its bottom on the top of its head, mid-hop.
              final head = bug.stage.headFrom(w.facing);
              expect(ball.at.dx - w.at.dx, closeTo(head.dx, 1));
              expect(ball.height, closeTo(head.dy + w.lift, 3));
              return;
            }
            // On its strike frame, just as the ball gets there.
            expect(
              w.pose,
              move.poseAt(move.contactAt),
              reason: '${move.name} struck on its frame',
            );
            // Its back to the ball for a tail smack, facing it for a kick.
            final ahead = move.aheadOn(bug.stage);
            final sign = w.facing == Facing.right ? 1.0 : -1.0;
            final side = (ball.at.dx - w.at.dx).sign;
            expect(side, sign * ahead.sign, reason: '${move.name} side');
            // Touching the foot's or the tail's tip, low.
            final reachX = w.at.dx + sign * ahead;
            expect(
              (ball.at.dx - reachX).abs(),
              lessThanOrEqualTo(
                Ball.radius + BallGame.besideGap + BallGame.standSlack + 1,
              ),
              reason: move.name,
            );
            expect((ball.at.dy - w.at.dy).abs(), lessThan(BallGame.standSlack));
            if (move.airborne) {
              // Flown up to it, on a hard throw: the ball at its foot.
              expect(power, greaterThanOrEqualTo(move.minPower));
              expect(w.lift, greaterThan(20));
              expect(
                ball.height + Ball.radius,
                closeTo(move.upOn(bug.stage) + w.lift, 3),
              );
            } else {
              expect(ball.height, lessThan(Ball.volleyHigh + 6));
            }
          };
          const throws = 36;
          var kicks = 0, back = 0;
          // A flying kick's only now and then on a hard throw: a few more
          // hard ones, till it's been seen.
          bool flown() => moves.contains('airKick');
          final flies = bug.stage.ballMoves.any((m) => m.airborne);
          var core = -1;
          for (var i = 0; i < throws || (flies && !flown() && i < 78); i++) {
            if (i == throws) core = touches.length;
            power = i < throws
                ? [0.0, 0.5, 1.0][i % 3]
                : [0.65, 0.8, 0.9][i % 3];
            final before = headed, thrownFrom = ball.at;
            expect(game.throwBall(power: power), isTrue);
            for (var t = 0.0; t < 20 && headed == before; t += dt) {
              game.update(dt);
              expect(game.rallier, isNotNull, reason: 'throw $i: it gave up');
            }
            expect(headed, before + 1, reason: 'throw $i');
            for (
              var t = 0.0;
              t < 10 && (!ball.catchable || ball.flying);
              t += dt
            ) {
              game.update(dt);
            }
            if (kickedFrom != null) {
              kicks++;
              if ((ball.at - thrownFrom).distance < 50) back++;
              kickedFrom = null;
            }
          }
          if (core < 0) core = touches.length;
          // Nearly all met on the move, not lying still (of the mixed
          // throws).
          final mixed = touches.take(core).toList();
          expect(mixed.length, greaterThan(throws * 0.75));
          final kinds = {for (final (_, t) in touches) t};
          expect(kinds.length, greaterThanOrEqualTo(2), reason: '$kinds');
          // Every move it has gets played: a baby kicks and smacks with its
          // tail.
          expect(
            moves.difference({'header'}),
            {for (final m in bug.stage.ballMoves) m.name}
                .difference({'header'}),
          );
          // Mostly it lands, and the bug runs to it and kicks it.
          final landed = mixed.where(
            (e) => e.$2 == BallTouch.bounce || e.$2 == BallTouch.roll,
          );
          expect(landed.length, greaterThan(mixed.length * 0.6));
          // Kicked, it comes back to where it was thrown from.
          expect(back, greaterThan(kicks * 0.7), reason: '$back of $kicks');
          // The harder, the likelier a header; at middling power, mostly
          // kicks on the ground.
          double w(BallTouch t, double p) => BallGame.touchWeight(t, p);
          expect(w(BallTouch.header, 1), greaterThan(w(BallTouch.header, 0.5)));
          expect(w(BallTouch.header, 0.5), greaterThan(w(BallTouch.header, 0)));
          expect(
            w(BallTouch.bounce, 0.5) + w(BallTouch.roll, 0.5),
            greaterThan(
              2 * (w(BallTouch.header, 0.5) + w(BallTouch.volley, 0.5)),
            ),
          );
        },
      );
    }

    TerrariumGame jarOf(List<int> stages, int seed) => TerrariumGame(
      content: testContent,
      plants: const [],
      nursery: Nursery([
        for (final (i, stage) in stages.indexed)
          Nursling(
            'ladybug',
            stage: stage,
            checkedAt: arrived,
            arrivedAt: arrived,
            name: 'Bug $i',
          ),
      ]),
      now: FakeClock(arrived).call,
      random: math.Random(seed),
    );

    for (final stages in [
      [1],
      [3],
      [1, 1],
    ]) {
      testWithGame<TerrariumGame>(
        'thrown again the moment it stops, a bug still looking at it is '
        'there in time (stages $stages)',
        () => jarOf(stages, 3),
        (game) async {
          await game.ready();
          game.giveBall();
          final ball = game.ball!;
          for (var t = 0.0; t < 3; t += dt) {
            game.update(dt);
          }
          var met = 0, back = false;
          game.onBallTouched = (_, _) => met++;
          game.onBallReturned = (_) => back = true;
          const throws = 16;
          for (var i = 0; i < throws; i++) {
            back = false;
            game.throwBall(power: [0.0, 0.3, 0.6, 1.0][i % 4]);
            for (var t = 0.0; t < 20 && !back; t += dt) {
              game.update(dt);
            }
            expect(back, isTrue, reason: 'throw $i');
            for (var t = 0.0; t < 12 && ball.moving; t += dt) {
              game.update(dt);
            }
          }
          expect(met, greaterThanOrEqualTo(throws - 1));
        },
      );
    }

    testWithGame<TerrariumGame>(
      'thrown while the only bug is flying, it goes after it once it lands',
      () => jarOf([3], 3),
      (game) async {
        await game.ready();
        game.giveBall();
        for (var t = 0.0; t < 3; t += dt) {
          game.update(dt);
        }
        final w = game.critterSprites.single.wander;
        w.flyTo(game.map.nodes.firstWhere((n) => n.id != w.node).id);
        game.update(dt);
        expect(w.flying, isTrue);
        var returns = 0;
        game.onBallReturned = (_) => returns++;
        expect(game.throwBall(), isTrue);
        expect(game.rallier, isNull);
        for (var t = 0.0; t < 40 && returns == 0; t += dt) {
          game.update(dt);
        }
        expect(returns, 1);
      },
    );

    testWithGame<TerrariumGame>(
      'pulled back further, it flies farther',
      () => TerrariumGame(
        content: testContent,
        plants: const [],
        nursery: Nursery([
          Nursling('ladybug', stage: 1, checkedAt: arrived, name: 'Dotty'),
        ]),
        now: FakeClock(arrived).call,
        random: math.Random(3),
      ),
      (game) async {
        await game.ready();
        game.giveBall();
        final ball = game.ball!;
        for (var t = 0.0; t < 3; t += dt) {
          game.update(dt);
        }
        final start = ball.at, fit = game.fit!;
        // Pulled [pull] screen pixels straight toward the front.
        double flown(double pull) {
          ball
            ..shoot(start, power: 0)
            ..update(5);
          while (ball.moving) {
            ball.update(dt);
          }
          var ticks = 0;
          game.onBallCharging = (_) => ticks++;
          final on = fit.toScreen(ball.middle);
          expect(game.ballHold(on), isTrue);
          // Holding it charges nothing by itself.
          for (var t = 0.0; t < 2; t += dt) {
            game.update(dt);
          }
          expect(ball.charge, 0);
          for (var d = 0.0; d <= pull; d += 5) {
            game.ballPullTo(on + Offset(0, d));
          }
          if (pull >= TerrariumGame.pullFull) {
            expect(ball.charge, 1);
            expect(ticks, greaterThan(2));
          }
          game.ballRelease();
          expect(ball.mode, BallMode.shot);
          while (ball.mode == BallMode.shot) {
            ball.update(dt);
          }
          return (ball.at - start).distance;
        }

        final quick = [for (var i = 0; i < 4; i++) flown(0)];
        final full = [
          for (var i = 0; i < 4; i++) flown(TerrariumGame.pullFull),
        ];
        double mean(List<double> xs) => xs.reduce((a, b) => a + b) / xs.length;
        expect(mean(full), greaterThan(mean(quick) + 100));
        for (final d in quick) {
          expect(d, lessThan(BallGame.reachOf(0) + BallGame.spread + 30));
          // Never a dribble: it lands beside a node at least that far.
          expect(d, greaterThan(BallGame.least - 30));
        }
      },
    );

    testWithGame<TerrariumGame>(
      'a bug off on a walk turns to go after it, and heads it from in front',
      () => TerrariumGame(
        content: testContent,
        plants: const [],
        nursery: Nursery([
          Nursling('ladybug', stage: 1, checkedAt: arrived, name: 'Dotty'),
        ]),
        now: FakeClock(arrived).call,
        random: math.Random(9),
      ),
      (game) async {
        await game.ready();
        final bug = game.critterSprites.single;
        game.giveBall();
        final ball = game.ball!;
        for (var t = 0.0; t < 3; t += dt) {
          game.update(dt);
        }
        // Send it off to the far side of the jar, then throw mid-walk.
        final w = bug.wander;
        final far = game.map.nodes.reduce(
          (a, b) => (a.at - w.at).distance > (b.at - w.at).distance ? a : b,
        );
        w.walkTo(far.id);
        for (var t = 0.0; t < 0.5; t += dt) {
          game.update(dt);
        }
        expect(w.travelling, isTrue);
        expect(game.throwBall(), isTrue);
        var returns = 0;
        Offset? headedFrom;
        game.onBallReturned = (_) {
          returns++;
          headedFrom = w.at;
        };
        for (var t = 0.0; t < 10 && returns == 0; t += dt) {
          game.update(dt);
        }
        expect(returns, 1, reason: 'it came straight for it');
        // The ball lay just in front of its face, not under it.
        final gap = (ball.at - headedFrom!).distance;
        expect(gap, greaterThan(bug.stage.frontReach));
        expect(gap, lessThan(bug.stage.frontReach + 2 * BallGame.reachSlack));
      },
    );

    TerrariumGame rallyGame(int seed) => TerrariumGame(
      content: testContent,
      plants: const [],
      nursery: Nursery([
        Nursling('ladybug', stage: 1, checkedAt: arrived, name: 'Dotty'),
      ]),
      now: FakeClock(arrived).call,
      random: math.Random(seed),
    );
    double cosOf(Offset a, Offset b) =>
        (a.dx * b.dx + a.dy * b.dy) / (a.distance * b.distance);

    testWithGame<TerrariumGame>(
      'a finger pulled back off the held ball aims it the other way: it '
      'lands by the spot that way',
      () => rallyGame(4),
      (game) async {
        await game.ready();
        game.giveBall();
        final ball = game.ball!;
        for (var t = 0.0; t < 3; t += dt) {
          game.update(dt);
        }
        final start = ball.at, fit = game.fit!;
        for (final way in const [Offset(1, 0), Offset(-1, 0)]) {
          ball
            ..shoot(start, power: 0)
            ..update(5);
          while (ball.moving) {
            ball.update(dt);
          }
          expect(game.ballHold(fit.toScreen(ball.middle)), isTrue);
          expect(game.ballAimSpot, isNull, reason: 'not aimed yet');
          // Pulled back the other way, about half way.
          game.ballPullTo(fit.toScreen(ball.middle) - way * 70);
          expect(ball.charge, closeTo(0.5, 0.01));
          final spot = game.ballAimSpot!;
          expect(cosOf(spot - start, way), greaterThan(0.8));
          game.ballRelease();
          expect(game.ballAimSpot, isNull);
          expect(ball.mode, BallMode.shot);
          // By the marked spot (beside it, for the bug to stand on it).
          expect((ball.to - spot).distance, lessThan(40));
          expect(cosOf(ball.to - start, way), greaterThan(0.7));
        }
        // Eased back onto it, it's neither aimed nor charged.
        ball
          ..shoot(start, power: 0)
          ..update(5);
        while (ball.moving) {
          ball.update(dt);
        }
        game.ballHold(fit.toScreen(ball.middle));
        game.ballPullTo(fit.toScreen(ball.middle) + const Offset(60, 0));
        expect(game.ballAim!.dx, closeTo(-1, 0.001), reason: 'the other way');
        game.ballPullTo(fit.toScreen(ball.middle));
        expect(game.ballAim, isNull);
        expect(ball.charge, 0);
      },
    );

    testWithGame<TerrariumGame>(
      'thrown without aiming it goes the bug\'s way, and the bug knocks '
      'it back to where it was thrown from',
      () => rallyGame(6),
      (game) async {
        await game.ready();
        final bug = game.critterSprites.single;
        game.giveBall();
        final ball = game.ball!;
        for (var t = 0.0; t < 3; t += dt) {
          game.update(dt);
        }
        var returns = 0;
        game.onBallReturned = (_) => returns++;
        for (var i = 0; i < 4; i++) {
          final from = ball.at, way = bug.wander.at - from;
          expect(game.throwBall(power: 0.2 + 0.2 * i), isTrue);
          if (way.distance >= 30) {
            expect(cosOf(ball.to - from, way), greaterThan(0.3), reason: '$i');
          }
          final had = returns;
          for (var t = 0.0; t < 14 && returns == had; t += dt) {
            game.update(dt);
          }
          expect(returns, had + 1);
          expect(
            (ball.to - from).distance,
            lessThan(BallGame.backSpread + 30),
            reason: 'throw $i came back',
          );
          for (var t = 0.0; t < 8 && ball.moving; t += dt) {
            game.update(dt);
          }
        }
      },
    );
  });
}

DateTime gardenTimeOf(TerrariumGame game) => game.gardenTime;
