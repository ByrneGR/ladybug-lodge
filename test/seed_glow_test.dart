import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/seed_glow.dart';

void main() {
  group('a seed waiting for water', () {
    test('its pool fades in, then breathes softly', () {
      expect(SeedGlow.poolAt(0), 0, reason: 'fades in, no pop');
      final later = [
        for (
          var t = SeedGlow.fadeIn;
          t < SeedGlow.fadeIn + 3 * SeedGlow.every;
          t += 0.02
        )
          SeedGlow.poolAt(t),
      ];
      final low = later.reduce((a, b) => a < b ? a : b);
      final high = later.reduce((a, b) => a > b ? a : b);
      expect(low, greaterThan(0.1), reason: 'it never quite goes out');
      expect(high, lessThanOrEqualTo(0.5), reason: 'soft');
      expect(high - low, greaterThan(0.1), reason: 'it breathes');
    });

    test('a ring ripples out now and then, spreading and fading', () {
      expect(SeedGlow.ringAt(0), isNull, reason: 'the pool glows first');
      expect(SeedGlow.ringFor, lessThan(SeedGlow.every));
      var rings = 0;
      double? last;
      for (var t = 0.0; t < 4 * SeedGlow.every; t += 0.01) {
        final ring = SeedGlow.ringAt(t);
        if (ring == null) {
          last = null;
          continue;
        }
        final (radius, a) = ring;
        if (last == null) rings++;
        expect(radius, greaterThanOrEqualTo(last ?? 0), reason: 'spreads');
        expect(radius, lessThanOrEqualTo(SeedGlow.ringReach));
        expect(a, inInclusiveRange(0, SeedGlow.ringPeak));
        last = radius;
      }
      expect(rings, inInclusiveRange(3, 4));
      final (_, end) = SeedGlow.ringAt(
        SeedGlow.every / 2 + SeedGlow.ringFor - 0.01,
      )!;
      expect(end, lessThan(0.02), reason: 'fades out, no pop');
    });
  });
}
