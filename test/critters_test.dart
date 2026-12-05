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
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wander.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'plants_test.dart' show bytesOf, checkLit, decode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.sunsetJar;
  const ladybug = CritterType.ladybug;

  test('the shader finds every palette color', () {
    // A color past its search isn't stepped along its ramp: the bug's
    // chitin, last in the palette, would light flat.
    expect(Palette.all.length, lessThanOrEqualTo(SceneLight.maxPaletteSize));
    final shader = File('shaders/light.frag').readAsStringSync();
    expect(
      shader,
      contains(
        'i < ${SceneLight.maxPaletteSize}; i++) {  // SceneLight.maxPaletteSize',
      ),
    );
  });

  test('every critter\'s sheet holds one frame per pose', () async {
    for (final type in CritterType.all) {
      final look = type.look;
      final w = type.size.width.toInt(), h = type.size.height.toInt();
      for (final file in [
        look.sprite,
        look.normal,
        look.occlusion,
        look.haze,
      ]) {
        expect(File('assets/images/$file').existsSync(), isTrue, reason: file);
        final image = await decode(file);
        expect(image.width, w * CritterPose.values.length, reason: file);
        expect(image.height, h, reason: file);
      }
      // In every frame on the ground its feet are on the canvas's bottom
      // row; flying, they're tucked up off it.
      expect(type.foot.dy, type.size.height);
      final px = await bytesOf(await decode(look.sprite));
      final sheet = w * CritterPose.values.length;
      for (final pose in CritterPose.values) {
        final left = type.frameLeft(pose).toInt();
        expect(
          [
            for (var x = left; x < left + w; x++)
              px[((h - 1) * sheet + x) * 4 + 3],
          ].contains(255),
          !pose.airborne,
          reason: '$pose',
        );
      }
    }
  });

  test('the ladybug\'s frames differ only where they move', () async {
    final px = await bytesOf(await decode(ladybug.look.sprite));
    final w = ladybug.size.width.toInt(), h = ladybug.size.height.toInt();
    final sheet = w * CritterPose.values.length;
    int at(CritterPose pose, int x, int y) {
      final i = (y * sheet + ladybug.frameLeft(pose).toInt() + x) * 4;
      return (px[i] << 24) | (px[i + 1] << 16) | (px[i + 2] << 8) | px[i + 3];
    }

    Set<(int, int)> changed(CritterPose pose) => {
      for (var y = 0; y < h; y++)
        for (var x = 0; x < w; x++)
          if (at(pose, x, y) != at(CritterPose.rest, x, y)) (x, y),
    };
    // A blink shuts both eyes: two pixels.
    expect(changed(CritterPose.blink), hasLength(2));
    // The canvas has room above the bug for its wings: its antenna tips
    // are the rest frame's top.
    final top = [
      for (var y = 0; y < h; y++)
        if ([for (var x = 0; x < w; x++) at(CritterPose.rest, x, y)]
            .any((c) => c & 0xFF != 0))
          y,
    ].first;
    expect(top, greaterThanOrEqualTo(6));
    // A twitch moves one antenna tip, up near the top.
    final twitch = changed(CritterPose.twitch);
    expect(twitch, isNotEmpty);
    expect(twitch.every((p) => p.$2 <= top + 4), isTrue);
    // Walking moves only the feet, on the bottom row.
    for (final pose in CritterPose.walk) {
      expect(changed(pose), isNotEmpty);
      expect(changed(pose).every((p) => p.$2 == h - 1), isTrue);
    }
    // Taking off and flying, its head holds still (everything right of
    // the shell, above the feet): only its shell, wings and legs move.
    final headLeft = ladybug.foot.dx.toInt() + 3;
    for (final pose in [...CritterPose.liftoff, ...CritterPose.fly]) {
      final moved = changed(pose);
      expect(moved, isNotEmpty, reason: '$pose');
      expect(
        moved.where((p) => p.$1 >= headLeft && p.$2 < h - 1),
        isEmpty,
        reason: '$pose',
      );
    }
    // Flying, its wings reach out above and behind the resting bug.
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
    // Breathing settles the whole bug a pixel lower.
    for (var y = 1; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (y < h - 1) {
          expect(at(CritterPose.breathe, x, y), at(CritterPose.rest, x, y - 1));
        }
      }
    }
  });

  test('the ladybug is drawn on the palette, in its own colors', () async {
    final px = await bytesOf(await decode(ladybug.look.sprite));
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
    final px = await bytesOf(await decode(ladybug.look.sprite));
    final normal = await bytesOf(await decode(ladybug.look.normal));
    final haze = await bytesOf(await decode(ladybug.look.haze));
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
      expect(bug.position.x + ladybug.foot.dx, at.dx);
      expect(bug.position.y + ladybug.foot.dy, at.dy);
      expect(bug.priority, Depth.of(at.dy));
      // Further forward than the mushroom, so it draws in front.
      expect(bug.priority, greaterThan(game.plantSprites.single.priority));
      expect(bug.hazeDepth, SceneLight.depthOfRow(at.dy));
      expect(bug.hazeDepth, greaterThan(0));
      // A pass per pose, facing each way.
      expect(bug.passes, hasLength(2 * CritterPose.values.length));
      expect(bug.pass.offset, ui.Offset(bug.position.x, bug.position.y));
      final lit = await checkLit(
        game,
        bug.pass,
        bug.pass.offset,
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
      final w = ladybug.size.width.toInt();
      int hex(Uint8List b, int i) => (b[i] << 16) | (b[i + 1] << 8) | b[i + 2];
      final shading = {
        for (final f in ['shell', 'blush'])
          for (final c in Palette.ramps[f]!) c.toARGB32() & 0xFFFFFF,
        Palette.chitin2.toARGB32() & 0xFFFFFF,
        Palette.chitin3.toARGB32() & 0xFFFFFF,
      };
      // The shell's brightest red: painted where the sun hits it.
      final highlight = Palette.shell4.toARGB32() & 0xFFFFFF;
      for (final pose in [CritterPose.rest, CritterPose.walk1]) {
        final right = bug.passes[pose.index], left = bug.passes[n + pose.index];
        final ra = await bytesOf(right.albedo), la = await bytesOf(left.albedo);
        final rn = await bytesOf(right.normal), ln = await bytesOf(left.normal);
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
          if (!shading.contains(hex(ra, i))) {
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
      expect(ladybug.footFacing(Facing.left).dx, ladybug.size.width - 22);

      // Walking left (to leftMid), it shows a left-facing walk frame, lit
      // where it's drawn.
      bug.wander.walkTo('leftMid', pauses: false);
      run(bug, game.critterShadows.single, 1);
      expect(bug.facing, Facing.left);
      expect(CritterPose.walk, contains(bug.pose));
      expect(bug.pass, same(bug.passes[n + bug.pose.index]));
      final tl = bug.topLeft;
      expect(tl.dx, bug.physicalAt.dx - ladybug.footFacing(Facing.left).dx);
      expect(bug.pass.offset, tl);
      expect(bug.position.x, closeTo(tl.dx, 1e-9));
      final lit = await checkLit(game, bug.pass, tl, bug.hazeDepth);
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
      for (var t = 0.0; t < 20 && bug.wander.flying; t += 1 / 30) {
        run(bug, shadow, 1 / 30);
        final foot = ladybug.footFacing(bug.facing);
        expect(bug.topLeft.dy, closeTo(bug.physicalAt.dy - foot.dy, 1e-9));
        expect(
          bug.physicalAt.dy,
          closeTo(((bug.at.dy - bug.lift) * scale).round() / scale, 1e-9),
        );
        // Sorted and hazed by the ground under it, not where it's drawn.
        expect(bug.footY, bug.at.dy);
        expect(bug.priority, Depth.of(bug.at.dy));
        expect(
          bug.pass,
          same(
            bug.passes[bug.facing.index * CritterPose.values.length +
                bug.pose.index],
          ),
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
          ladybug.shadow.raised(bug.lift.roundToDouble()).halfWidth,
        );
        if (bug.lift >= FootShadow.raisedFull) {
          expect(cast.halfWidth, lessThan(ladybug.shadow.halfWidth * 0.6));
        }
        expect(
          shadow.feet,
          Offset(bug.at.dx.roundToDouble(), bug.at.dy.roundToDouble()),
        );
        expect(
          shadow.pass!.offset,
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
      expect(route, ['middleWest', 'leftMid', 'back']);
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
        // On the walk's passing frames its body bobs up a screen pixel;
        // the row it sorts by stays where its feet are.
        final bob = CritterSprite.bobPoses.contains(bug.pose) ? 1 / scale : 0;
        if (bob > 0) bobs++;
        expect(
          bug.position.y + ladybug.foot.dy,
          closeTo(bug.physicalAt.dy - bob, 1e-9),
        );
        expect(bug.priority, Depth.of(bug.at.dy));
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
        CritterShadow.areaAt(ladybug.shadow, bug.at).left,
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
      final pass = shadow.pass!;
      final area = CritterShadow.areaAt(ladybug.shadow, bug.at);
      expect(pass.offset, area.topLeft);
      // Nothing is baked into the art's contact shadows for it any more.
      final file = await bytesOf(await decode(TerrariumArt.occlusionFile));
      final art = await bytesOf(game.litArt.occlusion);
      final aw = game.litArt.occlusion.width;
      final plant = PlantType.mushroomCluster.shadow;
      final spot = map.spot('center').at;
      for (var i = 0; i < file.length; i += 4) {
        if (art[i] > file[i]) {
          final p = ui.Offset((i ~/ 4) % aw + 0.5, (i ~/ 4) ~/ aw + 0.5);
          expect(plant.stepsAt(spot, p), greaterThan(0));
        }
      }
      // The patch is lit with the art's ramps: each pixel a palette color
      // a step or more darker than the lit art under it where the shadow
      // is deep, and clear where it doesn't reach.
      final out = await bytesOf(pass.image);
      final under = await bytesOf(game.litArt.image);
      final occ = await bytesOf(pass.occlusion);
      final w = pass.albedo.width;
      var darker = 0, clear = 0, added = 0;
      double lum(Uint8List b, int i) =>
          0.2126 * b[i] + 0.7152 * b[i + 1] + 0.0722 * b[i + 2];
      for (var i = 0; i < out.length; i += 4) {
        final x = (i ~/ 4) % w, y = (i ~/ 4) ~/ w;
        final p = ui.Offset(area.left + x + 0.5, area.top + y + 0.5);
        final steps = ladybug.shadow.stepsAt(bug.at, p);
        if (out[i + 3] == 0) {
          clear++;
          expect(steps, lessThan(0.6), reason: '($x, $y)');
          continue;
        }
        final j = ((area.top.toInt() + y) * aw + area.left.toInt() + x) * 4;
        expect(occ[i], greaterThanOrEqualTo(art[j]));
        expect(lum(out, i), lessThanOrEqualTo(lum(under, j) + 1));
        // Where the shadow adds a step or more to the ground's own
        // contact shadow, the ground steps darker.
        if (steps - art[j] / 255 * 3 >= 1) {
          added++;
          if (lum(out, i) < lum(under, j) - 2) darker++;
        }
      }
      expect(added, greaterThan(20));
      expect(darker, greaterThan(added * 0.6));
      expect(clear, greaterThan(0), reason: 'only the oval is drawn');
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
          bug.pass,
          same(
            bug.passes[bug.facing.index * CritterPose.values.length +
                bug.pose.index],
          ),
        );
      }
      // Every pose on the ground (it doesn't fly yet).
      expect(
        seen,
        containsAll(CritterPose.values.take(CritterPose.walk3.index + 1)),
        reason: 'in a minute',
      );

      game.reduceMotion = true;
      for (var t = 0.0; t < 30; t += 1 / 30) {
        run(bug, shadow, 1 / 30);
        if (!bug.wander.travelling) expect(bug.pose, CritterPose.rest);
      }
    },
  );
}
