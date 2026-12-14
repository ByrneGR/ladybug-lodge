import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

/// The bank: dewdrops earned by caring for the jar and spent in the shop.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the wallet', () {
    test('reads what it can, and never throws', () {
      expect(Wallet.fromJson({'dew': 12}), const Wallet(12));
      expect(Wallet.fromJson({'dew': 3.7}), const Wallet(3));
      for (final bad in [
        <String, Object?>{},
        {'dew': -1},
        {'dew': 'lots'},
        {'dew': double.nan},
      ]) {
        expect(Wallet.fromJson(bad), isNull, reason: '$bad');
      }
      final w = Wallet.fromJson(const Wallet(9).toJson());
      expect(w, const Wallet(9));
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

    test("pace the first session: the fittonia by 2:30, a second fern by "
        '7:00, and an egg is a longer goal', () {
      // What the first ten minutes pay, as in docs/money-plan.md.
      final byFittonia =
          Wallet.startingDew +
          2 * Earning.water.dew +
          Earning.hatch.dew +
          Earning.feed.dew +
          Garden.startingLitter.length * Earning.raked.dew +
          Earning.stage.dew;
      expect(byFittonia, greaterThanOrEqualTo(fittonia.price!));
      expect(
        Wallet.startingDew,
        lessThan(fittonia.price!),
        reason: 'the first plant is earned, not given',
      );
      final bySecondFern =
          byFittonia -
          fittonia.price! +
          Earning.water.dew +
          Earning.sprout.dew +
          5 * Earning.water.dew +
          2 * Earning.stage.dew;
      expect(bySecondFern, greaterThanOrEqualTo(fern.price! - 1));
      expect(ladybug.price!, greaterThan(2 * fern.price!));
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Wallet> saved;
    late List<Earning> earned;

    TerrariumGame jar({int dew = 30, bool money = true, Nursery? nursery}) {
      clock = FakeClock(planted);
      saved = [];
      earned = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [Plant('fern', plot: Garden.startingPlot, plantedAt: planted)],
        nursery: nursery,
        now: clock.call,
        wallet: money ? Wallet(dew) : null,
        onWalletChanged: saved.add,
        onEarned: (e, _) => earned.add(e),
      );
    }

    testWithGame<TerrariumGame>('watering pays a dewdrop, and is saved', jar, (
      game,
    ) async {
      await game.ready();
      game.startWatering();
      game.water(game.plantSprites.single);
      expect(earned, [Earning.water]);
      expect(game.wallet, const Wallet(31));
      expect(saved.last, const Wallet(31));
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
        expect(game.wallet, const Wallet(18));
        expect(await game.plantOn(fittonia, plot, sow: true), isNull);
        expect(game.plants, hasLength(2));
        expect(game.wallet, Wallet(18 - fittonia.price!));
        expect(saved.last, game.wallet);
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
        expect(game.wallet, Wallet(70 - ladybug.price!));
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
