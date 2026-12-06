import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/sprite_batch.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wander.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'plants_test.dart' show bytesOf, checkLit, decode;

import 'content_helper.dart';

/// Cell [cell] of a sheet's [image], as raw RGBA.
Future<Uint8List> cellOf(ui.Image image, SpriteSheet sheet, int cell) async {
  final all = await bytesOf(image);
  final o = sheet.cellOrigin(cell);
  final w = sheet.cell.width.toInt(), h = sheet.cell.height.toInt();
  final out = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    final from = ((o.dy.toInt() + y) * image.width + o.dx.toInt()) * 4;
    out.setRange(y * w * 4, (y + 1) * w * 4, all, from);
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.sunsetJar;
  final ladybug = testContent.critter('ladybug');
  final grown = ladybug.grown;

  test('the shader steps every palette color', () {
    // An index past 255 wouldn't fit the index image's red channel.
    expect(Palette.all.length, lessThanOrEqualTo(SceneLight.maxPaletteSize));
    // Read straight from the index image's red channel: no search.
    final shader = File('shaders/light.frag').readAsStringSync();
    expect(shader, contains('floor(albedo.r * 255.0 + 0.5)'));
  });

  test('every critter stage\'s sheet holds one frame per pose', () async {
    for (final type in testContent.critters) {
      for (final stage in type.stages) {
        final look = stage.look;
        // in the sheet's own pixels (twice an art pixel's for a fine one)
        final w = stage.cell.width.toInt(), h = stage.cell.height.toInt();
        final sheet = w * stage.poses.length;
        for (final file in [
          look.sprite,
          look.normal,
          look.occlusion,
          look.haze,
        ]) {
          expect(
            File('assets/images/$file').existsSync(),
            isTrue,
            reason: file,
          );
          final image = await decode(file);
          expect(image.width, sheet, reason: file);
          expect(image.height, h, reason: file);
        }
        // In every frame on the ground its feet are on the canvas's bottom
        // row; flying, they're tucked up off it.
        expect(stage.foot.dy, stage.size.height);
        final px = await bytesOf(await decode(look.sprite));
        for (final pose in stage.poses) {
          final left = stage.frameLeft(pose).toInt();
          expect(
            [
              for (var x = left; x < left + w; x++)
                px[((h - 1) * sheet + x) * 4 + 3],
            ].contains(255),
            !pose.airborne,
            reason: '${stage.name} $pose',
          );
        }
      }
    }
  });

  test('the ladybug\'s frames differ only where they move', () async {
    final px = await bytesOf(await decode(grown.look.sprite));
    final w = grown.size.width.toInt(), h = grown.size.height.toInt();
    final sheet = w * CritterPose.values.length;
    int at(CritterPose pose, int x, int y) {
      final i = (y * sheet + grown.frameLeft(pose).toInt() + x) * 4;
      return (px[i] << 24) | (px[i + 1] << 16) | (px[i + 2] << 8) | px[i + 3];
    }

    Set<(int, int)> changed(CritterPose pose) => {
      for (var y = 0; y < h; y++)
        for (var x = 0; x < w; x++)
          if (at(pose, x, y) != at(CritterPose.rest, x, y)) (x, y),
    };
    // A blink shuts both eyes: a few rows, either side of its middle.
    final blink = changed(CritterPose.blink);
    final blinkRows = blink.map((p) => p.$2);
    expect(
      blinkRows.reduce(math.max) - blinkRows.reduce(math.min),
      lessThan(7),
    );
    expect(blink.any((p) => p.$1 < grown.foot.dx), isTrue);
    expect(blink.any((p) => p.$1 > grown.foot.dx), isTrue);
    // It stands upright, and the canvas has room at its sides for its
    // wings.
    bool opaqueAt(int x) =>
        [for (var y = 0; y < h; y++) at(CritterPose.rest, x, y)]
            .any((c) => c & 0xFF != 0);
    final columns = [
      for (var x = 0; x < w; x++)
        if (opaqueAt(x)) x,
    ];
    expect(columns.first, greaterThanOrEqualTo(5));
    expect(columns.last, lessThan(w - 5));
    final top = [
      for (var y = 0; y < h; y++)
        if ([for (var x = 0; x < w; x++) at(CritterPose.rest, x, y)]
            .any((c) => c & 0xFF != 0))
          y,
    ].first;
    expect(h - top, greaterThan(columns.last - columns.first));
    // A twitch moves one antenna tip, up near the top.
    final twitch = changed(CritterPose.twitch);
    expect(twitch, isNotEmpty);
    expect(twitch.every((p) => p.$2 <= top + 4), isTrue);
    // It stands on two small feet on the ground row. Walking, they take
    // turns: one holds while the other lifts to pass.
    bool clearAt(CritterPose pose, int x, int y) => at(pose, x, y) & 0xFF == 0;
    int feet(CritterPose pose) {
      var count = 0;
      for (var x = 0; x < w; x++) {
        final on = !clearAt(pose, x, h - 1);
        if (on && (x == 0 || clearAt(pose, x - 1, h - 1))) count++;
      }
      return count;
    }

    expect(feet(CritterPose.rest), 2);
    // Eight frames: one foot is always down, the other swinging past it.
    expect(CritterPose.walk, hasLength(8));
    for (final pose in CritterPose.walk) {
      expect(feet(pose), 1, reason: '$pose');
    }
    // Each foot is down for four frames in a row, a pixel further back on
    // the canvas each frame as the bug moves a pixel on, so it stays put
    // on the ground (the left one first, then the right).
    Set<int> sole(CritterPose pose) => {
      for (var x = 0; x < w; x++)
        if (!clearAt(pose, x, h - 1)) x,
    };
    for (final i in [0, 1, 2, 4, 5, 6]) {
      final a = sole(CritterPose.walk[i]), b = sole(CritterPose.walk[i + 1]);
      expect({for (final x in b) x + 1}, a, reason: 'walk$i to walk${i + 1}');
    }
    expect(
      sole(CritterPose.walk[0]).reduce(math.min),
      lessThan(grown.foot.dx),
      reason: 'the left foot down first',
    );
    // Walking moves only its feet, under the shell (a lifted one a row
    // higher), and wobbles its antennae.
    const legRows = 3;
    for (final pose in CritterPose.walk) {
      expect(changed(pose), isNotEmpty);
      expect(
        changed(pose).every((p) => p.$2 >= h - legRows - 1 || p.$2 <= top + 4),
        isTrue,
        reason: '$pose',
      );
    }
    // Taking off and flying, its head holds still: its wings unfold into
    // clear space beside it (below, its shell parts and its feet hang).
    const headRows = 19; // above the shell's shoulders
    for (final pose in [...CritterPose.liftoff, ...CritterPose.fly]) {
      final moved = changed(pose);
      expect(moved, isNotEmpty, reason: '$pose');
      expect(
        moved.where(
          (p) => p.$2 < headRows && !clearAt(CritterPose.rest, p.$1, p.$2),
        ),
        isEmpty,
        reason: '$pose',
      );
    }
    // Kicking or reaching for the ground, only its feet differ from the
    // plain wing beat: under its shell, the wings and all the same.
    for (final set in [CritterPose.flyKick, CritterPose.flyReach]) {
      for (var i = 0; i < CritterPose.fly.length; i++) {
        final moved = {
          for (var y = 0; y < h; y++)
            for (var x = 0; x < w; x++)
              if (at(set[i], x, y) != at(CritterPose.fly[i], x, y)) (x, y),
        };
        expect(moved, isNotEmpty, reason: '${set[i]}');
        expect(moved.every((p) => p.$2 >= h - 5), isTrue, reason: '${set[i]}');
      }
    }
    // Reaching, both feet are down on the bottom row, spread wider.
    for (final pose in CritterPose.flyReach) {
      expect(feet(pose), 2, reason: '$pose');
    }
    // Flying, its wings reach out at its sides.
    bool clear(CritterPose pose, int x, int y) => at(pose, x, y) & 0xFF == 0;
    for (final pose in CritterPose.fly) {
      var wing = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (clear(CritterPose.rest, x, y) && !clear(pose, x, y)) wing++;
        }
      }
      expect(wing, greaterThan(25), reason: '$pose');
    }
    // Its wing beat is six frames, each one's wings different from the
    // next's (round to the first), so it never holds or skips back.
    expect(CritterPose.fly, hasLength(6));
    for (var i = 0; i < CritterPose.fly.length; i++) {
      final a = CritterPose.fly[i];
      final b = CritterPose.fly[(i + 1) % CritterPose.fly.length];
      var differ = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (at(a, x, y) != at(b, x, y)) differ++;
        }
      }
      expect(differ, greaterThan(0), reason: '$a to $b');
    }
    // Every other move steps from frame to frame, never showing the same
    // picture twice in a row: the walk (round and round), taking off (from
    // standing into the beat), breathing, blinking, twitching, turning,
    // the cheer's crouch and the hop-flutter's landing.
    int differences(CritterPose a, CritterPose b) {
      var n = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (at(a, x, y) != at(b, x, y)) n++;
        }
      }
      return n;
    }

    for (final run in [
      [...CritterPose.walk, CritterPose.walk0],
      [CritterPose.rest, ...CritterPose.liftoff, CritterPose.fly0],
      [CritterPose.rest, CritterPose.breatheHalf, CritterPose.breathe],
      [CritterPose.rest, CritterPose.blinkHalf, CritterPose.blink],
      [CritterPose.rest, CritterPose.twitchHalf, CritterPose.twitch],
      [CritterPose.rest, CritterPose.front],
      [CritterPose.rest, CritterPose.crouch, CritterPose.happy],
      [
        CritterPose.fly4,
        CritterPose.flutterLand,
        CritterPose.liftoff1,
        CritterPose.liftoff0,
        CritterPose.rest,
      ],
    ]) {
      for (var i = 1; i < run.length; i++) {
        expect(
          differences(run[i - 1], run[i]),
          greaterThan(0),
          reason: '${run[i - 1]} to ${run[i]}',
        );
      }
    }
    // Breathing settles its body a pixel lower onto its feet; they stay
    // put.
    for (var y = 1; y < h - legRows; y++) {
      for (var x = 0; x < w; x++) {
        expect(at(CritterPose.breathe, x, y), at(CritterPose.rest, x, y - 1));
      }
    }
    expect(feet(CritterPose.breathe), 2);
    // Its face: the cream between its eyes' tops and its chin.
    const faceRows = (10, 18), faceColumns = (13, 25);
    bool inFace((int, int) p) =>
        p.$2 >= faceRows.$1 &&
        p.$2 <= faceRows.$2 &&
        p.$1 >= faceColumns.$1 &&
        p.$1 <= faceColumns.$2;
    // Halfway, only its shell sags under its head; its head and feet stay.
    final sag = changed(CritterPose.breatheHalf);
    expect(sag, isNotEmpty);
    expect(sag.every((p) => p.$2 >= headRows - 2 && p.$2 < h - 1), isTrue);
    expect(feet(CritterPose.breatheHalf), 2);
    // A half blink changes only the eyes, and not as a blink does: between
    // open and shut.
    final half = changed(CritterPose.blinkHalf);
    expect(half, isNotEmpty);
    expect(half.every(inFace), isTrue);
    expect(half, isNot(blink));
    // The twitch's in-between moves the same antenna tip, less far.
    final flick = changed(CritterPose.twitchHalf);
    expect(flick, isNotEmpty);
    expect(flick.every((p) => p.$2 <= top + 4), isTrue);
    int reach(Set<(int, int)> moved) => moved.map((p) => p.$1).reduce(math.max);
    expect(reach(flick), lessThan(reach(twitch)));
    // Facing straight out, only its face moves (its cheeks a column
    // wider): centered, its eyes as far in from either side of the canvas,
    // so the left-facing sheet's mirror of it lands in the same place.
    final front = changed(CritterPose.front);
    expect(front, isNotEmpty);
    expect(
      front.every(
        (p) =>
            p.$2 >= faceRows.$1 &&
            p.$2 <= faceRows.$2 &&
            p.$1 >= faceColumns.$1 - 1 &&
            p.$1 <= faceColumns.$2 + 1,
      ),
      isTrue,
    );
    final eyeRow = [
      for (var x = faceColumns.$1; x <= faceColumns.$2; x++)
        if (at(CritterPose.front, x, 14) >> 8 ==
            Palette.chitin0.toARGB32() & 0xFFFFFF)
          x,
    ];
    expect(eyeRow.first + eyeRow.last, w - 1);
    // Crouched, it's happy and settled a pixel onto its feet; landing a
    // hop-flutter, its wings are out and it's settled a pixel too.
    for (var y = 1; y < h - legRows; y++) {
      for (var x = 0; x < w; x++) {
        expect(at(CritterPose.crouch, x, y), at(CritterPose.happy, x, y - 1));
      }
    }
    expect(feet(CritterPose.crouch), 2);
    expect(feet(CritterPose.flutterLand), 2);
    // Its faces change only its face (the cream between its eyes' tops and
    // its chin, inside the hood), and the curious one its antennae too
    // (perked out, up top): the hood, shell and feet stay pixel for pixel.
    for (final pose in CritterPose.expressions) {
      final moved = changed(pose);
      expect(moved, isNotEmpty, reason: '$pose');
      final antennae = pose == CritterPose.curious;
      expect(
        moved.where((p) => !inFace(p) && !(antennae && p.$2 <= top + 4)),
        isEmpty,
        reason: '$pose',
      );
      // Both eyes change, either side of its middle.
      expect(moved.any((p) => p.$1 < grown.foot.dx && inFace(p)), isTrue);
      expect(moved.any((p) => p.$1 > grown.foot.dx && inFace(p)), isTrue);
      expect(feet(pose), 2, reason: '$pose');
    }
    // Curious perks both antennae out.
    final perked = changed(CritterPose.curious).where((p) => p.$2 <= top + 4);
    expect(perked.any((p) => p.$1 < grown.foot.dx), isTrue);
    expect(perked.any((p) => p.$1 > grown.foot.dx), isTrue);
    // Happy is rosier: more blush than resting.
    int blush(CritterPose pose) {
      var n = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (at(pose, x, y) >> 8 == Palette.blush0.toARGB32() & 0xFFFFFF) n++;
        }
      }
      return n;
    }

    expect(blush(CritterPose.happy), greaterThan(blush(CritterPose.rest) * 2));
    // Resting, each eye sparkles: a catchlight two pixels tall.
    final shine = Palette.cream3.toARGB32() & 0xFFFFFF;
    for (final left in [true, false]) {
      var n = 0;
      for (var y = faceRows.$1; y <= faceRows.$2; y++) {
        for (var x = faceColumns.$1; x <= faceColumns.$2; x++) {
          if ((x < grown.foot.dx) == left &&
              at(CritterPose.rest, x, y) >> 8 == shine) {
            n++;
          }
        }
      }
      expect(n, 2, reason: left ? 'left eye' : 'right eye');
    }
    // Sleepy is half-lidded: its eyes' upper halves are shut (face cream),
    // the lower halves still dark.
    final sleepy = changed(CritterPose.sleepy).map((p) => p.$2);
    expect(sleepy.reduce(math.max) - sleepy.reduce(math.min), lessThan(4));
  });

  test('the ladybug is drawn on the palette, in its own colors', () async {
    final px = await bytesOf(await decode(grown.look.sprite));
    final palette = {for (final c in Palette.all) c.toARGB32() & 0xFFFFFF};
    int hex(ui.Color c) => c.toARGB32() & 0xFFFFFF;
    final shell = {for (final c in Palette.ramps['shell']!) hex(c)};
    final chitin = {for (final c in Palette.ramps['chitin']!) hex(c)};
    var red = 0, dark = 0;
    for (var i = 0; i < px.length; i += 4) {
      final a = px[i + 3];
      expect(a == 0 || a == 255, isTrue, reason: 'no half-clear pixels');
      if (a == 0) continue;
      final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
      expect(palette, contains(rgb));
      if (shell.contains(rgb)) red++;
      if (chitin.contains(rgb)) dark++;
    }
    expect(red, greaterThan(80), reason: 'a red shell');
    expect(dark, greaterThan(80), reason: 'a dark outline, hood and spots');
  });

  test('the ladybug\'s spots and eyes stay dark in the light', () async {
    final px = await bytesOf(await decode(grown.look.sprite));
    final normal = await bytesOf(await decode(grown.look.normal));
    final haze = await bytesOf(await decode(grown.look.haze));
    final mark = Palette.chitin1.toARGB32() & 0xFFFFFF;
    final shell = Palette.shell2.toARGB32() & 0xFFFFFF;
    var marks = 0, reds = 0;
    for (var i = 0; i < px.length; i += 4) {
      if (px[i + 3] == 0) continue;
      final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
      if (rgb == mark && normal[i + 2] < 255 * 0.35 && haze[i] == 0) marks++;
      if (rgb == shell) {
        reds++;
        expect(
          normal[i + 2],
          greaterThanOrEqualTo(204),
          reason: 'the shell and antenna tips take most of the light',
        );
        expect(haze[i], 255);
      }
    }
    // Five spots of two to four pixels, two eyes and a mouth.
    expect(marks, greaterThan(15));
    expect(reds, greaterThan(10));
  });

  /// Moves only [bug] (and its shadow) on, [seconds] at 30 frames a
  /// second: the rest of the jar, relit as its beams drift, would be slow.
  void run(CritterSprite bug, CritterShadow shadow, double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      bug.update(1 / 30);
      shadow.update(1 / 30);
    }
  }

  testWithGame<TerrariumGame>(
    'the ladybug starts on its path node, lit like the jar',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      expect(game.critterSprites, hasLength(1));
      final bug = game.critterSprites.single;
      final at = map.node('middleWest').at;
      expect(bug.at, at);
      expect(bug.facing, Facing.right);
      expect(bug.position.x + grown.foot.dx, at.dx);
      expect(bug.position.y + grown.foot.dy, at.dy);
      expect(bug.priority, Depth.of(at.dy));
      // Further forward than the mushroom, so it draws in front.
      expect(bug.priority, greaterThan(game.plantSprites.single.priority));
      expect(bug.hazeDepth, SceneLight.depthOfRow(at.dy));
      expect(bug.hazeDepth, greaterThan(0));
      // Its sheet holds every pose, facing each way.
      final sheet = bug.slot.batch.sheet;
      expect(sheet.colors.width ~/ sheet.cell.width, CritterPose.values.length);
      expect(sheet.colors.height ~/ sheet.cell.height, 2);
      expect(bug.slot.offset, ui.Offset(bug.position.x, bug.position.y));
      expect(bug.slot.depth, bug.hazeDepth);
      game.relight(0);
      final lit = await checkLit(
        game,
        await bug.slot.batch.pixelsOf(bug.slot),
        bug.slot.offset,
        bug.hazeDepth,
      );
      expect(lit.checked, greaterThan(200));
      expect(lit.stepped, greaterThan(20));
      expect(lit.shaded, greaterThan(5), reason: 'its underside');
      expect(lit.lessHaze, greaterThan(40), reason: 'outline and marks');
    },
  );

  testWithGame<TerrariumGame>(
    'facing left, it\'s mirrored, its painted light still on the sun\'s side',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final n = CritterPose.values.length;
      final w = grown.size.width.toInt();
      int hex(Uint8List b, int i) => (b[i] << 16) | (b[i + 1] << 8) | b[i + 2];
      // Its painted light: the shell, cheeks, hood and the hood's rosy
      // shine, the outline's lighter arc toward the sun (chitin1), the
      // cool dusk rim on its shadow side and the shell's warm glint.
      final shading = {
        for (final f in ['shell', 'blush', 'rose', 'dusk'])
          for (final c in Palette.ramps[f]!) c.toARGB32() & 0xFFFFFF,
        Palette.coral0.toARGB32() & 0xFFFFFF,
        Palette.glow3.toARGB32() & 0xFFFFFF,
        Palette.chitin1.toARGB32() & 0xFFFFFF,
        Palette.chitin2.toARGB32() & 0xFFFFFF,
        Palette.chitin3.toARGB32() & 0xFFFFFF,
      };
      // The shell's brightest red: painted where the sun hits it.
      final highlight = Palette.shell4.toARGB32() & 0xFFFFFF;
      for (final pose in [CritterPose.rest, CritterPose.walk2]) {
        final sheet = bug.slot.batch.sheet;
        final ra = await cellOf(sheet.colors, sheet, pose.index);
        final la = await cellOf(sheet.colors, sheet, n + pose.index);
        final rn = await cellOf(sheet.normal, sheet, pose.index);
        final ln = await cellOf(sheet.normal, sheet, n + pose.index);
        var normals = 0, mirrored = 0;
        double rx = 0, lx = 0, shellR = 0, shellL = 0;
        var hr = 0, hl = 0, sr = 0, sl = 0;
        for (var i = 0; i < ra.length; i += 4) {
          final x = (i ~/ 4) % w, y = (i ~/ 4) ~/ w;
          final j = (y * w + (w - 1 - x)) * 4;
          // The same shape, mirrored.
          expect(la[j + 3], ra[i + 3], reason: '($x, $y)');
          if (ra[i + 3] == 0) continue;
          // Outline, marks and face mirrored as they are.
          if (!shading.contains(hex(ra, i)) && !shading.contains(hex(la, j))) {
            expect(hex(la, j), hex(ra, i), reason: '($x, $y)');
          }
          // Its shapes face mirrored too.
          normals++;
          if ((ln[j] - (255 - rn[i])).abs() <= 3) mirrored++;
          if (hex(ra, i) == highlight) {
            rx += x;
            hr++;
          }
          if (Palette.ramps['shell']!.any(
            (c) => (c.toARGB32() & 0xFFFFFF) == hex(ra, i),
          )) {
            shellR += x;
            sr++;
          }
        }
        for (var i = 0; i < la.length; i += 4) {
          if (la[i + 3] == 0) continue;
          final x = (i ~/ 4) % w;
          if (hex(la, i) == highlight) {
            lx += x;
            hl++;
          }
          if (Palette.ramps['shell']!.any(
            (c) => (c.toARGB32() & 0xFFFFFF) == hex(la, i),
          )) {
            shellL += x;
            sl++;
          }
        }
        expect(mirrored, greaterThan(normals * 0.9));
        // The shell's lit side is left of its middle either way: toward
        // the sun.
        expect(hr, greaterThan(5));
        expect(hl, greaterThan(hr * 0.7));
        expect(rx / hr, lessThan(shellR / sr));
        expect(lx / hl, lessThan(shellL / sl));
      }
      // Its feet stay on the same spot when it turns.
      expect(grown.footFacing(Facing.left).dx, grown.size.width - 19);

      // Walking left (to leftMid), it shows a left-facing walk frame, lit
      // where it's drawn.
      bug.wander.walkTo('leftMid', pauses: false);
      run(bug, game.critterShadows.single, 1);
      expect(bug.facing, Facing.left);
      expect(CritterPose.walk, contains(bug.pose));
      expect(bug.slot.cell, n + bug.pose.index);
      final tl = bug.topLeft;
      expect(tl.dx, bug.physicalAt.dx - grown.footFacing(Facing.left).dx);
      expect(bug.slot.offset, tl);
      expect(bug.position.x, closeTo(tl.dx, 1e-9));
      game.relight(0);
      final lit = await checkLit(
        game,
        await bug.slot.batch.pixelsOf(bug.slot),
        tl,
        bug.hazeDepth,
      );
      expect(lit.checked, greaterThan(200));
    },
  );

  testWithGame<TerrariumGame>(
    'flying, it\'s drawn up off the ground, sorted by the ground under it',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final shadow = game.critterShadows.single;
      final scale = game.fit!.scale;
      bug.wander.flyTo('rockEast');
      var up = 0;
      for (var t = 0.0; t < 40 && bug.wander.flying; t += 1 / 30) {
        run(bug, shadow, 1 / 30);
        final foot = grown.footFacing(bug.facing);
        // Heaving with its wings (CritterSprite.riseOf).
        expect(
          bug.topLeft.dy,
          closeTo(bug.physicalAt.dy - foot.dy - bug.rise, 1e-9),
        );
        expect(
          bug.physicalAt.dx,
          closeTo(((bug.at.dx + bug.drift) * scale).round() / scale, 1e-9),
        );
        expect(
          bug.physicalAt.dy,
          closeTo(((bug.at.dy - bug.lift) * scale).round() / scale, 1e-9),
        );
        // Sorted and hazed by the ground under it, not where it's drawn.
        expect(bug.footY, bug.at.dy);
        expect(bug.priority, Depth.of(bug.at.dy));
        expect(
          bug.slot.cell,
          bug.facing.index * CritterPose.values.length + bug.pose.index,
        );
        if (bug.lift > 10) {
          up++;
          expect(bug.pose.airborne, isTrue);
        }
        // Its shadow stays on the ground under it, smaller and fainter
        // the higher it is.
        final cast = shadow.shadow;
        expect(shadow.lift, bug.lift.roundToDouble());
        expect(
          cast.halfWidth,
          CritterShadow.high(grown.shadow, bug.lift.roundToDouble()).halfWidth,
        );
        if (bug.lift >= FootShadow.raisedFull) {
          expect(cast.halfWidth, lessThan(grown.shadow.halfWidth * 0.8));
        }
        expect(
          shadow.feet,
          Offset(bug.at.dx.roundToDouble(), bug.at.dy.roundToDouble()),
        );
        expect(
          ui.Offset(shadow.x, shadow.y),
          CritterShadow.areaAt(cast, shadow.feet).topLeft,
        );
      }
      expect(up, greaterThan(20));
      expect(bug.wander.node, 'rockEast');
      expect(bug.lift, 0);
    },
  );

  testWithGame<TerrariumGame>(
    'it glides along the paths by whole screen pixels, sorted as it goes',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final shadow = game.critterShadows.single;
      final scale = game.fit!.scale;
      bug.wander.walkTo('back', pauses: false);
      final route = map.route('middleWest', 'back')!;
      expect(route, ['middleWest', 'left', 'leftMid', 'back']);
      var last = bug.at;
      var moves = 0, bobs = 0;
      for (var t = 0.0; t < 40 && bug.wander.walking; t += 1 / 30) {
        bug.update(1 / 30);
        shadow.update(1 / 30);
        if (bug.at != last) moves++;
        expect(
          (bug.at - last).distance,
          lessThanOrEqualTo(Wander.speed / 30 + 1e-9),
        );
        // Drawn on a whole physical pixel, so it's crisp.
        expect(
          bug.position.x * scale,
          closeTo((bug.position.x * scale).roundToDouble(), 1e-6),
        );
        expect(
          bug.position.y * scale,
          closeTo((bug.position.y * scale).roundToDouble(), 1e-6),
        );
        // On the walk's passing frames its body bounces up (and sinks a
        // touch on its planted ones); the row it sorts by stays where its
        // feet are.
        final bob = CritterSprite.riseOf(bug.pose, scale);
        if (bob > 0) bobs++;
        expect(
          bug.position.y + grown.foot.dy,
          closeTo(bug.physicalAt.dy - bob, 1e-9),
        );
        expect(bug.priority, Depth.of(bug.map.sortRowAt(bug.at)));
        expect(bug.hazeDepth, SceneLight.depthOfRow(bug.at.dy.roundToDouble()));
        expect(shadow.priority, lessThan(bug.priority));
        // Its shadow keeps to the art's grid.
        expect(shadow.position.x, shadow.position.x.roundToDouble());
        last = bug.at;
      }
      expect(bug.wander.walking, isFalse);
      expect(bug.at, map.node('back').at);
      expect(bug.wander.node, 'back');
      expect(moves, greaterThan(100), reason: 'many small moves, not hops');
      expect(bobs, greaterThan(moves / 4), reason: 'it bobs as it steps');
      // Up at the back it's further off, so more of it is hazed, and it's
      // behind the mushroom.
      expect(bug.hazeDepth, greaterThan(SceneLight.depthOfRow(181)));
      expect(bug.priority, lessThan(game.plantSprites.single.priority));
      // Its shadow went with it.
      expect(
        shadow.position.x,
        CritterShadow.areaAt(grown.shadow, bug.at).left,
      );
    },
  );

  testWithGame<TerrariumGame>(
    'its shadow darkens the ground under it, on the art\'s own ramps',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final shadow = game.critterShadows.single;
      final area = CritterShadow.areaAt(grown.shadow, bug.at);
      expect(shadow.area, area);
      // Nothing is baked into the art's contact shadows for it.
      final file = await bytesOf(await decode(TerrariumArt.occlusionFile));
      final art = await bytesOf(game.litArt.occlusion);
      final aw = game.litArt.occlusion.width;
      // The art's maps are its own pixels, d to an art pixel each way.
      final d = game.artDensity;
      ui.Offset artAt(int x, int y) => ui.Offset((x + 0.5) / d, (y + 0.5) / d);
      final plant = testContent.plant('mushroom').shadow;
      final spot = game.plantFeet.single;
      for (var i = 0; i < file.length; i += 4) {
        if (art[i] > file[i]) {
          final p = artAt((i ~/ 4) % aw, (i ~/ 4) ~/ aw);
          expect(plant.stepsAt(spot, p), greaterThan(0));
        }
      }
      // The art lit without it, then with it added to its contact shadows.
      game.reduceMotion = true;
      game.litArt.relight(game, 0);
      final under = await bytesOf(game.litArt.image);
      game.relight(0);
      final shades = await bytesOf(game.litArt.shadows);
      final out = await bytesOf(game.litArt.image);
      // Hills sorted in front of it cut it out, so they still cover it.
      bool hidden(ui.Offset p) => game.occluderSprites.any(
        (o) =>
            o.priority > shadow.priority &&
            o.occluder.contains(p) &&
            o.image.width > 0,
      );
      var darker = 0, added = 0, cut = 0;
      double lum(Uint8List b, int i) =>
          0.2126 * b[i] + 0.7152 * b[i + 1] + 0.0722 * b[i + 2];
      for (var y = area.top.toInt() * d; y < area.bottom * d; y++) {
        for (var x = area.left.toInt() * d; x < area.right * d; x++) {
          final j = (y * aw + x) * 4;
          final p = artAt(x, y);
          final steps = grown.shadow.stepsAt(bug.at, p);
          // Never lighter than the art's own contact shadow.
          expect(shades[j], greaterThanOrEqualTo(art[j]), reason: '$p');
          expect(lum(out, j), lessThanOrEqualTo(lum(under, j) + 1));
          if (steps - art[j] / 255 * 3 < 1) continue;
          if (hidden(p) && shades[j] == art[j]) {
            cut++;
            continue;
          }
          // Where the shadow adds a step or more to the ground's own
          // contact shadow, the ground steps darker.
          added++;
          // The oval's gradient has a few stops: near, not exact.
          expect(shades[j], closeTo(steps / 3 * 255, 8), reason: '$p');
          if (lum(out, j) < lum(under, j) - 2) darker++;
        }
      }
      // At middleWest the hill in front of it (leftMidHill) covers part of
      // its shadow; the rest darkens the path.
      expect(added + cut, greaterThan(20));
      expect(added, greaterThan(8));
      expect(cut, greaterThan(0));
      expect(darker, greaterThan(added * 0.6));
      // Outside the oval, nothing changes.
      for (var i = 0; i < art.length; i += 4) {
        final x = (i ~/ 4) % aw, y = (i ~/ 4) ~/ aw;
        if (area.contains(artAt(x, y))) continue;
        expect(shades[i], art[i]);
      }
    },
  );

  testWithGame<TerrariumGame>(
    'cruising high toward the window, its shadow still darkens the ground',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final shadow = game.critterShadows.single;
      double lum(Uint8List b, int i) =>
          0.2126 * b[i] + 0.7152 * b[i + 1] + 0.0722 * b[i + 2];
      // The beams hold still, so only its shadow changes the lit art.
      game.reduceMotion = true;
      bug.wander.flyTo('rockEast');
      final counts = <int>[];
      var since = 0.0;
      for (var t = 0.0; t < 40 && bug.wander.flying; t += 1 / 30) {
        run(bug, shadow, 1 / 30);
        since += 1 / 30;
        if (!(bug.wander.flight?.cruising ?? false) || bug.lift < 50) continue;
        if (since < 0.5) continue;
        since = 0;
        final cast = shadow.shadow;
        expect(cast.halfWidth, lessThan(grown.shadow.halfWidth * 0.8));
        expect(cast.steps, greaterThan(grown.shadow.steps * 0.9));
        // The art lit without it, then with it.
        game.litArt.relight(game, 0);
        final under = await bytesOf(game.litArt.image);
        game.relight(0);
        final out = await bytesOf(game.litArt.image);
        final aw = game.litArt.image.width;
        final d = game.artDensity;
        final area = shadow.area;
        var darker = 0;
        for (var y = area.top.toInt() * d; y < area.bottom * d; y++) {
          for (var x = area.left.toInt() * d; x < area.right * d; x++) {
            final j = (y * aw + x) * 4;
            if (lum(out, j) < lum(under, j) - 2) darker++;
          }
        }
        counts.add(darker ~/ (d * d)); // in art pixels
      }
      expect(counts.length, greaterThan(5));
      counts.sort();
      // Most of the way, a dot of ground a dozen pixels wide, a step or two
      // darker: it reads.
      // (Over a hill's foot, already dark, less of it shows.)
      expect(counts[counts.length ~/ 2], greaterThanOrEqualTo(30));
      expect(counts.first, greaterThan(4));
    },
  );

  testWithGame<TerrariumGame>(
    'resting, it plays its idle loop, and holds still with Reduce Motion',
    () => TerrariumGame(random: math.Random(1)),
    (game) async {
      await game.ready();
      final bug = game.critterSprites.single;
      final shadow = game.critterShadows.single;
      final seen = <CritterPose>{};
      for (var t = 0.0; t < 60; t += 1 / 30) {
        run(bug, shadow, 1 / 30);
        seen.add(bug.pose);
        expect(
          bug.slot.cell,
          bug.facing.index * CritterPose.values.length + bug.pose.index,
        );
      }
      // Every pose on the ground (it doesn't fly yet).
      expect(
        seen,
        containsAll(CritterPose.values.take(CritterPose.walk7.index + 1)),
        reason: 'in a minute',
      );

      game.reduceMotion = true;
      for (var t = 0.0; t < 30; t += 1 / 30) {
        run(bug, shadow, 1 / 30);
        // Still, it may be standing by the plant with its curious face (a
        // face, not motion; turning to it first), but it never fidgets.
        if (!bug.wander.travelling) {
          expect(
            bug.pose,
            bug.wander.turning
                ? anyOf(CritterPose.rest, CritterPose.front)
                : bug.wander.lookingAtPlant
                ? CritterPose.curious
                : CritterPose.rest,
          );
        }
      }
    },
  );
}
