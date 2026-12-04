import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';

void main() {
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
}
