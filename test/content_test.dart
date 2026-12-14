import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/content/content.dart';
import 'package:little_critters/world/critters.dart';

import 'content_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads every manifest from the app bundle', () async {
    final content = await ContentRegistry.load(rootBundle);
    expect(content.plants.map((p) => p.id), containsAll(['fern', 'fittonia']));
    // The mushroom is shelved: kept, but not in the game.
    expect(content.plants.map((p) => p.id), isNot(contains('mushroom')));
    final all = await ContentRegistry.load(rootBundle, shelved: true);
    expect(all.plants.map((p) => p.id), contains('mushroom'));
    expect(content.critters.map((c) => c.id), contains('ladybug'));
    expect(content.patches.map((p) => p.id), contains('soil_patch'));
  });

  test('every critter has a name for the player', () {
    for (final critter in testContent.critters) {
      expect(critter.name, isNot(critter.id), reason: critter.id);
    }
    expect(testContent.critter('ladybug').name, 'Ladybug');
  });

  test('every manifest\'s files exist', () {
    for (final plant in testContent.plants) {
      // Its stages, and grown and bitten (`PlantType.looks`).
      for (final stage in plant.looks) {
        for (final f in [
          stage.sprite,
          stage.normal,
          stage.occlusion,
          stage.haze,
        ]) {
          expect(File('assets/images/$f').existsSync(), isTrue, reason: f);
        }
      }
    }
    for (final patch in testContent.patches) {
      expect(File('assets/images/${patch.maps.sprite}').existsSync(), isTrue);
    }
    for (final thing in testContent.things) {
      for (final f in [
        thing.sheet,
        thing.normal,
        thing.occlusion,
        thing.haze,
      ]) {
        expect(File('assets/images/$f').existsSync(), isTrue, reason: f);
      }
    }
    for (final visitor in testContent.visitors) {
      for (final f in [
        visitor.sheet,
        visitor.normal,
        visitor.occlusion,
        visitor.haze,
      ]) {
        expect(File('assets/images/$f').existsSync(), isTrue, reason: f);
      }
    }
    for (final critter in testContent.critters) {
      for (final stage in critter.stages) {
        for (final facing in Facing.values) {
          final look = stage.look.facing(facing);
          for (final f in [
            look.sprite,
            look.normal,
            look.occlusion,
            look.haze,
          ]) {
            expect(File('assets/images/$f').existsSync(), isTrue, reason: f);
          }
        }
      }
    }
  });

  test('every manifest is declared as an asset', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final dir in Directory(
      ContentRegistry.root,
    ).listSync().whereType<Directory>()) {
      expect(pubspec, contains('- ${dir.path}/'), reason: dir.path);
    }
  });

  group('a wrong manifest is refused, naming its file', () {
    const patch = '{"id": "p", "size": [26, 7], "foot": [13, 3]}';

    test('a missing value', () {
      expect(
        () => ContentRegistry.fromFiles({
          'assets/content/soil_patches/p.json': '{"id": "p", "size": [26, 7]}',
        }),
        throwsA(
          isFormatException.having(
            (e) => e.message,
            'message',
            allOf(contains('p.json'), contains('"foot"')),
          ),
        ),
      );
    });

    test('a plant on a soil patch that isn\'t there', () {
      expect(
        () => ContentRegistry.fromFiles({
          'assets/content/soil_patches/p.json': patch,
          'assets/content/plants/x.json': '{"id": "x", "size": [1, 1], "foot": [0, 1], "stages": [{"name": "x"}], "shadow": {"halfWidth": 1}, "patch": "nope"}',
        }),
        throwsA(
          isFormatException.having(
            (e) => e.message,
            'message',
            contains('x.json'),
          ),
        ),
      );
    });

    test('a critter whose frames aren\'t the poses', () {
      expect(
        () => ContentRegistry.fromFiles({
          'assets/content/critters/b.json': '{"id": "b", "sheet": "b", "size": [1, 1], "foot": [0, 1], "shadow": {"halfWidth": 1}, "poses": ["rest"]}',
        }),
        throwsA(
          isFormatException.having(
            (e) => e.message,
            'message',
            contains('b.json'),
          ),
        ),
      );
    });

    test('two kinds sharing an id', () {
      expect(
        () => ContentRegistry.fromFiles({
          'assets/content/soil_patches/a.json': patch,
          'assets/content/soil_patches/b.json': patch,
        }),
        throwsFormatException,
      );
    });
  });
}
