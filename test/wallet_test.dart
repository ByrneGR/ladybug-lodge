import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

/// The bank: dewdrops earned by caring for the jar and spent in the shop.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the wallet', () {
    test('reads what it can, and never throws', () {
      // Saved before the nectar jar: the starting drops, so a baby
      // already in the jar can be fed.
      expect(
        Wallet.fromJson({'dew': 12}),
        const Wallet(12, nectar: Wallet.startingNectar),
      );
      expect(
        Wallet.fromJson({'dew': 3.7, 'nectar': 2}),
        const Wallet(3, nectar: 2),
      );
      expect(Wallet.fromJson({'dew': 1, 'nectar': 0}), const Wallet(1));
      expect(
        Wallet.fromJson({'dew': 1, 'nectar': 99}),
        const Wallet(1, nectar: Wallet.nectarMost),
      );
      expect(
        Wallet.fromJson({'dew': 1, 'nectar': 'lots'}),
        const Wallet(1, nectar: Wallet.startingNectar),
      );
      for (final bad in [
        <String, Object?>{},
        {'dew': -1},
        {'dew': 'lots'},
        {'dew': double.nan},
      ]) {
        expect(Wallet.fromJson(bad), isNull, reason: '$bad');
      }
      final w = Wallet.fromJson(const Wallet(9, nectar: 4).toJson());
      expect(w, const Wallet(9, nectar: 4));
    });

    test('nectar is a drop a sip, never below none or over the cap', () {
      const w = Wallet(5, nectar: 1);
      expect(w.sipped(), const Wallet(5));
      expect(w.sipped()!.sipped(), isNull);
      expect(w.withNectar(3), const Wallet(5, nectar: 4));
      expect(w.withNectar(99).nectar, Wallet.nectarMost);
      expect(w.earned(2).nectar, 1, reason: 'dew and nectar apart');
      expect(w.spent(5), const Wallet(0, nectar: 1));
    });

    test('trickles in while away, one every ten minutes, up to a cap', () {
      final t = DateTime.utc(2026, 12, 13, 9);
      final w = Wallet(4, paidUntil: t);
      final hour = w.awayUntil(t.add(const Duration(minutes: 65)));
      expect(hour.dew, 6);
      expect(hour.wallet.dew, 10);
      expect(
        hour.wallet.paidUntil,
        t.add(const Duration(hours: 1)),
        reason: 'the five minutes over count toward the next',
      );
      final week = w.awayUntil(t.add(const Duration(days: 7)));
      expect(week.dew, Wallet.awayMost.inMinutes ~/ Wallet.awayEvery.inMinutes);
      expect(week.wallet.paidUntil, t.add(const Duration(days: 7)));
      // A first opening, or a clock set back, pays nothing.
      expect(const Wallet(4).awayUntil(t).dew, 0);
      expect(const Wallet(4).awayUntil(t).wallet.paidUntil, t);
      expect(w.awayUntil(t.subtract(const Duration(hours: 3))).dew, 0);
      // It's saved.
      expect(Wallet.fromJson(w.toJson()), w);
    });

    test('earns, and spends only what it has', () {
      const w = Wallet(10);
      expect(w.earned(3), const Wallet(13));
      expect(w.spent(10), const Wallet(0));
      expect(w.spent(11), isNull);
      expect(w.shortOf(15), 5);
      expect(w.shortOf(4), 0);
      expect(Wallet.needMore(1), 'Need 1 more dewdrop');
      expect(Wallet.needMore(5), 'Need 5 more dewdrops');
    });
  });

  group('prices', () {
    final fern = testContent.plant('fern');
    final fittonia = testContent.plant('fittonia');
    final ladybug = testContent.critter('ladybug');

    test('every plant and bug in the shop has one', () {
      for (final p in testContent.plants) {
        expect(p.price, isNotNull, reason: p.id);
      }
      expect(ladybug.price, isNotNull);
    });

    test('a first jar can buy either seed at once, and the other soon, '
        'but an egg is saved up for', () {
      for (final p in [fern, fittonia]) {
        expect(
          Wallet.startingDew,
          greaterThanOrEqualTo(p.price!),
          reason: p.id,
        );
      }
      // The fittonia first, then what the first three minutes pay and the
      // trickle while the jar is open (no raking: the moss starts bare).
      int trickle(int seconds) => seconds ~/ Wallet.openEvery.inSeconds;
      final byThree =
          Wallet.startingDew -
          fittonia.price! +
          trickle(180) +
          2 * Earning.water.dew +
          Earning.hatch.dew +
          Earning.feed.dew +
          Earning.stage.dew;
      expect(byThree, greaterThanOrEqualTo(fern.price!));
      expect(
        Wallet.startingDew,
        lessThan(ladybug.price! ~/ 2),
        reason: 'a second bug is earned, not given',
      );
      expect(ladybug.price!, greaterThan(2 * fern.price!));
    });

    test('a first jar has nectar for two babies\' sips', () {
      final sips = testContent.critter('ladybug').stages[1].sips;
      expect(Wallet.startingNectar, greaterThanOrEqualTo(2 * sips));
      expect(Wallet.startingNectar, lessThanOrEqualTo(Wallet.nectarMost));
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Wallet> saved;
    late List<Earning> earned;

    TerrariumGame jar({
      int dew = 30,
      bool money = true,
      Nursery? nursery,
      DateTime? paidUntil,
    }) {
      clock = FakeClock(planted);
      saved = [];
      earned = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [Plant('fern', plot: Garden.startingPlot, plantedAt: planted)],
        nursery: nursery,
        now: clock.call,
        wallet: money ? Wallet(dew, paidUntil: paidUntil) : null,
        onWalletChanged: saved.add,
        onEarned: (e, _, _) => earned.add(e),
      );
    }

    testWithGame<TerrariumGame>(
      'the ball is bought: it drops in, once, if the bank can pay',
      () => jar(dew: Ball.price - 1),
      (game) async {
        await game.ready();
        expect(game.buyBall(), Wallet.needMore(1));
        expect(game.ball, isNull);
        expect(game.droppingBall, isFalse);
        game.giveBall();
        expect(game.buyBall(), 'In the jar', reason: 'one to a jar');
      },
    );

    testWithGame<TerrariumGame>(
      'buying the ball picks a plot, then a tap there drops it in and takes '
      'its price',
      jar,
      (game) async {
        await game.ready();
        expect(game.buyBall(), isNull);
        expect(game.droppingBall, isTrue);
        expect(game.ball, isNull, reason: 'not till a spot is picked');
        expect(game.wallet!.dew, 30, reason: 'not paid for yet');
        final bed = game.map.bed;
        // A plot a plant stands on won't do.
        final taken = await game.plantingTapAt(bed.footOf(Garden.startingPlot));
        expect(taken.kind, PlantingTapKind.refused);
        final open = bed.plots.firstWhere(
          (p) => !game.takenPlots.contains(p.id),
        );
        final pick = await game.plantingTapAt(open.foot);
        expect(pick.kind, PlantingTapKind.picked);
        expect(game.plantingPick, open.id);
        expect(game.ball, isNull);
        final drop = await game.plantingTapAt(open.foot);
        expect(drop.kind, PlantingTapKind.planted);
        expect(game.droppingBall, isFalse);
        final ball = game.ball!;
        expect(ball.at, open.foot);
        expect(ball.height, Ball.dropHeight, reason: 'let go from up high');
        expect(game.wallet!.dew, 30 - Ball.price);
        expect(saved.last.dew, 30 - Ball.price);
      },
    );

    testWithGame<TerrariumGame>(
      'putting the ball away before it drops costs nothing',
      jar,
      (game) async {
        await game.ready();
        game.buyBall();
        game.stopPlanting();
        expect(game.droppingBall, isFalse);
        expect(game.ball, isNull);
        expect(game.wallet!.dew, 30);
      },
    );

    testWithGame<TerrariumGame>('watering pays a dewdrop, and is saved', jar, (
      game,
    ) async {
      await game.ready();
      game.startWatering();
      game.water(game.plantSprites.single);
      expect(earned, [Earning.water]);
      expect(game.wallet!.dew, 31);
      expect(saved.last.dew, 31);
    });

    testWithGame<TerrariumGame>(
      'a seed is paid for as it is sown, and refused when the bank is short',
      () => jar(dew: 18),
      (game) async {
        await game.ready();
        final fern = game.content.plant('fern');
        final fittonia = game.content.plant('fittonia');
        final plot = game.openSpotsFor(fittonia).first;
        expect(
          await game.plantOn(fern, plot, sow: true),
          Wallet.needMore(fern.price! - 18),
        );
        expect(game.plants, hasLength(1), reason: 'nothing planted');
        expect(game.wallet!.dew, 18);
        expect(await game.plantOn(fittonia, plot, sow: true), isNull);
        expect(game.plants, hasLength(2));
        expect(game.wallet!.dew, 18 - fittonia.price!);
        expect(saved.last, game.wallet);
      },
    );

    testWithGame<TerrariumGame>('a collected milestone pays its dew', jar, (
      game,
    ) async {
      await game.ready();
      game.rewardMilestone(Milestone.hatch.dew, Offset.zero);
      expect(earned, [Earning.milestone]);
      expect(game.wallet!.dew, 30 + Milestone.hatch.dew);
      expect(saved.last, game.wallet);
    });

    testWithGame<TerrariumGame>(
      'opening pays what trickled in while away',
      () => jar(
        dew: 10,
        paidUntil: planted.subtract(const Duration(minutes: 30)),
      ),
      (game) async {
        await game.ready();
        expect(earned, [Earning.away]);
        expect(game.wallet!.dew, 13);
        expect(saved.last.paidUntil, planted.toUtc());
      },
    );

    testWithGame<TerrariumGame>(
      'while the jar is open a dewdrop trickles in every 20 seconds, at '
      'any play speed',
      () => jar(dew: 10)..playRate = 10,
      (game) async {
        await game.ready();
        earned.clear();
        for (var t = 0.0; t < 61; t += 0.5) {
          game.update(0.5);
        }
        expect(earned, List.filled(3, Earning.trickle));
        expect(game.wallet!.dew, 13);
        // A long gap in frames (the app in the background) isn't paid as
        // if open.
        game.update(600);
        expect(game.wallet!.dew, 13);
      },
    );

    testWithGame<TerrariumGame>(
      'a jar with no money neither pays nor charges',
      () => jar(money: false),
      (game) async {
        await game.ready();
        final fern = game.content.plant('fern');
        final plot = game.openSpotsFor(fern).first;
        expect(await game.plantOn(fern, plot, sow: true), isNull);
        game.water(game.plantSprites.first);
        expect(game.wallet, isNull);
        expect(earned, isEmpty);
        expect(game.canAfford(1000), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'an egg bought arrives in the jar, away from the other bugs',
      () => jar(dew: 70, nursery: Nursery.starting(planted)),
      (game) async {
        await game.ready();
        final ladybug = game.content.critter('ladybug');
        expect(game.critterSprites, hasLength(1));
        expect(await game.buyEgg(ladybug), isNull);
        await game.ready();
        expect(game.critterSprites, hasLength(2));
        expect(game.critterSprites.last.egg, isNotNull, reason: 'an egg');
        expect(game.nursery!.critters, hasLength(2));
        expect(game.wallet!.dew, 70 - ladybug.price!);
        final first = game.critterSprites.first.at;
        final egg = game.critterSprites.last.at;
        expect((egg - first).distance, greaterThan(40));
        expect(
          await game.buyEgg(ladybug),
          Wallet.needMore(ladybug.price! - 10),
        );
        expect(game.critterSprites, hasLength(2));
      },
    );
  });
}
