import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/critter_sprite.dart';

/// A bug ready to grow up glows gold, with a halo and twinkling stars,
/// after v1's evolve glow.
void main() {
  test('its stars take turns twinkling, and hold still with Reduce Motion', () {
    const n = 60;
    for (var i = 0; i < CritterSprite.sparkles.length; i++) {
      final sizes = {
        for (var k = 0; k < n; k++)
          CritterSprite.sparkleAt(i, k / n * CritterSprite.sparkleCycle),
      };
      expect(sizes, {0, 1, 2}, reason: 'star $i comes and goes');
      expect(CritterSprite.sparkleAt(i, 0.7, reduceMotion: true), 1);
    }
    // Never all out at once.
    for (var k = 0; k < n; k++) {
      final t = k / n * CritterSprite.sparkleCycle;
      expect(
        [
          for (var i = 0; i < CritterSprite.sparkles.length; i++)
            CritterSprite.sparkleAt(i, t),
        ].any((r) => r > 0),
        isTrue,
      );
    }
  });

  test('its halo sits over its body and swells as the glow pulses', () {
    const foot = ui.Offset(38, 68);
    final faint = CritterSprite.haloOf(
      size: const ui.Size(76, 68),
      foot: foot,
      glow: CritterSprite.glowFaint,
    );
    final bright = CritterSprite.haloOf(
      size: const ui.Size(76, 68),
      foot: foot,
      glow: CritterSprite.glowBright,
    );
    expect(faint.middle.dy, lessThan(foot.dy));
    expect(faint.middle.dy, greaterThan(0));
    expect(bright.radius, greaterThan(faint.radius));
  });
}
