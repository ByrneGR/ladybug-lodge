import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    final codec = await ui.instantiateImageCodec(
      File('assets/images/${TerrariumArt.artFile}').readAsBytesSync(),
    );
    final image = (await codec.getNextFrame()).image;
    final px = (await image.toByteData())!.buffer.asUint8List();
    ui.Color at(int x, int y) {
      final i = (y * image.width + x) * 4;
      return ui.Color.fromARGB(px[i + 3], px[i], px[i + 1], px[i + 2]);
    }

    // The spire, from the finial down: one pixel, then never narrower,
    // centered over the tower.
    final widths = [
      for (var y = 96; y <= 101; y++)
        [for (var x = 116; x < 134; x++) at(x, y)]
            .where((c) => c == Palette.dusk0)
            .length,
    ];
    expect(widths.first, 1, reason: 'a one-pixel finial');
    for (var k = 1; k < widths.length; k++) {
      expect(widths[k], greaterThanOrEqualTo(widths[k - 1]), reason: '$widths');
    }
    expect(at(124, 96), Palette.dusk0, reason: 'the finial is centered');
    expect(at(124, 95), isNot(Palette.dusk0), reason: 'sky above the finial');

    // A ledge that catches the light and sticks out past the tower.
    final ledge = [for (var x = 116; x < 134; x++) at(x, 102)]
        .where((c) => c == Palette.rose4)
        .length;
    expect(ledge, greaterThan(widths.last));

    // The tower, lit on the left and shaded on the right, with its window,
    // which glows like the town's.
    expect(at(122, 106), Palette.rose2);
    expect(at(126, 106), Palette.dusk1);
    expect(at(124, 104), Palette.glow3);
    expect(at(123, 104), Palette.rose1);
    expect(at(125, 104), Palette.rose1);
    expect(TerrariumArt.townWindows, contains(const ui.Offset(124.5, 105)));
    image.dispose();
  });
}
