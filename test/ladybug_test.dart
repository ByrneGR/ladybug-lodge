import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, checkLit, decode;

/// The ladybug: traced from its mockup at the jar's own (fine) pixels.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ladybug = testContent.critter('ladybug');
  final stage = ladybug.grown;

  test('it\'s drawn at fine pixels, on a canvas with room for its wings', () {
    expect(ladybug.stages, hasLength(1));
    expect(stage.size, const ui.Size(76, 68));
    // On the ground at its canvas's bottom, in the middle.
    expect(stage.foot, const ui.Offset(38, 68));
    // It walks and flies, and has every pose but the hop-flutter's
    // landing (it never flutters).
    expect(stage.walks, isTrue);
    expect(stage.flies, isTrue);
    expect(stage.flutters, isFalse);
    expect(stage.poses, [
      for (final p in CritterPose.values)
        if (p != CritterPose.flutterLand) p,
    ]);
  });

  test(
    'its frames: wings out flying, a wink half rest and half happy',
    () async {
      final px = await bytesOf(await decode(stage.look.sprite));
      final w = stage.size.width.toInt(), h = stage.size.height.toInt();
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
      // Standing, it's 64 fine pixels tall, its legs' room left above it.
      var top = 0;
      while ([for (var x = 0; x < w; x++) at(CritterPose.rest, x, top) & 0xFF]
          .every((a) => a == 0)) {
        top++;
      }
      expect(h - top, 64);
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
    },
  );

  test('walking, a planted foot slides back a stride a frame', () async {
    final px = await bytesOf(await decode(stage.look.sprite));
    final w = stage.size.width.toInt(), h = stage.size.height.toInt();
    final sheet = w * stage.poses.length;
    Set<int> sole(CritterPose pose) => {
      for (var x = 0; x < w; x++)
        if (px[((h - 1) * sheet + stage.frameLeft(pose).toInt() + x) * 4 + 3] !=
            0)
          x,
    };
    // Each foot is down four frames, sliding back two pixels (a stride,
    // as far as it walks a frame), so it stays put.
    for (final i in [0, 1, 2, 4, 5, 6]) {
      final a = sole(CritterPose.walk[i]), b = sole(CritterPose.walk[i + 1]);
      expect(
        {for (final x in b) x + Wander.stride.toInt()},
        a,
        reason: 'walk$i',
      );
    }
    // Resting, it stands on both.
    expect(sole(CritterPose.rest).length, greaterThan(6));
  });

  test('every move steps frame to frame, never the same picture twice '
      'in a row', () async {
    final px = await bytesOf(await decode(stage.look.sprite));
    final w = stage.size.width.toInt(), h = stage.size.height.toInt();
    final sheet = w * stage.poses.length;
    int differences(CritterPose a, CritterPose b) {
      var n = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * sheet + stage.frameLeft(a).toInt() + x) * 4;
          final j = (y * sheet + stage.frameLeft(b).toInt() + x) * 4;
          for (var c = 0; c < 4; c++) {
            if (px[i + c] != px[j + c]) {
              n++;
              break;
            }
          }
        }
      }
      return n;
    }

    for (final run in [
      [...CritterPose.walk, CritterPose.walk0],
      [CritterPose.rest, ...CritterPose.liftoff, CritterPose.fly0],
      [...CritterPose.fly, CritterPose.fly0],
      [CritterPose.rest, CritterPose.breatheHalf, CritterPose.breathe],
      [CritterPose.rest, CritterPose.blinkHalf, CritterPose.blink],
      [CritterPose.rest, CritterPose.twitchHalf, CritterPose.twitch],
      [CritterPose.rest, CritterPose.front],
      [CritterPose.rest, CritterPose.crouch, CritterPose.happy],
      for (var i = 0; i < CritterPose.fly.length; i++) ...[
        [CritterPose.fly[i], CritterPose.flyKick[i]],
        [CritterPose.fly[i], CritterPose.flyReach[i]],
      ],
      for (final face in CritterPose.expressions) [CritterPose.rest, face],
    ]) {
      for (var i = 1; i < run.length; i++) {
        expect(
          differences(run[i - 1], run[i]),
          greaterThan(0),
          reason: '${run[i - 1]} to ${run[i]}',
        );
      }
    }
  });

  testWithGame<TerrariumGame>(
    'in the jar, it\'s drawn its size and lit at its own pixels',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      expect(bug.type.id, 'ladybug');
      expect(bug.critter.node, TerrariumGame.startingCritters.single.node);
      // Its frame is its size in the jar, and its sheet's cells too.
      expect(bug.size.x, stage.size.width);
      expect(bug.size.y, stage.size.height);
      final sheet = bug.slot.batch.sheet;
      expect(sheet.cell, stage.size);
      expect(bug.position.y + stage.foot.dy, bug.at.dy);
      // Each of its pixels lit where it is in the jar: the shader's math,
      // checked in Dart.
      game.relight(0);
      final lit = await checkLit(
        game,
        await bug.slot.batch.pixelsOf(bug.slot),
        bug.slot.offset,
        bug.hazeDepth,
      );
      expect(lit.checked, greaterThan(800));
      expect(lit.stepped, greaterThan(40));
      expect(lit.lessHaze, greaterThan(100), reason: 'outline and marks');
    },
  );
}
