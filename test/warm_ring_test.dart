import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/warm_ring.dart';
import 'package:little_critters/scene/warm_tones.dart';
import 'package:little_critters/world/egg_warmth.dart';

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

  test('it deepens from peach to coral-red, then settles to gold', () {
    expect(WarmTones.heatAt(0), Palette.dirt6);
    expect(WarmTones.heatAt(1), Palette.shell4);
    expect(WarmTones.coolingAt(0), Palette.shell4);
    expect(WarmTones.coolingAt(1), Palette.glow3);
    final cream = {Palette.cream2, Palette.cream3};
    for (final c in [...WarmTones.heat, ...WarmTones.afterglow]) {
      expect(cream.contains(c), isFalse, reason: 'no flash back to cream');
    }
    // Each step is at least as hot (red) and no lighter than the last.
    for (var i = 1; i < WarmTones.heat.length; i++) {
      final a = WarmTones.heat[i - 1], b = WarmTones.heat[i];
      expect(b.g + b.b, lessThanOrEqualTo(a.g + a.b));
    }
    final w = EggWarmth()..press();
    expect(WarmTones.of(w), Palette.dirt6);
    for (var t = 0.0; t < EggWarmth.holdFor + 0.05; t += 1 / 60) {
      w.update(1 / 60);
    }
    expect(WarmTones.of(w), Palette.shell4, reason: 'full, it holds red');
  });
}
