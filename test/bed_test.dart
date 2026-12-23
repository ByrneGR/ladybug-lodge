import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 19, 9);

/// The bed: the jar's second thing, the one for Cozy, bought and built on
/// its plot. Bugs nap in it (`tuck_in_test.dart`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bed = testContent.thing('bed')!;
  final trampoline = testContent.thing('trampoline')!;

  Nursling baby({DateTime? checkedAt}) => Nursling(
    'ladybug',
    stage: 1,
    fedUntil: arrived.add(const Duration(hours: 4)),
    checkedAt: checkedAt ?? arrived,
    arrivedAt: arrived.subtract(const Duration(hours: 1)),
  );

  test('is a thing for Cozy, sold in the shop, that nobody bounces on', () {
    expect(bed.fills, Stat.cozy);
    expect(bed.price, greaterThan(trampoline.price!));
    expect(bed.bounces, isFalse);
    expect(bed.bounceHeight, 0);
    expect(trampoline.bounces, isTrue);
    expect(
      bed.frames,
      containsAll(['rest', 'build0', 'build1', 'build2', 'sheet']),
    );
    expect(bed.isBed, isTrue);
    expect(trampoline.isBed, isFalse);
    expect(bed.buildFrames, ['build0', 'build1', 'build2']);
    expect(bed.buildFrameAt(0), 'build0');
    expect(bed.buildFrameAt(1), 'rest');
  });

  test('a bug with a bed has one; one without wants one', () {
    final n = baby();
    final kinds = testContent.things;
    expect(
      statNote(Stat.cozy, n, null, kinds, arrived, have: [bed]),
      'Has a bed',
    );
    expect(statNote(Stat.cozy, n, null, kinds, arrived), 'Wants a bed');
    expect(
      statNote(Stat.cozy, n, null, kinds, arrived, building: bed),
      "Bed's being built",
    );
    // A bed says nothing about Happy.
    expect(
      statNote(Stat.happy, n, null, kinds, arrived, have: [bed]),
      'Wants a trampoline',
    );
  });

  test('a bed is saved with whose it is', () {
    final t = Thing('bed', plot: 'r3c1', owner: 1);
    expect(Thing.fromJson(t.toJson())!.owner, 1);
    expect(Thing.fromJson(Thing('bed', plot: 'r3c1').toJson())!.owner, isNull);
    expect(
      Thing.fromJson({'kind': 'bed', 'plot': 'r3c1', 'owner': -2})!.owner,
      isNull,
    );
  });

  group('in the jar', () {
    late FakeClock clock;

    TerrariumGame jar(Nursling n, List<Thing> things) {
      clock = FakeClock(arrived);
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        things: things,
        nursery: Nursery([n]),
        now: clock.call,
        random: math.Random(3),
      );
    }

    testWithGame<TerrariumGame>(
      'a bed isn\'t a trampoline: the baby still wants one, and never '
      'jumps on the bed',
      () => jar(baby(), [Thing('bed', plot: 'r3c1')]),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(game.thingSprites.single.kind, bed);
        expect(game.hasThing(bed), isTrue);
        expect(game.trampoline, isNull);
        // The baby needs Happy, which the bed doesn't fill.
        expect(game.bugWanting(trampoline), c);
        expect(game.bugWanting(bed), isNull);
        expect(game.bugWantingAThing, c);
        for (var i = 0; i < 10; i++) {
          await game.grow();
        }
        expect(c.wander.jumping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'with a bed and a trampoline, bugs jump on the trampoline',
      () => jar(baby(), [
        Thing('bed', plot: 'r3c1'),
        Thing('trampoline', plot: 'r3c3'),
      ]),
      (game) async {
        await game.ready();
        expect(game.trampoline!.kind, trampoline);
        expect(game.trampoline!.thing.plot, 'r3c3');
        expect(game.wantsAThing, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a bed alone gives no goes while the jar was closed, only naps',
      () => jar(baby(checkedAt: arrived.subtract(const Duration(days: 1))), [
        Thing('bed', plot: 'r3c1'),
      ]),
      (game) async {
        await game.ready();
        final n = game.nurslingOf(game.critterSprites.single)!;
        expect(n.stats.blocks(Stat.happy), 1);
        // A day away: at most a block of naps.
        expect(n.stats.blocks(Stat.cozy), 2);
      },
    );

    testWithGame<TerrariumGame>(
      'it\'s placed on a plot, and the carpenter ants build it',
      () => jar(baby(), const []),
      (game) async {
        await game.ready();
        final plot = game.openSpotsFor(bed).first;
        expect(await game.placeOn(bed, plot), isNull);
        expect(game.hasThing(bed), isTrue);
        expect(game.beingBuilt!.kind, bed);
        expect(game.carpenterAnts, isNotEmpty);
        clock.wind(bed.buildTime);
        game.update(1 / 30);
        expect(game.beingBuilt, isNull);
        expect(game.trampoline, isNull);
      },
    );

    TerrariumGame twoBugs(List<Thing> things) {
      clock = FakeClock(arrived);
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        things: things,
        nursery: Nursery([baby(), baby()]),
        now: clock.call,
        random: math.Random(3),
      );
    }

    testWithGame<TerrariumGame>(
      "a bed is one bug's: only its bug naps in it",
      () => twoBugs([Thing('bed', plot: 'r3c1', owner: 1)]),
      (game) async {
        await game.ready();
        final [first, second] = game.critterSprites;
        expect(game.bedOf(first), isNull);
        expect(game.bedOf(second)!.thing.plot, 'r3c1');
        expect(game.hasBed(first), isFalse);
        expect(game.bugsWithoutABed, [first]);
        for (var i = 0; i < 5 && game.sleeper == null; i++) {
          await game.grow();
        }
        expect(game.sleeper, second);
        expect(first.wander.tucking, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a bed is bought for a bug, till every bug has one',
      () => twoBugs(const []),
      (game) async {
        await game.ready();
        final [first, second] = game.critterSprites;
        expect(game.bugsWithoutABed, [first, second]);
        expect(game.whyNoBed, isNull);
        game.startPlanting('bed', owner: second);
        expect(game.placingFor, second);
        expect(await game.placeOn(bed, game.openSpotsFor(bed).first), isNull);
        expect(game.placingFor, isNull);
        expect(game.thingSprites.single.thing.owner, 1);
        expect(game.hasBed(second), isTrue);
        expect(game.bugsWithoutABed, [first]);
        game.startPlanting('bed', owner: first);
        expect(await game.placeOn(bed, game.openSpotsFor(bed).first), isNull);
        expect(game.bugsWithoutABed, isEmpty);
        expect(game.whyNoBed, 'Everyone has one');
      },
    );

    testWithGame<TerrariumGame>(
      "a bed saved with no bug is the first bug's without one",
      () => twoBugs([
        Thing('bed', plot: 'r3c1', owner: 0),
        Thing('bed', plot: 'r3c3'),
      ]),
      (game) async {
        await game.ready();
        final [_, second] = game.critterSprites;
        expect(game.bedOf(second)!.thing.plot, 'r3c3');
        expect(game.whyNoBed, 'Everyone has one');
      },
    );
  });
}
