import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/lodge_map.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';

/// An image's pixels, read from [path].
Future<(ui.Image, List<int>)> pixelsOf(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  return (image, (await image.toByteData())!.buffer.asUint8List().toList());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the room\'s tatami floor repeats with no seams', () async {
    // The floor is drawn from data (`build_lodge.py`'s `tatami`): its mats
    // repeat every two squares (128 across, 104 down). A floor patched
    // together from the painting showed seams and stepped borders.
    final (image, px) = await pixelsOf(
      'assets/images/${TerrariumArt.roomFile}',
    );
    final w = image.width;
    int at(int x, int y) {
      final i = (y * w + x) * 4;
      return px[i] << 16 | px[i + 1] << 8 | px[i + 2];
    }

    // Below the planter, across the whole room.
    final below = (-TerrariumArt.roomOrigin.dy + TerrariumArt.size.height)
        .toInt();
    for (var y = below + 104; y < image.height; y++) {
      for (var x = 0; x < w; x++) {
        expect(at(x, y), at(x, y - 104), reason: 'at ($x, $y)');
        if (x >= 128) expect(at(x, y), at(x - 128, y), reason: 'at ($x, $y)');
      }
    }
    // Beside the planter, off the art's left side.
    final top = (-TerrariumArt.roomOrigin.dy + 167).toInt();
    for (var y = top + 104; y < below; y++) {
      for (var x = 0; x < -TerrariumArt.roomOrigin.dx; x++) {
        expect(at(x, y), at(x, y - 104), reason: 'at ($x, $y)');
      }
    }
    image.dispose();
  });

  test('every shipped image is at the game\'s own pixel', () async {
    // One pixel of every image is one of the game's: nothing is drawn
    // scaled up or down. An image at another scale (an old coarse sheet,
    // say) would be drawn the wrong size, so this fails on it.
    Future<ui.Size> sizeOf(String name) async {
      final codec = await ui.instantiateImageCodec(
        File('assets/images/$name').readAsBytesSync(),
      );
      final image = (await codec.getNextFrame()).image;
      final size = ui.Size(image.width.toDouble(), image.height.toDouble());
      image.dispose();
      return size;
    }

    final want = <String, ui.Size>{
      for (final name in [
        TerrariumArt.artFile,
        TerrariumArt.normalFile,
        TerrariumArt.occlusionFile,
        TerrariumArt.depthFile,
        TerrariumArt.cloudsFile,
        TerrariumArt.skyFile,
      ])
        name: TerrariumArt.size,
      TerrariumArt.roomFile: TerrariumArt.roomSize,
      TerrariumArt.water.file: ui.Size(
        TerrariumArt.water.rect.width * TerrariumArt.water.frames,
        TerrariumArt.water.rect.height,
      ),
    };
    void maps(PlantStage look, ui.Size size) {
      for (final name in [
        look.sprite,
        look.normal,
        look.occlusion,
        look.haze,
      ]) {
        want[name] = size;
      }
    }

    for (final plant in testContent.plants) {
      for (final look in plant.looks) {
        maps(look, plant.size);
      }
      maps(plant.patch.maps, plant.patch.size);
    }
    for (final critter in testContent.critters) {
      for (final stage in critter.stages) {
        final sheet = ui.Size(
          stage.size.width * stage.poses.length,
          stage.size.height,
        );
        for (final facing in Facing.values) {
          final look = stage.look.facing(facing);
          for (final name in [
            look.sprite,
            look.normal,
            look.occlusion,
            look.haze,
          ]) {
            want[name] = sheet;
          }
        }
      }
    }
    // Debris: its looks side by side, then a row of them mirrored.
    for (final kind in testContent.debris) {
      final sheet = ui.Size(kind.size.width * kind.looks, kind.size.height * 2);
      for (final name in [kind.sheet, kind.normal, kind.occlusion, kind.haze]) {
        want[name] = sheet;
      }
    }
    for (final MapEntry(key: name, value: size) in want.entries) {
      expect(await sizeOf(name), size, reason: name);
    }
    // And nothing else ships but the light ramps (a row per step, a column
    // per color) and the toolbar's icons, which are UI, not the jar.
    final shipped = [
      for (final f in Directory('assets/images').listSync(recursive: true))
        if (f is File && f.path.endsWith('.png'))
          f.path.substring('assets/images/'.length),
    ];
    for (final name in shipped) {
      if (name.startsWith('icons/') || name.endsWith('ramps.png')) continue;
      expect(want.keys, contains(name), reason: '$name has no size to check');
    }
  });

  test('the planter\'s moss is a clean slate: no paths, only moss', () async {
    // The floor is one flat painting of moss (`moss_floor.webp`), so there
    // is somewhere plain to plant. Every pixel of the planter's inside
    // that isn't a prop is one of the moss's greens: no dirt paths, no
    // stray colors from the painting.
    final (image, px) = await pixelsOf('assets/images/${TerrariumArt.artFile}');
    final w = image.width;
    final moss = {
      for (final c in Palette.ramps['turf']!) c.toARGB32() & 0xFFFFFF,
    };
    final props = [for (final o in lodgeMap.occluders) o.bounds.inflate(2)];
    final [backLeft, backRight, frontRight, frontLeft] =
        TerrariumArt.mossInside;
    // Two pixels in from the walls, where their seam is.
    for (var y = backLeft.dy.round() + 2; y < frontLeft.dy - 2; y++) {
      final t = (y - backLeft.dy) / (frontLeft.dy - backLeft.dy);
      final left = backLeft.dx + (frontLeft.dx - backLeft.dx) * t + 2;
      final right = backRight.dx + (frontRight.dx - backRight.dx) * t - 2;
      for (var x = left.ceil(); x < right; x++) {
        final p = ui.Offset(x + 0.5, y + 0.5);
        if (props.any((r) => r.contains(p))) continue;
        final i = (y * w + x) * 4;
        final c = px[i] << 16 | px[i + 1] << 8 | px[i + 2];
        expect(moss, contains(c), reason: 'not moss at ($x, $y)');
      }
    }
    image.dispose();
  });

  test('the moss is shaded: broad patches, darker at the walls', () async {
    // `shade_moss` steps the greens along their ramp, so the field isn't
    // one flat color: blocks of it differ by several steps, and the moss
    // along the walls is darker than the middle's.
    final (image, px) = await pixelsOf('assets/images/${TerrariumArt.artFile}');
    final w = image.width;
    final ramp = Palette.ramps['turf']!;
    final step = {
      for (var i = 0; i < ramp.length; i++) ramp[i].toARGB32() & 0xFFFFFF: i,
    };
    int? at(int x, int y) {
      final i = (y * w + x) * 4;
      return step[px[i] << 16 | px[i + 1] << 8 | px[i + 2]];
    }

    final props = [for (final o in lodgeMap.occluders) o.bounds.inflate(16)];
    final [backLeft, backRight, frontRight, frontLeft] =
        TerrariumArt.mossInside;
    var edge = 0.0, edges = 0, middle = 0.0, middles = 0;
    for (var y = backLeft.dy.round() + 20; y < frontLeft.dy - 20; y++) {
      final t = (y - backLeft.dy) / (frontLeft.dy - backLeft.dy);
      final left = (backLeft.dx + (frontLeft.dx - backLeft.dx) * t).ceil();
      final right = (backRight.dx + (frontRight.dx - backRight.dx) * t).floor();
      for (final x in [
        for (var x = left; x < left + 4; x++) x,
        for (var x = right - 4; x < right; x++) x,
      ]) {
        final s = at(x, y);
        if (s == null ||
            props.any((r) => r.contains(ui.Offset(x + .5, y + .5)))) {
          continue;
        }
        edge += s;
        edges++;
      }
      final third = (right - left) ~/ 3;
      for (var x = left + third; x < right - third; x++) {
        final s = at(x, y);
        if (s == null) continue;
        middle += s;
        middles++;
      }
    }
    expect(middle / middles - edge / edges, greaterThan(2.8));

    // Patches: 24-pixel blocks of the middle differ by several steps (the painting alone, about two).
    final means = <double>[];
    for (var y0 = 300; y0 < 600; y0 += 24) {
      for (var x0 = 110; x0 < 240; x0 += 24) {
        var sum = 0, n = 0;
        for (var y = y0; y < y0 + 24; y++) {
          for (var x = x0; x < x0 + 24; x++) {
            final s = at(x, y);
            if (s == null) continue;
            sum += s;
            n++;
          }
        }
        if (n > 0) means.add(sum / n);
      }
    }
    expect(means.reduce(math.max) - means.reduce(math.min), greaterThan(3.5));
    image.dispose();
  });

  test('the back rim\'s top runs unbroken behind the waterfall', () async {
    // The waterfall is the blueprint's stand-in, and its crop took in the
    // blueprint's own rim behind its rocks, a step darker than the one
    // `draw_rims` draws, over it (`STAND_IN_NO_WOOD`). Past the log, the
    // rim's top shows no stretch of darker wood: only a rock's outline.
    final (image, px) = await pixelsOf('assets/images/${TerrariumArt.artFile}');
    final w = image.width;
    final log = lodgeMap.occluders.firstWhere((o) => o.id == 'log');
    final from = log.outline.map((p) => p.dx).reduce(math.max).ceil() + 1;
    final inside = TerrariumArt.mossInside;
    final top = inside.first.dy.round();
    for (var y = top - 12; y < top - 8; y++) {
      var run = 0;
      for (var x = from; x < inside[1].dx; x++) {
        final i = (y * w + x) * 4;
        final (r, g, b) = (px[i], px[i + 1], px[i + 2]);
        final darkWood = r > g + 25 && g > b + 10 && r < 200;
        run = darkWood ? run + 1 : 0;
        expect(run, lessThan(4), reason: 'darker wood at ($x, $y)');
      }
    }
  });

  // Within two pixels while the window is the blueprint's stand-in (its
  // own piece will be drawn centered).
  test('the window is centered over the planter, like it is on screen', () {
    final panes = TerrariumArt.windowPanes;
    final left = panes.map((p) => p.left).reduce((a, b) => a < b ? a : b);
    final right = panes.map((p) => p.right).reduce((a, b) => a > b ? a : b);
    final glass = TerrariumArt.glass.outerRect;
    expect((left + right) / 2, closeTo(glass.center.dx, 2));
    expect((left + right) / 2, closeTo(TerrariumArt.size.width / 2, 2));
  });

  test('no other color lights into the town\'s ink', () async {
    final (ramps, px) = await pixelsOf('assets/images/light_ramps.png');
    expect(ramps.width, Palette.all.length);
    final ink = Palette.ink0.toARGB32() & 0xFFFFFF;
    final own = Palette.all.indexOf(Palette.ink0);
    for (var c = 0; c < ramps.width; c++) {
      if (c == own) continue;
      for (var r = 0; r < ramps.height; r++) {
        final i = (r * ramps.width + c) * 4;
        final rgb = (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
        expect(rgb, isNot(ink), reason: 'column $c, row $r');
      }
    }
    ramps.dispose();
  });
}
