import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/ball.dart';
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
    test('nectar and misting are shelved in the game', () {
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
      expect(grown.canMist(fittonia, arrived), isFalse);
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
        'back in minutes', () {
      var grow = Duration.zero;
      for (final s in fittonia.stages) {
        grow += s.growTime ?? Duration.zero;
      }
      expect(grow.inSeconds, closeTo(240, 2));
      expect(fittonia.bites!.perSide * 2, 4);
      expect(fittonia.bites!.regrowTime.inMinutes, lessThanOrEqualTo(2));
      expect(
        testContent.plant('fern').bites!.regrowTime,
        greaterThan(fittonia.bites!.regrowTime),
      );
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
    test('rolls to a stop, and never off the moss', () {
      final y = (MossEdges.back + MossEdges.front) / 2;
      final mid = (MossEdges.leftAt(y) + MossEdges.rightAt(y)) / 2;
      final ball = Ball(Offset(mid, y))..flick(const Offset(900, 40));
      expect(ball.velocity.distance, closeTo(Ball.fastest, 1e-6));
      var bounced = false;
      for (var t = 0.0; t < 10; t += dt) {
        bounced = ball.update(dt) || bounced;
        expect(MossEdges.contains(ball.at), isTrue, reason: 'at ${ball.at}');
      }
      expect(bounced, isTrue, reason: 'it hit the side');
      expect(ball.moving, isFalse);
    });

    test('bounces off a plant\'s stems', () {
      final y = (MossEdges.back + MossEdges.front) / 2;
      final mid = (MossEdges.leftAt(y) + MossEdges.rightAt(y)) / 2;
      final plant = Offset(mid + 30, y);
      final ball = Ball(Offset(mid, y))..flick(const Offset(120, 0));
      for (var t = 0.0; t < 3; t += dt) {
        ball.update(dt, plants: [plant]);
        expect(
          (ball.at - plant).distance,
          greaterThanOrEqualTo(Ball.plantReach - 0.01),
        );
      }
    });

    test('a nudge sends it about as far as it means to', () {
      final y = (MossEdges.back + MossEdges.front) / 2;
      final mid = (MossEdges.leftAt(y) + MossEdges.rightAt(y)) / 2;
      final ball = Ball(Offset(mid, y));
      final to = Offset(mid + 60, y);
      ball.nudge(
        Offset(mid - 10, y),
        toward: to,
        speed: 60 * Ball.friction + Ball.stopSpeed,
        up: 0,
        wobble: 0,
      );
      for (var t = 0.0; t < 10; t += dt) {
        ball.update(dt);
      }
      expect((ball.at - to).distance, lessThan(8));
    });

    late FakeClock clock;
    final saved = <Nursery>[];
    final gardens = <Garden>[];
    testWithGame<TerrariumGame>(
      'a baby chases it, nudges it, and a game makes it happier',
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
        // Rest it by the bug, then flick it gently.
        ball
          ..height = 0
          ..rise = 0
          ..at = bug.at + const Offset(12, 0);
        var games = 0, nudges = 0;
        game.onBallGame = (_) => games++;
        game.onBallNudged = (_) => nudges++;
        game.flickBall(const Offset(20, 0));
        for (var t = 0.0; t < 90 && games == 0; t += dt) {
          game.update(dt);
        }
        expect(nudges, BallGame.nudges);
        expect(games, 1);
        expect(saved.last.critters.single.stats.blocks(Stat.happy), 2);
        expect(
          saved.last.critters.single.rested(gardenTimeOf(game), BallGame.rest),
          isFalse,
          reason: 'it rests before the next game',
        );
      },
    );
  });
}

DateTime gardenTimeOf(TerrariumGame game) => game.gardenTime;
