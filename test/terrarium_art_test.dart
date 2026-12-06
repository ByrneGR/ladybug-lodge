import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';

import 'art_helper.dart';

/// An image's pixels, read from [path].
Future<(ui.Image, List<int>)> pixelsOf(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  return (image, (await image.toByteData())!.buffer.asUint8List().toList());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the art\'s density comes from its width', () {
    expect(TerrariumArt.densityOf(176), 1);
    expect(TerrariumArt.densityOf(352), 2);
    expect(() => TerrariumArt.densityOf(200), throwsArgumentError);
    expect(() => TerrariumArt.densityOf(528), throwsArgumentError);
  });

  test('the art and its maps are one size, at art pixels or fine', () async {
    Future<ui.Image> load(String name) async {
      final codec = await ui.instantiateImageCodec(
        File('assets/images/$name').readAsBytesSync(),
      );
      return (await codec.getNextFrame()).image;
    }

    final art = await load(TerrariumArt.artFile);
    final d = TerrariumArt.densityOf(art.width);
    expect(art.height, TerrariumArt.size.height * d);
    for (final name in [
      TerrariumArt.normalFile,
      TerrariumArt.occlusionFile,
      TerrariumArt.depthFile,
    ]) {
      final map = await load(name);
      expect((map.width, map.height), (art.width, art.height), reason: name);
    }
    // The window's layers stay at art pixels.
    for (final name in [
      TerrariumArt.cloudsFile,
      TerrariumArt.skyFile,
      TerrariumArt.hazeFile,
    ]) {
      final layer = await load(name);
      expect(layer.width, TerrariumArt.size.width, reason: name);
    }
  });

  test('the art ships with a fine floor and the window doubled', () async {
    final (art, px) = await pixelsOf('assets/images/${TerrariumArt.artFile}');
    expect(TerrariumArt.densityOf(art.width), 2);
    final w = art.width;
    int at(int x, int y) {
      final i = (y * w + x) * 4;
      return px[i] << 24 | px[i + 1] << 16 | px[i + 2] << 8 | px[i + 3];
    }

    bool whole(int ax, int ay) {
      final c = at(ax * 2, ay * 2);
      return at(ax * 2 + 1, ay * 2) == c &&
          at(ax * 2, ay * 2 + 1) == c &&
          at(ax * 2 + 1, ay * 2 + 1) == c;
    }

    // Above the floor (`WINDOW_BOTTOM` in build_background.py) every art
    // pixel is one color: the window is the art-pixel art doubled.
    const windowBottom = 126;
    for (var y = 0; y < windowBottom; y++) {
      for (var x = 0; x < TerrariumArt.size.width; x++) {
        expect(whole(x, y), isTrue, reason: '($x, $y)');
      }
    }
    // The floor is drawn in fine pixels: many art pixels hold two colors.
    var split = 0;
    for (var y = 140; y < 250; y++) {
      for (var x = 20; x < 156; x++) {
        if (!whole(x, y)) split++;
      }
    }
    expect(split, greaterThan(1000));
  });

  test('the window is centered over the jar, like the jar on screen', () {
    final panes = TerrariumArt.windowPanes;
    final left = panes.map((p) => p.left).reduce((a, b) => a < b ? a : b);
    final right = panes.map((p) => p.right).reduce((a, b) => a > b ? a : b);
    final glass = TerrariumArt.glass.outerRect;
    expect((left + right) / 2, closeTo(glass.center.dx, 1));
    expect((left + right) / 2, closeTo(TerrariumArt.size.width / 2, 1));
  });

  test('the lit town windows are in the lower panes', () {
    for (final w in TerrariumArt.townWindows) {
      expect(
        TerrariumArt.windowPanes.skip(2).any((p) => p.contains(w)),
        isTrue,
        reason: '$w',
      );
    }
  });

  test('the church steeple has a spire, a ledge and a lit window', () async {
    // Drawn by hand in build_background.py (`STEEPLE`): snapping loses it.
    final px = await artPixelsOf(TerrariumArt.artFile);
    final w = TerrariumArt.size.width.toInt();
    ui.Color at(int x, int y) {
      final i = (y * w + x) * 4;
      return ui.Color.fromARGB(px[i + 3], px[i], px[i + 1], px[i + 2]);
    }

    // The spire, from the finial down: one pixel, then never narrower,
    // centered over the tower.
    final widths = [
      for (var y = 96; y <= 101; y++)
        [for (var x = 116; x < 134; x++) at(x, y)]
            .where((c) => c == Palette.ink0)
            .length,
    ];
    expect(widths.first, 1, reason: 'a one-pixel finial');
    for (var k = 1; k < widths.length; k++) {
      expect(widths[k], greaterThanOrEqualTo(widths[k - 1]), reason: '$widths');
    }
    expect(at(124, 96), Palette.ink0, reason: 'the finial is centered');
    expect(at(124, 95), isNot(Palette.ink0), reason: 'sky above the finial');

    // A ledge that catches the light and sticks out past the tower.
    final ledge = [for (var x = 116; x < 134; x++) at(x, 102)]
        .where((c) => c == Palette.rose4)
        .length;
    expect(ledge, greaterThan(widths.last));

    // The tower, lit on the left and shaded on the right (as dark as the
    // town's shade), with its window, which glows like the town's.
    expect(at(122, 106), Palette.rose2);
    expect(at(126, 106), Palette.dusk0);
    expect(at(124, 104), Palette.glow3);
    expect(at(123, 104), Palette.rose1);
    expect(at(125, 104), Palette.rose1);
    expect(TerrariumArt.townWindows, contains(const ui.Offset(124.5, 105)));
  });

  test('the town has dark roof outlines, and only the town', () async {
    // build_background.py (`darken_town`): the painting's roof lines are
    // hardly darker than the walls, so they step down to ink.
    final px = await artPixelsOf(TerrariumArt.artFile);
    final w = TerrariumArt.size.width.toInt();
    final h = TerrariumArt.size.height.toInt();
    ui.Color at(int x, int y) {
      final i = (y * w + x) * 4;
      return ui.Color.fromARGB(px[i + 3], px[i], px[i + 1], px[i + 2]);
    }

    final lower = TerrariumArt.windowPanes.skip(2).toList();
    final inkIn = List.filled(lower.length, 0);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (at(x, y) != Palette.ink0) continue;
        final pane = lower.indexWhere(
          (p) => p.contains(ui.Offset(x + 0.5, y + 0.5)),
        );
        expect(pane, isNot(-1), reason: 'ink outside the town at ($x, $y)');
        expect(y, greaterThanOrEqualTo(94), reason: 'ink above the town');
        inkIn[pane]++;
      }
    }
    // Outlines in both panes' towns, the left one too.
    for (final n in inkIn) {
      expect(n, greaterThan(40), reason: '$inkIn');
    }
    // A clear step darker than every other color in the town.
    final ink = Palette.ink0.computeLuminance();
    final town = {
      for (final p in lower)
        for (var y = 94; y < p.bottom; y++)
          for (var x = p.left.toInt(); x < p.right; x++) at(x, y),
    }..remove(Palette.ink0);
    expect(town, isNotEmpty);
    for (final c in town) {
      expect(
        c.computeLuminance() - ink,
        greaterThan(0.03),
        reason: '$c is as dark as the town\'s outlines',
      );
    }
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
