import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/sowing_sprite.dart';
import 'package:little_critters/scene/sprout_burst.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/sowing.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.planter;
  final bed = map.bed;
  final fern = testContent.plant('fern');
  final fittonia = testContent.plant('fittonia');

  // A plot in a terrace's back row, and the two in front of it (one row
  // forward, half a plot to either side).
  const back = 'r3c2', frontLeft = 'r4c1', frontRight = 'r4c2';

  test('the fittonia is a low mound under the fern', () {
    expect(fittonia.name, 'Fittonia');
    expect(fittonia.stages.map((s) => s.sprite), [
      'plants/fittonia_sprout.png',
      'plants/fittonia_pair.png',
      'plants/fittonia_mound.png',
      'plants/fittonia_grown.png',
    ]);
    expect(fittonia.growFrames, 48);
    // Quicker than the fern: it's thirsty.
    expect(
      fittonia.growthTo(fittonia.stages.length - 1),
      lessThan(fern.growthTo(fern.stages.length - 1)),
    );
    expect(fittonia.height, lessThan(fern.height));
    expect(fittonia.size.width, lessThan(fern.size.width));
    // Wider than its soil patch, so it spills over it like a clump.
    expect(fittonia.size.width, greaterThan(MossBed.plotWidth));
    for (final p in bed.plots) {
      expect(fittonia.height, lessThanOrEqualTo(p.maxHeight), reason: p.id);
    }
  });

  group('crowding', () {
    double hidden(PlantType front, String ahead, PlantType behind, String at) =>
        MossBed.hiddenShare(front, bed.plot(ahead), behind, bed.plot(at));

    test('a fern in front of a fern hides about a third: layered', () {
      expect(hidden(fern, frontLeft, fern, back), closeTo(0.34, 0.02));
      // The top terrace's rows are closer: a little more, still allowed,
      // as the ferns are as tall as each other.
      expect(hidden(fern, 'r2c1', fern, 'r1c1'), closeTo(0.38, 0.02));
      expect(
        bed.whyNot(fern, 'r2c1', {'r1c1'}, growing: {'r1c1': fern}),
        isNull,
      );
    });

    test('a fern in front of a fittonia hides too much of it', () {
      expect(
        hidden(fern, frontLeft, fittonia, back),
        greaterThan(MossBed.maxHidden),
      );
    });

    test('a fittonia in front of anything hides under a third of it', () {
      for (final behind in [fern, fittonia]) {
        expect(
          hidden(fittonia, frontRight, behind, back),
          lessThan(0.3),
          reason: behind.id,
        );
      }
    });

    test('plants side by side, or on other terraces, hide nothing', () {
      expect(hidden(fern, 'r4c2', fern, 'r4c1'), 0, reason: 'one row');
      expect(hidden(fern, 'r3c2', fittonia, 'r2c1'), 0, reason: 'a terrace up');
      expect(hidden(fern, back, fittonia, frontLeft), 0, reason: 'behind it');
    });

    test('it says why, both ways', () {
      expect(
        bed.whyNot(fern, frontLeft, {back}, growing: {back: fittonia}),
        "It'd hide the plant behind it",
      );
      expect(
        bed.whyNot(fittonia, back, {frontLeft}, growing: {frontLeft: fern}),
        'The plant in front would hide it',
      );
      expect(
        bed.whyNot(fittonia, frontLeft, {back}, growing: {back: fern}),
        isNull,
      );
      // Left out, as when loading a save, nothing is crowded.
      expect(bed.whyNot(fern, frontLeft, {back}), isNull);
    });

    test('the planter still fills with ferns, or fittonias, or both', () {
      // Each terrace's back row (r1, r3, r5): ferns behind, fittonias in
      // front.
      PlantType mixed(Plot p) =>
          const {'r1', 'r3', 'r5'}.contains(p.id.split('c').first)
          ? fern
          : fittonia;
      for (final kindOf in <PlantType Function(Plot)>[
        (_) => fern,
        (_) => fittonia,
        mixed,
      ]) {
        final growing = <String, PlantType>{};
        // Planted back to front, then front to back: either way, it fits.
        for (final order in [1, -1]) {
          growing.clear();
          final plots = [...bed.plots]
            ..sort((a, b) => order * a.foot.dy.compareTo(b.foot.dy));
          for (final p in plots) {
            final kind = kindOf(p);
            expect(
              bed.whyNot(kind, p.id, growing.keys.toSet(), growing: growing),
              isNull,
              reason: '${kind.id} on ${p.id}',
            );
            growing[p.id] = kind;
          }
          expect(growing, hasLength(bed.plots.length));
        }
      }
    });
  });

  group('in the jar', () {
    late FakeClock clock;

    TerrariumGame jar(List<Plant> plants) {
      clock = FakeClock(planted);
      return TerrariumGame(
        map: map,
        content: testContent,
        critters: const [],
        plants: plants,
        now: clock.call,
        withLitter: false,
      );
    }

    testWithGame<TerrariumGame>(
      'a fittonia goes in front of a fern; a fern not in front of a fittonia',
      () => jar([
        const Plant('fern', plot: back, stage: 4),
        const Plant('fittonia', plot: 'r3c1'),
      ]),
      (game) async {
        await game.ready();
        expect(game.openSpotsFor(fittonia), contains(frontRight));
        expect(await game.plantOn(fittonia, frontRight), isNull);
        await game.ready();
        final sprite = game.plantOnPlot(frontRight)!;
        expect(sprite.plant.type, 'fittonia');
        expect(sprite.stage, 0, reason: 'a sprout');

        // In front of the fittonia on r3c1, a fern would hide it.
        expect(game.openSpotsFor(fern), isNot(contains(frontLeft)));
        game.startPlanting('fern');
        await game.ready();
        final guide = game.world.children.whereType<PlantingGuide>().single;
        expect(guide.looks[frontLeft], PlotLook.tooTall);
        final tap = await game.plantingTapAt(game.map.bed.footOf(frontLeft));
        expect(tap.why, "It'd hide the plant behind it");
        expect(await game.plantOn(fern, frontLeft), isNotNull);
      },
    );

    testWithGame<TerrariumGame>(
      'a fittonia is sown, and sprouts at its first watering',
      () => jar([const Plant('fern', plot: Garden.startingPlot, stage: 4)]),
      (game) async {
        void run(double seconds) {
          for (var t = 0.0; t < seconds; t += 0.05) {
            game.update(0.05);
          }
        }

        await game.ready();
        const plot = 'r5c1';
        expect(await game.plantOn(fittonia, plot, sow: true), isNull);
        await game.ready();
        final seed = game.plantOnPlot(plot)!;
        game.startSowing(seed);
        await game.ready();
        for (var i = 0; i < Sowing.taps; i++) {
          game.sowTapAt(game.map.bed.footOf(plot));
          run(0.55);
        }
        run(3.5);
        await game.ready();
        expect(seed.plant.sown, isTrue);
        // A tap with the can wakes it.
        game.startWatering();
        await game.ready();
        final tap = game.wateringTapAt(
          game.map.bed.footOf(plot).translate(0, -2),
        );
        expect(tap.kind, isNot(WateringTapKind.grown));
        run(Sprouting.end + SowingSprite.packetOut + 0.2);
        await game.ready();
        expect(seed.plant.isSeed, isFalse);
        expect(seed.sprouting, isFalse);
        expect(seed.stage, 0);
        expect(game.world.children.whereType<SowingSprite>(), isEmpty);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
}
