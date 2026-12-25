import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, checkLit, decode;

import 'flutter_test_config.dart';

/// The ladybug: traced from its mockup at the jar's own (fine) pixels.
void main() {
  lightEveryFrame();
  TestWidgetsFlutterBinding.ensureInitialized();
  final ladybug = testContent.critter('ladybug');
  final stage = ladybug.grown;

  test('it\'s drawn at fine pixels, on a canvas with room for its wings', () {
    // An egg, a baby, an adolescent, then grown.
    expect(
      [for (final s in ladybug.stages) s.name],
      ['egg', 'baby', 'adolescent', 'grown'],
    );
    expect(stage.size, const ui.Size(76, 68));
    // On the ground at its canvas's bottom, in the middle.
    expect(stage.foot, const ui.Offset(38, 68));
    // It walks and flies, and has every pose but the hop-flutter's
    // landing (it never flutters) and rolling up (the Roly Poly's).
    expect(stage.walks, isTrue);
    expect(stage.flies, isTrue);
    expect(stage.flutters, isFalse);
    expect(stage.poses, [
      for (final p in CritterPose.values)
        if (!CritterPose.tryingWings.contains(p) &&
            !CritterPose.tailSmack.contains(p) &&
            !CritterPose.curling.contains(p) &&
            !CritterPose.roll.contains(p) &&
            !CritterPose.egg.contains(p))
          p,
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
      // Happy, its little arms come out from under its shell, both sides;
      // the rest of the time they're tucked away (above).
      for (final pose in [
        CritterPose.happy,
        CritterPose.crouch,
        CritterPose.stretch,
        CritterPose.squash,
      ]) {
        expect(opaqueIn(pose, 0, body.$1), isTrue, reason: '$pose');
        expect(opaqueIn(pose, body.$2, w), isTrue, reason: '$pose');
        // and they're as long as each other: as far out one side as the
        // other (the shell isn't quite even, so one could hide behind it)
        var left = 0, right = w - 1;
        while (!opaqueIn(pose, left, left + 1)) {
          left++;
        }
        while (!opaqueIn(pose, right, right + 1)) {
          right--;
        }
        expect(left, w - 1 - right, reason: '$pose');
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
      // Standing, it's 66 fine pixels tall: its 64 tall body up on two rows
      // of leg, its antennae's room left above it.
      var top = 0;
      while ([for (var x = 0; x < w; x++) at(CritterPose.rest, x, top) & 0xFF]
          .every((a) => a == 0)) {
        top++;
      }
      expect(h - top, 66);
      // A wink: its left eye as it rests, its right shut like when happy.
      for (var y = 25; y < 35; y++) {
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
    },
  );

  group('the adolescent', () {
    final young = ladybug.stages[2];

    test('walks and only tries its wings, landing in a stumble', () {
      expect(young.name, 'adolescent');
      expect(young.size, stage.size);
      expect(young.foot, stage.foot);
      expect(young.walks, isTrue);
      expect(young.flies, isFalse);
      expect(young.flutters, isTrue);
      expect(young.sipTime, isNotNull, reason: "it grows, a meal at a time");
      for (final p in [...CritterPose.tryingWings, ...CritterPose.buzz]) {
        expect(young.has(p), isTrue, reason: '$p');
      }
    });

    test(
      'is the grown bug, younger: shorter, apricot, its spots coming in',
      () async {
        final w = stage.size.width.toInt(), h = stage.size.height.toInt();
        Future<int Function(int, int)> rest(
          CritterStage s, [
          CritterPose pose = CritterPose.rest,
        ]) async {
          final px = await bytesOf(await decode(s.look.sprite));
          final sheet = w * s.poses.length;
          final left = s.frameLeft(pose).toInt();
          return (x, y) {
            final i = (y * sheet + left + x) * 4;
            return (px[i] << 24) |
                (px[i + 1] << 16) |
                (px[i + 2] << 8) |
                px[i + 3];
          };
        }

        int rgba(ui.Color c) => (c.toARGB32() & 0xFFFFFF) << 8 | 0xFF;
        final a = await rest(young), g = await rest(stage);
        int top(int Function(int, int) at) {
          for (var y = 0; y < h; y++) {
            for (var x = 0; x < w; x++) {
              if (at(x, y) & 0xFF != 0) return y;
            }
          }
          return h;
        }

        int width(int Function(int, int) at, int y) {
          final xs = [
            for (var x = 0; x < w; x++)
              if (at(x, y) & 0xFF != 0) x,
          ];
          return xs.isEmpty ? 0 : xs.last - xs.first + 1;
        }

        // Shorter on the same feet: its head six rows lower (its antennae
        // a row shorter still), its feet pixel for pixel the grown one's.
        expect(top(a), greaterThanOrEqualTo(top(g) + 6));
        expect(
          young.headFrom(Facing.right).dy,
          stage.headFrom(Facing.right).dy - 6,
        );
        for (var y = h - 4; y < h; y++) {
          for (var x = 0; x < w; x++) {
            expect(a(x, y), g(x, y), reason: '($x, $y)');
          }
        }
        // A slimmer shell: a column narrower each side at its widest.
        int widest(int Function(int, int) at) =>
            [for (var y = 44; y < h - 6; y++) width(at, y)].reduce(math.max);
        expect(widest(a), widest(g) - 2);
        // Apricot, not the grown one's reds (but its darkest, the shell's
        // brightest red), with small dark spots coming in.
        final reds = {
          for (final c in [
            Palette.shell0,
            Palette.shell1,
            Palette.shell2,
            Palette.shell3,
          ])
            rgba(c),
        };
        final apricot = {
          for (final c in [Palette.glow1, Palette.glow2, Palette.glow3])
            rgba(c),
        };
        var red = 0, orange = 0, spots = 0;
        for (var y = 48; y < h - 6; y++) {
          for (var x = 0; x < w; x++) {
            final c = a(x, y);
            if (reds.contains(c)) red++;
            if (apricot.contains(c)) orange++;
            if (c == rgba(Palette.chitin1)) spots++;
          }
        }
        expect(red, 0);
        expect(orange, greaterThan(150));
        expect(spots, inInclusiveRange(15, 80));
        // Smaller wings: spread out, they span well short of the grown
        // one's.
        final spread = CritterPose.fly[2];
        int span(int Function(int, int) at) =>
            [for (var y = 0; y < h; y++) width(at, y)].reduce(math.max);
        expect(
          span(await rest(young, spread)),
          lessThan(span(await rest(stage, spread)) - 8),
        );
      },
    );
  });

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

  test('every stage out of its egg has a body to lie in bed with, under '
      'its chin, a shell of its own colors', () async {
    for (final s in ladybug.stages.where((s) => !s.isEgg)) {
      expect(s.has(CritterPose.lying), isTrue, reason: s.name);
      final px = await bytesOf(await decode(s.look.sprite));
      final w = s.size.width.toInt(), h = s.size.height.toInt();
      final sheet = w * s.poses.length;
      final left = s.frameLeft(CritterPose.lying).toInt();
      final mouth = s.mouthFacing(Facing.right).dx;
      final top = s.chinRow, bottom = top + CritterSprite.lyingRows;
      var inside = 0, outside = 0;
      final rows = <int>{};
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (px[(y * sheet + left + x) * 4 + 3] == 0) continue;
          final within =
              y >= top &&
              y < bottom &&
              (x - mouth).abs() <= CritterSprite.bodyReach;
          within ? inside++ : outside++;
          rows.add(y);
        }
      }
      // All of it is what the game draws, and it runs all the way down.
      expect(outside, 0, reason: s.name);
      expect(inside, greaterThan(150), reason: s.name);
      expect(rows.length, CritterSprite.lyingRows, reason: s.name);
    }
    // The baby's head is cut above its tail's first segment, which pokes
    // up beside its chin standing.
    expect(ladybug.stages[1].chinRow, 37);
    expect(stage.chinRow, stage.mouthFacing(Facing.right).dy + 4);
  });

  test('the baby has a pacifier, and takes it out to eat', () async {
    final baby = ladybug.stages[1];
    final px = await bytesOf(await decode(baby.look.sprite));
    final w = baby.size.width.toInt();
    final sheet = w * baby.poses.length;
    final mint = {
      for (final c in [Palette.lacquer2, Palette.lacquer3, Palette.lacquer4])
        c.toARGB32(),
    };
    // Its pacifier's mint shield, over its mouth.
    int pacifierIn(CritterPose pose) {
      var n = 0;
      final left = baby.frameLeft(pose).toInt();
      for (var y = 32; y < 37; y++) {
        for (var x = 48; x < 62; x++) {
          final i = (y * sheet + left + x) * 4;
          final argb =
              px[i + 3] << 24 | px[i] << 16 | px[i + 1] << 8 | px[i + 2];
          if (mint.contains(argb)) n++;
        }
      }
      return n;
    }

    expect(pacifierIn(CritterPose.rest), greaterThan(15));
    expect(pacifierIn(CritterPose.happy), greaterThan(15));
    expect(pacifierIn(CritterPose.gulp), 0);
    expect(pacifierIn(CritterPose.munch), 0);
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
