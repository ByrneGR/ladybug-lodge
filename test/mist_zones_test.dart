import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/mist_zones.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a bigger plant has more zones, two to four', () {
    expect(MistZones.countFor(const ui.Rect.fromLTWH(0, 0, 20, 20)), 2);
    expect(MistZones.countFor(const ui.Rect.fromLTWH(0, 0, 50, 50)), 2);
    expect(MistZones.countFor(const ui.Rect.fromLTWH(0, 0, 100, 70)), 4);
  });

  test('each point is in the section of the zone nearest it', () {
    const zones = [ui.Offset(10, 10), ui.Offset(40, 10)];
    expect(MistZones.sectionOf(zones, const ui.Offset(0, 30)), 0);
    expect(MistZones.sectionOf(zones, const ui.Offset(30, 0)), 1);
    final masks = MistZones.sectionMasks(zones, const ui.Size(50, 20));
    const w = 50 + 2 * MistZones.maskPad;
    int alpha(int m, int x, int y) =>
        masks[m][((y + MistZones.maskPad) * w + x + MistZones.maskPad) * 4 + 3];
    expect([alpha(0, 5, 5), alpha(1, 5, 5)], [255, 0]);
    expect([alpha(0, 45, 5), alpha(1, 45, 5)], [0, 255]);
    // Past the canvas, for the halo round its outline.
    expect(alpha(0, -3, 0), 255);
  });

  test('a zone fills after a moment of mist, once', () {
    final fill = MistFill(2);
    expect(fill.soak(0, MistZones.fillAfter / 2), isFalse);
    expect(fill.soak(0, MistZones.fillAfter / 2), isTrue);
    expect(fill.soak(0, 1), isFalse);
    expect(fill.done, isFalse);
    expect(fill.soak(1, 1), isTrue);
    expect(fill.done, isTrue);
  });

  testWithGame<TerrariumGame>(
    "every grown kind's zones are on its foliage, spread apart, left to right",
    () => TerrariumGame(
      critters: const [],
      content: testContent,
      plants: [
        for (final (i, type) in testContent.plants.indexed)
          Plant(
            type.id,
            plot: ['r3c1', 'r3c3', 'r2c2', 'r1c2'][i],
            stage: type.stages.length - 1,
            plantedAt: planted,
            growth: type.growthTo(type.stages.length - 1),
            wateredAt: planted,
          ),
      ],
      now: FakeClock(planted).call,
    ),
    (game) async {
      await game.ready();
      for (final type in testContent.plants) {
        final zones = game.mistZones(type);
        final spots = {
          for (final p in game.mistSpots(type)) ui.Offset(p.x + 1.0, p.y + 1.0),
        };
        expect(
          zones.length,
          inInclusiveRange(MistZones.fewest, MistZones.most),
        );
        for (final z in zones) {
          expect(spots, contains(z));
        }
        for (var i = 0; i < zones.length; i++) {
          for (var j = i + 1; j < zones.length; j++) {
            expect(
              (zones[i] - zones[j]).distance,
              greaterThan(16),
              reason: '${type.id}: its sections are spread round it',
            );
          }
        }
        final xs = [for (final z in zones) z.dx];
        expect(xs.first, lessThanOrEqualTo(xs.last));
      }
    },
  );
}
