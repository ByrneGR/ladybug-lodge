import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/scout_visit.dart';
import 'package:little_critters/art/bug_closeups.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/intro/intro_art.dart';
import 'package:little_critters/scene/layers/room_cat.dart';
import 'package:little_critters/scene/ladder.dart';
import 'package:little_critters/scene/terrain_ground.dart';
import 'package:little_critters/scene/layers/tree_sway.dart';
import 'package:little_critters/scene/window_days.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/terrarium_map.dart';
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

  test('the room round the planter repeats with no seams', () async {
    // `room_around` in `build_planter.py`: the plain wall above the art
    // and beside it down to the baseboard, and below the baseboard the
    // floor under the planter, tiled every 40 rows (`TATAMI_ROWS`), so the
    // room runs on with no seam however tall the screen.
    final (image, px) = await pixelsOf(
      'assets/images/${TerrariumArt.roomFile}',
    );
    final w = image.width;
    int at(int x, int y) {
      final i = (y * w + x) * 4;
      return px[i] << 16 | px[i + 1] << 8 | px[i + 2];
    }

    final ox = -TerrariumArt.roomOrigin.dx.toInt();
    final oy = -TerrariumArt.roomOrigin.dy.toInt();
    final below = oy + TerrariumArt.size.height.toInt();
    final wall = at(0, 0);
    for (var y = 0; y < oy + 200; y++) {
      for (final x in [0, ox - 1, w - 1]) {
        expect(at(x, y), wall, reason: 'wall at ($x, $y)');
      }
    }
    for (var y = below + 40; y < image.height; y++) {
      for (var x = 0; x < w; x++) {
        expect(at(x, y), at(x, y - 40), reason: 'at ($x, $y)');
      }
    }
    // Beside the art, away from the planter's shadow (which reaches a few
    // pixels past the art's sides).
    for (var y = oy + 209 + 40; y < below; y++) {
      for (final x in [0, w - 1]) {
        expect(at(x, y), at(x, y - 40), reason: 'at ($x, $y)');
      }
    }
    image.dispose();
  });

  test('the floor is a dark walnut, plainly darker than the wall', () async {
    // `refloor` in `build_planter.py`: the painting's straw tatami was the
    // wall's tan a little lighter, so the two read as one. A dark floor
    // under the light wall sets the planter off. Its mats' cloth borders
    // are painted out: no dark lines run down the floor.
    final (image, px) = await pixelsOf(
      'assets/images/${TerrariumArt.roomFile}',
    );
    double luma(int x, int y) {
      final i = (y * image.width + x) * 4;
      return 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
    }

    var floor = 0.0;
    var n = 0;
    for (var y = image.height - 40; y < image.height; y++) {
      for (var x = 0; x < image.width; x += 4) {
        floor += luma(x, y);
        n++;
      }
    }
    floor /= n;
    expect(floor, lessThan(luma(0, 0) * 0.7));
    final row = image.height - 1;
    final darkest = [for (var x = 0; x < image.width; x++) luma(x, row)]
        .reduce((a, b) => a < b ? a : b);
    expect(darkest, greaterThan(floor * 0.75), reason: 'no dark seams');
    final i = ((image.height - 1) * image.width + 0) * 4;
    expect(px[i], greaterThan(px[i + 2]), reason: 'a warm brown');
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
        TerrariumArt.seaFile,
      ])
        name: TerrariumArt.size,
      TerrariumArt.roomFile: TerrariumArt.roomSize,
    };
    // Each other day through the window: its view over the opening, and its
    // clouds where the midday's are, the art's size.
    for (final day in WindowDays.all) {
      if (day.viewFile case final view?) want[view] = TerrariumArt.view.size;
      if (day.cloudsFile case final clouds?) want[clouds] = TerrariumArt.size;
    }
    // The near trees' crowns that lean with the breeze, over the view.
    want[TreeSway.crownsFile] = TerrariumArt.view.size;
    // The Terrain tool's ground and its patches, laid over the art.
    // The days' turn order is a coarse pixel each, over the view from the
    // coarse row at or over its top.
    final c = TerrariumArt.coarse;
    final view = TerrariumArt.view;
    want[Dissolve.file] = ui.Size(
      view.width / c,
      ((view.bottom / c).ceil() - (view.top / c).floor()).toDouble(),
    );
    want[TerrainGround.patchFile] = TerrariumArt.size;
    for (final t in testContent.terrains.where((t) => !t.base)) {
      for (final f in [t.file, t.normalFile, t.occlusionFile]) {
        want[f] = TerrariumArt.size;
      }
    }
    // The room's cat: its body's frames, then its tail's under them.
    want[RoomCat.file] = ui.Size(
      RoomCat.bodySize.width * CatPose.values.length,
      RoomCat.bodySize.height + RoomCat.tailSize.height,
    );
    // And on its feet, a frame a move.
    want[RoomCat.movesFile] = ui.Size(
      RoomCat.moveSize.width * CatMove.values.length,
      RoomCat.moveSize.height,
    );
    // The opening's view of the town, the window's painting shrunk.
    want['intro/town.png'] = const ui.Size(480, 360);
    // Scout, at her painting's own pixels: her, her basket's front, her
    // wings' frames and her portrait.
    const scout = IntroArt.courierSize;
    want['intro/scout.png'] = scout;
    want['intro/scout_basket.png'] = scout;
    want['intro/scout_wings.png'] = ui.Size(
      scout.width * IntroArt.wingFrames,
      scout.height,
    );
    want['intro/scout_portrait.png'] = const ui.Size(46, 46);
    want['intro/scout_portrait_talk.png'] = const ui.Size(46, 46);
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
    for (final thing in testContent.things) {
      final sheet = ui.Size(
        thing.size.width * thing.frames.length,
        thing.size.height,
      );
      for (final name in [
        thing.sheet,
        thing.normal,
        thing.occlusion,
        thing.haze,
      ]) {
        want[name] = sheet;
      }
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
    // A bug up close, on its card: every stage's frames in rows.
    for (final stage in testContent.critters.expand((c) => c.stages)) {
      final sheet = stage.look.sprite.split('/').last.split('.').first;
      final closeup = BugCloseup.of[sheet];
      if (closeup == null) continue;
      want['critters/${sheet}_closeup.png'] = ui.Size(
        stage.size.width * BugCloseup.columns,
        stage.size.height * (closeup.frames / BugCloseup.columns).ceil(),
      );
    }
    // Debris: its looks side by side, then a row of them mirrored.
    for (final kind in testContent.debris) {
      final sheet = ui.Size(kind.size.width * kind.looks, kind.size.height * 2);
      for (final name in [kind.sheet, kind.normal, kind.occlusion, kind.haze]) {
        want[name] = sheet;
      }
    }
    // Visitors: their frames in rows, facing right then left, then the same
    // wearing their headlamps.
    for (final kind in testContent.visitors) {
      final sheet = ui.Size(
        kind.size.width * kind.columns,
        kind.size.height * 4 * (kind.frames.length / kind.columns).ceil(),
      );
      // No side past what every phone's graphics chip takes.
      expect(sheet.longestSide, lessThanOrEqualTo(4096), reason: kind.id);
      for (final name in [kind.sheet, kind.normal, kind.occlusion, kind.haze]) {
        want[name] = sheet;
      }
    }
    // The ladder the visitors climb: its frames beside the left side, then
    // a row of them mirrored.
    for (final name in [
      Ladder.sheet,
      Ladder.normal,
      Ladder.occlusion,
      Ladder.haze,
    ]) {
      want[name] = ui.Size(
        Ladder.size.width * Ladder.frames.length,
        Ladder.size.height * 2,
      );
    }
    // Scout's visit: every picture of her, in rows, as its track says.
    final track = ScoutTrack.fromJson(File(ScoutTrack.file).readAsStringSync());
    final cells = track.frames.map((f) => f.cell).reduce(math.max) + 1;
    final visit = ui.Size(
      track.cell.dx * track.columns,
      track.cell.dy * (cells / track.columns).ceil(),
    );
    expect(visit.longestSide, lessThanOrEqualTo(4096));
    want[ScoutTrack.sheetFile] = visit;
    // The boombox's CDs: a disc each, for the screens.
    for (final cd in testContent.cds) {
      want[cd.picture] = const ui.Size(20, 20);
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

  test('every plot is on clean moss', () async {
    // The terraces are moss drawn from data (`draw_moss`): under every
    // plot's soil patch, and a little round it, every pixel is one of the
    // moss's greens, with no stone, stair or stray color from the
    // painting.
    final (image, px) = await pixelsOf('assets/images/${TerrariumArt.artFile}');
    final w = image.width;
    final moss = {
      for (final c in Palette.ramps['turf']!) c.toARGB32() & 0xFFFFFF,
    };
    for (final plot in TerrariumMap.planter.plots) {
      final r = plot.patch.inflate(3);
      for (var y = r.top.toInt(); y < r.bottom; y++) {
        for (var x = r.left.toInt(); x < r.right; x++) {
          final i = (y * w + x) * 4;
          final c = px[i] << 16 | px[i + 1] << 8 | px[i + 2];
          expect(moss, contains(c), reason: '${plot.id}: not moss at ($x, $y)');
        }
      }
    }
    image.dispose();
  });

  test('the moss is shaded: soft patches, darker at the rim', () async {
    // `draw_moss` steps the greens along their ramp: broad soft patches,
    // and darker moss along the rim and under the walls.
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

    // Each terrace's rows away from its walls.
    const rows = [(200, 250), (320, 370), (450, 540)];
    var edge = 0.0, edges = 0, middle = 0.0, middles = 0;
    for (final (top, bottom) in rows) {
      for (var y = top; y < bottom; y++) {
        var left = 0, right = w - 1;
        while (at(left, y) == null) {
          left++;
        }
        while (at(right, y) == null) {
          right--;
        }
        for (var x = left; x < left + 3; x++) {
          edge += at(x, y)!;
          edges++;
        }
        for (var x = right - 2; x <= right; x++) {
          edge += at(x, y)!;
          edges++;
        }
        for (var x = 120; x < 232; x++) {
          final s = at(x, y);
          if (s == null) continue;
          middle += s;
          middles++;
        }
      }
    }
    expect(middle / middles - edge / edges, greaterThan(1.5));

    // Patches: 24-pixel blocks of the front terrace differ by a step or so.
    final means = <double>[];
    for (var y0 = 440; y0 < 540; y0 += 24) {
      for (var x0 = 60; x0 < 290; x0 += 24) {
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
    expect(means.reduce(math.max) - means.reduce(math.min), greaterThan(0.8));
    image.dispose();
  });

  test('each terrace is level: a plot row sits wholly on one terrace', () {
    // The walls are the only steps: no plot's patch reaches a wall.
    for (final plot in TerrariumMap.planter.plots) {
      for (final wall in TerrariumMap.planter.occluders) {
        expect(
          plot.patch.overlaps(wall.bounds),
          isFalse,
          reason: '${plot.id} and ${wall.id}',
        );
      }
    }
    expect(MossBed.plotWidth, 52);
  });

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
