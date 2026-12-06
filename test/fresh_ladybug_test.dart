import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, checkLit, decode;

/// The fresh ladybug: traced from its mockup at its own resolution, its
/// pixels half the jar's (`density` 2), swapped in for the first ladybug
/// by the debug compare button (`TerrariumGame.freshLadybug`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fresh = testContent.critter('ladybug_fresh');
  final stage = fresh.grown;

  test('it\'s the first ladybug\'s size, at twice the pixels', () {
    final first = testContent.critter('ladybug').grown;
    expect(fresh.stages, hasLength(1));
    expect(stage.density, 2);
    expect(stage.size, const ui.Size(18, 32));
    expect(stage.cell, const ui.Size(36, 64));
    // As tall as the first ladybug, on the ground at its canvas's bottom.
    expect(stage.size.height, first.size.height);
    expect(stage.foot.dy, stage.size.height);
    // It walks, makes its faces, and doesn't fly or flutter.
    expect(stage.walks, isTrue);
    expect(stage.flies, isFalse);
    expect(stage.flutters, isFalse);
    for (final pose in CritterPose.expressions) {
      expect(stage.has(pose), isTrue, reason: '$pose');
    }
    // What it hasn't a frame for shows the nearest it has.
    expect(stage.shown(CritterPose.front), CritterPose.rest);
    expect(stage.shown(CritterPose.gulp), CritterPose.curious);
    expect(stage.shown(CritterPose.munchDown), CritterPose.happy);
  });

  test('a density other than 1 or 2 is refused', () {
    Map<String, Object?> manifest(Object density) => {
      'name': 'grown',
      'sheet': 'x',
      'size': [4, 4],
      'density': density,
      'foot': [2, 4],
      'shadow': {'halfWidth': 1, 'halfHeight': 1},
      'poses': ['rest'],
    };
    expect(CritterStage.fromJson(manifest(2)).density, 2);
    expect(() => CritterStage.fromJson(manifest(3)), throwsFormatException);
  });

  test('walking, a planted foot slides back an art pixel a frame', () async {
    final px = await bytesOf(await decode(stage.look.sprite));
    final w = stage.cell.width.toInt(), h = stage.cell.height.toInt();
    final sheet = w * stage.poses.length;
    Set<int> sole(CritterPose pose) => {
      for (var x = 0; x < w; x++)
        if (px[((h - 1) * sheet + stage.frameLeft(pose).toInt() + x) * 4 + 3] !=
            0)
          x,
    };
    // Each foot is down four frames, sliding back two of its pixels (an
    // art pixel, as far as it walks a frame), so it stays put.
    for (final i in [0, 1, 2, 4, 5, 6]) {
      final a = sole(CritterPose.walk[i]), b = sole(CritterPose.walk[i + 1]);
      expect({for (final x in b) x + stage.density}, a, reason: 'walk$i');
    }
    // Resting, it stands on both.
    expect(sole(CritterPose.rest).length, greaterThan(6));
  });

  testWithGame<TerrariumGame>(
    'swapped in, it\'s drawn its art size and lit at its fine pixels',
    () => TerrariumGame(
      random: math.Random(1),
      lookAs: TerrariumGame.freshLadybug,
    ),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      expect(bug.type.id, 'ladybug_fresh');
      expect(bug.critter.node, TerrariumGame.startingCritters.single.node);
      // Its frame is its art size in the jar; its sheet twice that.
      expect(bug.size.x, stage.size.width);
      expect(bug.size.y, stage.size.height);
      final sheet = bug.slot.batch.sheet;
      expect(sheet.density, 2);
      expect(sheet.cell, stage.cell);
      expect(sheet.drawn, stage.size);
      expect(bug.position.y + stage.foot.dy, bug.at.dy);
      // Each of its pixels lit where it is in the jar, half an art pixel
      // apart: the shader's math, checked in Dart.
      game.relight(0);
      final lit = await checkLit(
        game,
        await bug.slot.batch.pixelsOf(bug.slot),
        bug.slot.offset,
        bug.hazeDepth,
        density: stage.density,
      );
      expect(lit.checked, greaterThan(800));
      expect(lit.stepped, greaterThan(40));
      expect(lit.lessHaze, greaterThan(100), reason: 'outline and marks');
    },
  );
}
