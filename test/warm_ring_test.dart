import 'package:flutter_test/flutter_test.dart';

import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/press_hint.dart';
import 'package:little_critters/scene/warm_ring.dart';
import 'package:little_critters/scene/warm_tones.dart';
import 'package:little_critters/world/egg_warmth.dart';

/// The ring of warmth round an egg being warmed.
void main() {
  test('its band is a clean fine-pixel ring, outlined all round', () {
    for (final grow in [0, 1, WarmRing.burstReach]) {
      final ring = RingPixels.of(
        WarmRing.radius.$1 + grow,
        WarmRing.radius.$2 + grow,
        WarmRing.thickness,
      );
      final band = {for (final b in ring.band) b.at};
      final edge = ring.edge.toSet();
      expect(band.length, ring.band.length, reason: 'each pixel once');
      expect(edge.intersection(band), isEmpty);
      for (final b in ring.band) {
        expect(b.at.dx, b.at.dx.roundToDouble(), reason: 'whole pixels');
        expect(b.row, inInclusiveRange(0, WarmRing.thickness - 1));
        // Outlined: every side of it is the band or its edge, so no gap
        // lets the moss in and nothing is drawn between its pixels.
        for (final d in const [
          Offset(1, 0),
          Offset(-1, 0),
          Offset(0, 1),
          Offset(0, -1),
        ]) {
          final n = b.at + d;
          expect(band.contains(n) || edge.contains(n), isTrue);
        }
      }
      // Clockwise from the top, and no gap in it as it fills.
      final along = [for (final b in ring.band) b.along];
      for (var i = 1; i < along.length; i++) {
        expect(along[i], greaterThanOrEqualTo(along[i - 1]));
      }
      final quarter = ring.band[ring.band.length ~/ 4];
      expect(quarter.at.dx, greaterThan(0), reason: 'a quarter on the right');
      for (var k = 0.0; k < 1; k += 1 / 64) {
        expect(
          along.any((a) => a >= k && a < k + 1 / 64),
          isTrue,
          reason: 'every slice of the way round has pixels',
        );
      }
    }
  });

  test('it clears the egg, so the egg never hides it', () {
    // The ladybug's egg is 20 wide and 26 tall, its middle `rise` up.
    expect(WarmRing.radius.$1 - WarmRing.thickness, greaterThan(10 + 4));
    expect(WarmRing.radius.$2 - WarmRing.thickness, greaterThan(13 + 4));
  });

  test('what\'s filled starts amber, past the track, and deepens', () {
    expect(WarmRing.fillStep(0), greaterThan(1));
    expect(WarmTones.heat[WarmRing.fillStep(1)], Palette.shell4);
    for (var k = 0.1; k <= 1; k += 0.1) {
      expect(
        WarmRing.fillStep(k),
        greaterThanOrEqualTo(WarmRing.fillStep(k - 0.1)),
      );
    }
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

  test(
    'the hint\'s finger is whole, on the palette, its tip at the bottom',
    () {
      const rows = PressHint.pixels;
      for (final row in rows) {
        expect(row.length, rows.first.length);
        for (final ch in row.split('')) {
          expect(ch == '.' || PressHint.colors.containsKey(ch), isTrue);
        }
      }
      for (final color in PressHint.colors.values) {
        expect(Palette.all, contains(color));
      }
      final (x, y) = PressHint.tip;
      expect(y, rows.length - 1, reason: 'the tip is its lowest row');
      expect(rows[y][x], 'o');
      expect(rows[y].indexOf('o'), lessThanOrEqualTo(x));
      expect(rows[y].lastIndexOf('o'), greaterThanOrEqualTo(x));
    },
  );

  test('the finger hovers, presses and lifts; pressed with Reduce Motion', () {
    expect(PressHint.pressAt(0), 0, reason: 'it starts hovering');
    final held = PressHint.downAt + PressHint.downFor + PressHint.holdFor / 2;
    expect(PressHint.pressAt(held), 1);
    expect(PressHint.pressAt(PressHint.cycle - 0.01), 0);
    expect(PressHint.pressAt(held + PressHint.cycle), 1, reason: 'it repeats');
    for (var t = 0.0; t < PressHint.cycle; t += 0.05) {
      expect(PressHint.pressAt(t), inInclusiveRange(0, 1));
      expect(PressHint.pressAt(t, calm: true), 1);
    }
    // The track brightens as it presses.
    expect(
      PressHint.trackAlpha(0, 1, calm: true),
      greaterThan(PressHint.trackAlpha(0, 0, calm: true)),
    );
  });
}
