import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/nectar_guide.dart';
import 'package:little_critters/scene/tap_hint.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();
  final fittonia = testContent.plant('fittonia');
  final last = fittonia.stages.length - 1;
  final refill = fittonia.nectar!.refillTime;
  DateTime at(Duration d) => planted.add(d);

  /// A grown fittonia, grown up long ago, its soil dry and no drop
  /// started (its nectar counted up to [planted]), or watered at
  /// [wateredAt] with its nectar counted from then.
  Plant grown({DateTime? wateredAt}) => Plant(
    'fittonia',
    plot: Garden.startingPlot,
    stage: last,
    plantedAt: planted.subtract(const Duration(days: 2)),
    growth: fittonia.growthTo(last),
    wateredAt: wateredAt ?? planted.subtract(const Duration(days: 1)),
    nectarAt: wateredAt ?? planted,
    tidyAt: planted,
    // Misted, so it makes nectar.
    mistedAt: planted.subtract(const Duration(hours: 1)),
  );

  test('every kind of plant makes nectar', () {
    for (final kind in testContent.plants) {
      expect(kind.nectar, isNotNull, reason: kind.id);
      expect(kind.nectar!.refillTime, greaterThan(Duration.zero));
    }
  });

  group('a grown plant', () {
    test('makes none on dry soil, and wants water for it', () {
      final p = grown();
      expect(p.nectarReady(fittonia, at(const Duration(days: 3))), isFalse);
      expect(p.wantsNectar(fittonia, planted), isTrue);
      expect(p.canWater(fittonia, planted), isTrue);
      expect(p.needsGrowing(fittonia, planted), isFalse);
    });

    test('makes a drop over its wet time, holds one, and needs no water '
        'till it is picked', () {
      final p = grown().watered(fittonia, planted);
      expect(refill, lessThan(fittonia.wetTime));
      expect(p.nectarReady(fittonia, at(refill * 0.5)), isFalse);
      expect(p.nectarIn(fittonia, at(refill * 0.5)), refill * 0.5);
      expect(p.nectarReady(fittonia, at(refill)), isTrue);
      // Dry again, still holding its one drop: no water wanted.
      final dry = at(fittonia.wetTime + const Duration(hours: 1));
      expect(p.dryIn(fittonia, dry), isNull);
      expect(p.nectarReady(fittonia, dry), isTrue);
      expect(p.canWater(fittonia, dry), isFalse);
      // Picked, it wants water for the next.
      final picked = p.picked(fittonia, dry);
      expect(picked.nectarReady(fittonia, dry), isFalse);
      expect(picked.canWater(fittonia, dry), isTrue);
    });

    test('picked while wet, the rest of that wetness fills the next', () {
      final p = grown().watered(fittonia, planted).picked(fittonia, at(refill));
      expect(p.nectarReady(fittonia, at(refill * 2)), isTrue);
    });

    test('keeps what a watering made when it is watered again', () {
      final half = refill * 0.5;
      // Wet for half a drop, then dry a long while, then watered again.
      final p = grown().watered(fittonia, planted);
      final again = at(fittonia.wetTime + const Duration(hours: 1));
      final cut = Plant(
        p.type,
        plot: p.plot,
        stage: p.stage,
        plantedAt: p.plantedAt,
        growth: p.growth,
        wateredAt: p.wateredAt,
        nectarAt: planted.add(fittonia.wetTime - half),
        mistedAt: p.mistedAt,
      );
      final w = cut.watered(fittonia, again);
      expect(w.nectarWet, half);
      expect(w.nectarReady(fittonia, again.add(half)), isTrue);
      expect(
        w.nectarReady(fittonia, again.add(half - const Duration(minutes: 1))),
        isFalse,
      );
    });

    test('a growing one makes none', () {
      const sprout = Plant('fittonia', plot: 'r3c2');
      expect(sprout.nectarWetAt(fittonia, planted), isNull);
      expect(sprout.wantsNectar(fittonia, planted), isFalse);
    });

    test('its nectar is saved', () {
      final p = grown().watered(fittonia, planted);
      final back = Garden.fromJson(Garden([p]).toJson())!.plants.single;
      expect(back.nectarAt, p.nectarAt);
      expect(back.nectarWet, p.nectarWet);
      final picked = p.picked(fittonia, at(refill));
      final again = Garden.fromJson(Garden([picked]).toJson())!.plants.single;
      expect(again.nectarAt, at(refill));
      expect(again.nectarReady(fittonia, at(refill)), isFalse);
    });

    test('its card says how its nectar is coming', () {
      expect(soilNote(fittonia, grown(), planted), 'Needs water for nectar');
      final wet = grown().watered(fittonia, planted);
      expect(soilNote(fittonia, wet, planted), 'Wet · Nectar in 30m');
      expect(soilNote(fittonia, wet, at(refill)), 'Nectar ready · Tap to pick');
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Garden> saved;
    TerrariumGame jar(List<Plant> plants, {int nectar = 0}) {
      clock = FakeClock(planted);
      saved = [];
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: plants,
        now: clock.call,
        onGardenChanged: saved.add,
        wallet: Wallet(0, nectar: nectar),
      );
    }

    testWithGame<TerrariumGame>(
      'a ready drop shows over the plant, and a tap on it picks it into '
      'the jar',
      () => jar([grown(wateredAt: planted.subtract(refill))]),
      (game) async {
        await game.ready();
        final drops = game.nectarDrops();
        expect(drops, hasLength(1));
        final sprite = drops.single.sprite;
        expect(drops.single.at.dy, lessThan(game.topOf(sprite).dy));
        expect(game.nectarAt(drops.single.at), sprite);
        final finger = game.tapHintAt(JarSpot.nectar)!;
        expect(game.nectarAt(finger), sprite, reason: 'the nudge taps it');
        expect(game.nectarRoom, isTrue);
        expect(game.pickNectar(sprite), NectarPick.picked);
        expect(game.wallet!.nectar, 1);
        expect(game.nectarDrops(), isEmpty);
        expect(saved.last.plants.single.nectarAt, planted);
        expect(game.anyToWater, isFalse, reason: 'its soil is still wet');
      },
    );

    testWithGame<TerrariumGame>(
      'a full jar leaves the drop on the plant',
      () => jar([
        grown(wateredAt: planted.subtract(refill)),
      ], nectar: Wallet.nectarMost),
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(game.nectarRoom, isFalse);
        expect(game.pickNectar(sprite), NectarPick.full);
        expect(game.nectarDrops(), hasLength(1));
        expect(game.wallet!.nectar, Wallet.nectarMost);
      },
    );

    testWithGame<TerrariumGame>(
      'watering a whole grown plant makes nectar',
      () => jar([grown()]),
      (game) async {
        await game.ready();
        expect(game.anyToWater, isTrue);
        game.startWatering();
        final tap = game.wateringTapAt(game.plantSprites.single.foot);
        expect(tap.kind, WateringTapKind.watered);
        expect(tap.note, 'Fittonia · Making nectar');
        clock.wind(refill);
        expect(game.nectarDrops(), hasLength(1));
      },
    );
  });
}
