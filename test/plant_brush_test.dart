import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

PlantType get fern => testContent.plant('fern');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final last = fern.stages.length - 1;
  // A grown fern just right of where the bug crosses its row.
  final grown = Plant(
    'fern',
    plot: 'r6c2',
    plantedAt: planted,
    stage: last,
    growth: fern.growthTo(last),
    seen: fern.growthTo(last),
  );

  TerrariumGame jar({bool reduce = false}) => TerrariumGame(
    critters: const [Critter('ladybug', node: 'lowLaneWest')],
    content: testContent,
    plants: [grown],
    now: FakeClock(planted).call,
  )..reduceMotion = reduce;

  testWithGame<TerrariumGame>(
    'a bug walking through a plant parts it and shows through it',
    jar,
    (game) async {
      await game.ready();
      final fern = game.plantSprites.single;
      final bug = game.critterSprites.single;
      // Standing behind it, out of reach, it leaves it be.
      game.update(1 / 30);
      expect(fern.opacity, 1);
      expect(fern.aside, 0);

      bug.wander.walkTo('frontLaneWest', pauses: false);
      var faintestBehind = 1.0;
      var most = 0.0;
      var back = 0.0;
      double? atSwap;
      for (var i = 0; i < 900 && bug.wander.walking; i++) {
        final wasBehind = bug.priority < fern.priority;
        game.update(1 / 30);
        if (bug.priority < fern.priority) {
          if (fern.opacity < faintestBehind) faintestBehind = fern.opacity;
        } else if (wasBehind) {
          atSwap ??= fern.opacity;
        }
        if (fern.aside > most) most = fern.aside;
        if (fern.aside < back) back = fern.aside;
      }
      // It crossed the fern's row, and the fern was see-through as it did,
      // so it didn't pop out in front.
      expect(atSwap, isNotNull);
      expect(atSwap, lessThan(0.7));
      expect(faintestBehind, lessThan(0.7));
      // It bent away from the bug (left of it): to the right.
      expect(most, greaterThan(PlantSprite.brushLean * 0.4));
      // Springing back it overshoots only a little.
      expect(back, greaterThan(-1));

      // Gone by, it fills in and springs back.
      for (var i = 0; i < 150; i++) {
        game.update(1 / 30);
      }
      expect(fern.opacity, 1);
      expect(fern.aside.abs(), lessThan(0.1));
    },
  );

  testWithGame<TerrariumGame>(
    'a bug on the back of a soil patch is drawn over it',
    jar,
    (game) async {
      await game.ready();
      final fern = game.plantSprites.single;
      final patch = game.soilPatches.single;
      final bug = game.critterSprites.single;
      bug.wander.walkTo('frontLaneWest', pauses: false);
      var onIt = 0;
      for (var i = 0; i < 900 && bug.wander.walking; i++) {
        game.update(1 / 30);
        final y = bug.footY;
        if (y > fern.patchTop && y < fern.footY) {
          // On the patch's back half: behind the fern, over its soil.
          expect(bug.priority, greaterThan(patch.priority));
          expect(bug.priority, lessThan(fern.priority));
          onIt++;
        }
      }
      expect(onIt, greaterThan(0));
    },
  );
}
