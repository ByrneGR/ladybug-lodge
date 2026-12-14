import 'dart:typed_data';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/offscreen.dart';
import 'package:little_critters/scene/palette_index.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/stress.dart';
import 'package:little_critters/scene/terrarium_game.dart';

import 'flutter_test_config.dart';

void main() {
  lightEveryFrame();
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PaletteIndex', () {
    test('every palette color becomes its index; clear stays clear', () {
      final n = Palette.all.length;
      final rgba = Uint8List((n + 1) * 4);
      for (var i = 0; i < n; i++) {
        final c = Palette.all[i].toARGB32();
        rgba
          ..[i * 4] = (c >> 16) & 0xFF
          ..[i * 4 + 1] = (c >> 8) & 0xFF
          ..[i * 4 + 2] = c & 0xFF
          ..[i * 4 + 3] = 255;
      }
      final out = PaletteIndex.indices(rgba);
      for (var i = 0; i < n; i++) {
        expect(out[i * 4], i);
        expect(out[i * 4 + 3], 255);
      }
      expect(out[n * 4 + 3], 0, reason: 'the clear pixel');
    });

    // Sheets stitched on the Mac come back with faint slivers along a
    // sprite's edges (alpha 1 of 255): they must stay clear, not turn into
    // solid dark specks.
    test('a faint pixel is clear, a mostly opaque one is a color', () {
      final c = Palette.all[5].toARGB32();
      final r = (c >> 16) & 0xFF, g = (c >> 8) & 0xFF, b = c & 0xFF;
      final out = PaletteIndex.indices(
        Uint8List.fromList([0, 128, 0, 1, 0, 128, 0, 127, r, g, b, 200]),
      );
      expect(out.sublist(0, 8), [0, 0, 0, 0, 0, 0, 0, 0]);
      expect(out.sublist(8), [5, 0, 0, 255]);
    });

    test('a color off the palette takes the nearest', () {
      final c = Palette.all[5].toARGB32();
      final r = (c >> 16) & 0xFF, g = (c >> 8) & 0xFF, b = c & 0xFF;
      expect(PaletteIndex.nearest(r, g, b), 5);
    });

    test('the palette fits the index image', () {
      expect(Palette.all.length, lessThanOrEqualTo(SceneLight.maxPaletteSize));
    });
  });

  testWithGame<TerrariumGame>(
    'every sprite of a kind is lit in one pass, however many there are',
    () {
      final scene = StressScene.of(20);
      return TerrariumGame(
        map: scene.map,
        plants: scene.plants,
        critters: scene.critters,
        withLitter: false,
      );
    },
    (game) async {
      await game.ready();
      // One batch per kind: the ladybug, the mushroom, its soil patch.
      expect(game.batches.keys, hasLength(3));
      final bugs = game.batches['critter:ladybug']!;
      expect(bugs.slots, hasLength(20));
      game.update(0.1);
      // A frame with everything moving and the beams drifting: the art's
      // contact shadows, the art with the water's next frame, the art lit,
      // and one pass per kind.
      for (var i = 0; i < 5; i++) {
        final before = Offscreen.count;
        game.update(1 / 30);
        expect(Offscreen.count - before, lessThanOrEqualTo(3 + 3));
      }
      // Each ladybug shows its own pose, where it is.
      final first = bugs.litOf(bugs.slots.first)!,
          last = bugs.litOf(bugs.slots.last)!;
      expect(first.$1, same(last.$1), reason: 'the same pass');
      expect(first.$2, isNot(last.$2), reason: 'its own slot');
    },
  );

  testWithGame<TerrariumGame>(
    'past a pass\'s slots, a kind takes another pass',
    () {
      final scene = StressScene.of(SceneLight.maxSlots + 2);
      return TerrariumGame(
        map: scene.map,
        critters: scene.critters,
        withLitter: false,
        plants: const [],
      );
    },
    (game) async {
      await game.ready();
      game.update(0.1);
      final bugs = game.batches['critter:ladybug']!;
      final a = bugs.litOf(bugs.slots.first)!, b = bugs.litOf(bugs.slots.last)!;
      expect(a.$1, isNot(same(b.$1)));
    },
  );
}
