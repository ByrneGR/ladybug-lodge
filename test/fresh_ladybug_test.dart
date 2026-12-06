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

  test('it\'s the first ladybug\'s height, at twice the pixels, on a canvas '
      'with room for its wings', () {
    final first = testContent.critter('ladybug').grown;
    expect(fresh.stages, hasLength(1));
    expect(stage.density, 2);
    expect(stage.size, const ui.Size(38, 34));
    expect(stage.cell, const ui.Size(76, 68));
    // On the ground at its canvas's bottom, in the middle.
    expect(stage.foot, const ui.Offset(19, 34));
    expect(stage.size.width, first.size.width);
    // It walks, flies, and makes its faces, and some the first ladybug
    // hasn't drawn.
    expect(stage.walks, isTrue);
    expect(stage.flies, isTrue);
    expect(stage.flutters, isFalse);
    for (final pose in [
      ...first.poses.where((p) => p != CritterPose.flutterLand),
      CritterPose.stretch,
      CritterPose.squash,
      CritterPose.pushOff,
      CritterPose.touchdown,
      ...CritterPose.flyHappy,
      ...CritterPose.moreFaces,
    ]) {
      expect(stage.has(pose), isTrue, reason: '$pose');
    }
  });

  test('its frames: wings out flying, its body as tall as the first '
      'ladybug\'s, a wink half rest and half happy', () async {
    final first = testContent.critter('ladybug').grown;
    final px = await bytesOf(await decode(stage.look.sprite));
    final w = stage.cell.width.toInt(), h = stage.cell.height.toInt();
    final sheet = w * stage.poses.length;
    int at(CritterPose pose, int x, int y) {
      final i = (y * sheet + stage.frameLeft(pose).toInt() + x) * 4;
      return (px[i] << 24) | (px[i + 1] << 16) | (px[i + 2] << 8) | px[i + 3];
    }

    bool opaqueIn(CritterPose pose, int x0, int x1) {
      for (var y = 0; y < h; y++) {
        for (var x = x0; x < x1; x++) {
          if (at(pose, x, y) & 0xFF != 0) return true;
        }
      }
      return false;
    }

    // Its body is 36 fine pixels wide in the middle: standing, nothing
    // reaches out past it; flying, its wings do, both sides.
    const body = (20, 56);
    for (final pose in [CritterPose.rest, CritterPose.walk3]) {
      expect(opaqueIn(pose, 0, body.$1), isFalse, reason: '$pose');
      expect(opaqueIn(pose, body.$2, w), isFalse, reason: '$pose');
    }
    for (final pose in [
      ...CritterPose.fly,
      ...CritterPose.flyHappy,
      CritterPose.liftoff3,
      CritterPose.pushOff,
      CritterPose.touchdown,
    ]) {
      expect(opaqueIn(pose, 0, body.$1), isTrue, reason: '$pose');
      expect(opaqueIn(pose, body.$2, w), isTrue, reason: '$pose');
    }
    // Standing, it's as tall as the first ladybug's canvas.
    var top = 0;
    while ([for (var x = 0; x < w; x++) at(CritterPose.rest, x, top) & 0xFF]
        .every((a) => a == 0)) {
      top++;
    }
    expect((h - top) / stage.density, first.size.height);
    // A wink: its left eye as it rests, its right shut like when happy.
    for (var y = 27; y < 37; y++) {
      for (var x = 28; x < 35; x++) {
        expect(at(CritterPose.wink, x, y), at(CritterPose.rest, x, y));
      }
      for (var x = 42; x < 49; x++) {
        expect(at(CritterPose.wink, x, y), at(CritterPose.happy, x, y));
      }
    }
    // Crouched to push off and touching down, it's two rows lower than
    // taking off; landing a hop it squashes lower than its crouch.
    int headTop(CritterPose pose) {
      for (var y = 0; y < h; y++) {
        if (at(pose, 38, y) & 0xFF != 0) return y;
      }
      return -1;
    }

    expect(headTop(CritterPose.pushOff), headTop(CritterPose.liftoff3) + 2);
    expect(headTop(CritterPose.touchdown), headTop(CritterPose.liftoff3) + 2);
    expect(headTop(CritterPose.squash), headTop(CritterPose.crouch) + 1);
    // Asleep, it breathes out a row lower (between its feet).
    int lowest(CritterPose pose, int x) {
      for (var y = h - 1; y >= 0; y--) {
        if (at(pose, x, y) & 0xFF != 0) return y;
      }
      return -1;
    }

    expect(
      lowest(CritterPose.sleepingBreathe, 38),
      lowest(CritterPose.sleeping, 38) + 1,
    );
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
