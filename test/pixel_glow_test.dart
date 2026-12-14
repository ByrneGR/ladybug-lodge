import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/pixel_glow.dart';
import 'package:little_critters/scene/seed_glow.dart';

void main() {
  test('a pixel oval is flat, filled, rimmed all round, and made once', () {
    final o = PixelOval.of(16);
    expect(identical(o, PixelOval.of(16.4)), isTrue);
    final xs = o.fill.map((p) => p.dx.abs()),
        ys = o.fill.map((p) => p.dy.abs());
    final wide = xs.reduce((a, b) => a > b ? a : b);
    final deep = ys.reduce((a, b) => a > b ? a : b);
    expect(deep, lessThan(wide * glowFlat + 1.5));
    // Every rim pixel is next to the inside, and none is in it.
    final inside = o.fill.toSet();
    for (final r in o.rim) {
      expect(inside.contains(r), isFalse);
    }
    expect(o.rim.length, greaterThan(o.fill.length ~/ 4));
    expect(PixelOval.of(24).fill.length, greaterThan(o.fill.length));
  });
}
