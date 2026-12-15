import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/warm_ring.dart';

/// The ring of warmth round an egg being warmed.
void main() {
  test(
    'its cells make an unbroken ring, each once, clockwise from the top',
    () {
      const c = TerrariumArt.coarse * 1.0;
      for (final grow in [0.0, c, WarmRing.burstReach]) {
        final cells = WarmRing.cellsFor(
          WarmRing.radius.dx + grow,
          WarmRing.radius.dy + grow,
        );
        expect(cells.toSet().length, cells.length);
        expect(cells.first.dx, 0, reason: 'it starts at the top');
        expect(cells.first.dy, lessThan(0));
        for (var i = 0; i < cells.length; i++) {
          final a = cells[i], b = cells[(i + 1) % cells.length];
          expect(a.dx % c, 0);
          expect(a.dy % c, 0);
          final step = b - a;
          expect(
            step.dx.abs() <= c && step.dy.abs() <= c,
            isTrue,
            reason: 'cell $i touches the next',
          );
        }
        // Clockwise: a quarter of the way round it's on the right.
        expect(cells[cells.length ~/ 4].dx, greaterThan(0));
      }
    },
  );

  test('it clears the egg, so the egg never hides it', () {
    // The ladybug's egg is 20 wide and 26 tall, its middle `rise` up.
    expect(WarmRing.radius.dx, greaterThan(10 + 4));
    expect(WarmRing.radius.dy, greaterThan(13 + 4));
  });
}
