import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/scene_light.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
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

  test('every critter\'s sprite and maps share its canvas', () async {
    for (final type in CritterType.all) {
      final look = type.look;
      for (final file in [
        look.sprite,
        look.normal,
        look.occlusion,
        look.haze,
      ]) {
        expect(File('assets/images/$file').existsSync(), isTrue, reason: file);
        final image = await decode(file);
        expect(image.width, type.size.width, reason: file);
        expect(image.height, type.size.height, reason: file);
      }
      // Its feet are on the canvas's bottom row.
      expect(type.foot.dy, type.size.height);
      final px = await bytesOf(await decode(look.sprite));
      final w = type.size.width.toInt();
      final bottom = (type.size.height.toInt() - 1) * w * 4;
      expect(
        [for (var x = 0; x < w; x++) px[bottom + x * 4 + 3]].contains(255),
        isTrue,
      );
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

  testWithGame<TerrariumGame>(
    'the ladybug stands on its path node, lit like the jar',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      expect(game.critterSprites, hasLength(1));
      final bug = game.critterSprites.single;
      final at = map.node('middleWest').at;
      expect(bug.at, at);
      expect(bug.position.x + ladybug.foot.dx, at.dx);
      expect(bug.position.y + ladybug.foot.dy, at.dy);
      expect(bug.priority, Depth.of(at.dy));
      // Further forward than the mushroom, so it draws in front.
      expect(bug.priority, greaterThan(game.plantSprites.single.priority));
      expect(bug.hazeDepth, SceneLight.depthOfRow(at.dy));
      expect(bug.hazeDepth, greaterThan(0));

      final lit = await checkLit(
        game,
        bug.pass,
        ui.Offset(bug.position.x, bug.position.y),
        bug.hazeDepth,
      );
      expect(lit.checked, greaterThan(200));
      expect(lit.stepped, greaterThan(20));
      expect(lit.shaded, greaterThan(5), reason: 'its underside');
      expect(lit.lessHaze, greaterThan(40), reason: 'outline and marks');
    },
  );

  testWithGame<TerrariumGame>(
    'the ladybug\'s shadow is drawn into the art\'s contact shadows',
    () => TerrariumGame(plants: const []),
    (game) async {
      await game.ready();
      final file = await bytesOf(await decode(TerrariumArt.occlusionFile));
      final used = await bytesOf(game.litArt.occlusion);
      final w = game.litArt.occlusion.width;
      final at = map.node('middleWest').at;
      var darker = 0;
      for (var i = 0; i < file.length; i += 4) {
        if (used[i] > file[i]) {
          darker++;
          final x = (i ~/ 4) % w + 0.5, y = (i ~/ 4) ~/ w + 0.5;
          expect(ladybug.shadow.stepsAt(at, ui.Offset(x, y)), greaterThan(0));
        }
      }
      expect(darker, greaterThan(20));
    },
  );
}
