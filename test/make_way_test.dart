import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

PlantType get fern => testContent.plant('fern');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A grown fern on [plot], seen as grown.
  Plant grown(String plot) {
    final last = fern.stages.length - 1;
    return Plant(
      'fern',
      plot: plot,
      plantedAt: planted,
      stage: last,
      growth: fern.growthTo(last),
      seen: fern.growthTo(last),
    );
  }

  // A fern behind that grew a stage while the jar was closed, so it plays
  // as the jar opens.
  final growing = Plant(
    'fern',
    plot: 'r5c2',
    plantedAt: planted,
    growth: fern.growthTo(1),
    seen: Duration.zero,
  );

  TerrariumGame jar({bool reduce = false}) => TerrariumGame(
    critters: const [],
    content: testContent,
    plants: [growing, grown('r6c2'), grown('r5c1'), grown('r6c4')],
    now: FakeClock(planted).call,
  )..reduceMotion = reduce;

  PlantSprite on(TerrariumGame game, String plot) =>
      game.plantSprites.singleWhere((s) => s.plant.plot == plot);

  testWithGame<TerrariumGame>(
    'plants in front of a growing one bend aside and let it be seen',
    jar,
    (game) async {
      await game.ready();
      final front = on(game, 'r6c2');
      final beside = on(game, 'r5c1');
      final far = on(game, 'r6c4');
      final grower = on(game, 'r5c2');
      // Not yet: it waits a beat before it grows.
      game.update(0.1);
      expect(front.makesWay, 0);
      var most = 0.0;
      var faintest = 1.0;
      for (var i = 0; i < 600 && grower.gliding; i++) {
        game.update(1 / 30);
        most = front.aside < most ? front.aside : most;
        faintest = front.opacity < faintest ? front.opacity : faintest;
      }
      expect(grower.stage, 1);
      // The one in front, left of it, leans away to the left, see-through.
      expect(most, lessThan(-PlantSprite.makeWayLean * 0.8));
      expect(faintest, closeTo(PlantSprite.makeWayOpacity, 0.01));
      // Plants along its row or off to the side stay put.
      expect(beside.aside, 0);
      expect(far.aside, 0);
      expect(beside.opacity, 1);
      // Done, it springs back and fills in again.
      for (var i = 0; i < 150; i++) {
        game.update(1 / 30);
      }
      expect(front.makesWay, 0);
      expect(front.aside.abs(), lessThan(0.1));
      expect(front.opacity, 1);
    },
  );

  testWithGame<TerrariumGame>(
    'with Reduce Motion nothing bends aside',
    () => jar(reduce: true),
    (game) async {
      await game.ready();
      for (var i = 0; i < 60; i++) {
        game.update(1 / 30);
      }
      final front = on(game, 'r6c2');
      expect(front.aside, 0);
      expect(front.opacity, 1);
    },
  );
}
