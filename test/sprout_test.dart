import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/sprout_burst.dart';

void main() {
  group('a seed sprouting', () {
    test('the soil soaks, swells, shakes and cracks, then it bursts', () {
      expect(Sprouting.swellAt(0), 0, reason: 'the water lands first');
      expect(Sprouting.swellAt(Sprouting.soak), 0);
      expect(Sprouting.swellAt(Sprouting.burstAt), 1);
      var last = 0.0;
      for (var t = 0.0; t <= Sprouting.burstAt; t += 0.02) {
        final s = Sprouting.swellAt(t);
        expect(s, greaterThanOrEqualTo(last), reason: 'it only swells');
        last = s;
      }
      expect(Sprouting.shakeAt(Sprouting.soak + 0.05), 0, reason: 'still');
      final shakes = {
        for (var t = Sprouting.soak; t < Sprouting.burstAt; t += 0.01)
          Sprouting.shakeAt(t),
      };
      expect(shakes, containsAll([-1, 1]), reason: 'side to side');
      expect(
        Sprouting.crackedAt(Sprouting.burstAt - Sprouting.crack - 0.01),
        isFalse,
      );
      expect(Sprouting.crackedAt(Sprouting.burstAt - 0.01), isTrue);
      expect(Sprouting.peeksAt(Sprouting.burstAt - 0.01), isTrue);
      expect(Sprouting.crackedAt(Sprouting.burstAt), isFalse, reason: 'burst');
    });

    test('the water glows out in a soft ring, gone before it bursts', () {
      expect(Sprouting.glowAt(0), isNull, reason: 'the drops land first');
      expect(Sprouting.glowTo, lessThan(Sprouting.burstAt));
      expect(Sprouting.glowAt(Sprouting.glowTo), isNull);
      var lastRadius = 0.0, brightest = 0.0;
      for (var t = Sprouting.glowFrom; t < Sprouting.glowTo; t += 0.01) {
        final (radius, k) = Sprouting.glowAt(t)!;
        expect(radius, greaterThanOrEqualTo(lastRadius), reason: 'spreads');
        expect(k, inInclusiveRange(0, 1));
        lastRadius = radius;
        if (k > brightest) brightest = k;
      }
      expect(brightest, greaterThan(0.6), reason: 'it does gleam');
      expect(lastRadius, closeTo(Sprouting.glowReach, 0.5));
      final (_, end) = Sprouting.glowAt(Sprouting.glowTo - 0.01)!;
      expect(end, lessThan(0.05), reason: 'fades out, no pop');
      expect(Sprouting.glowPeak, lessThan(0.7), reason: 'subtle');
      expect(
        Sprouting.glowTo + Sprouting.echoDelay,
        lessThan(Sprouting.burstAt),
        reason: 'its echo too',
      );
    });

    test('hidden under the soil, then it rises squat to tall and settles', () {
      expect(Sprouting.hiddenAt(0), isTrue);
      expect(Sprouting.hiddenAt(Sprouting.burstAt), isFalse);
      expect(Sprouting.riseAt(Sprouting.burstAt - 0.01), isNull);
      final first = Sprouting.riseAt(Sprouting.burstAt)!;
      expect(first.$2, lessThan(0.5), reason: 'just poking out');
      final heights = [for (final (_, h) in Sprouting.rise) h];
      expect(
        heights.reduce((a, b) => a > b ? a : b),
        greaterThan(1),
        reason: 'it overshoots, stretching up',
      );
      expect(Sprouting.rise.last.$1, closeTo(1, 0.05), reason: 'settled');
      expect(Sprouting.rise.last.$2, closeTo(1, 0.05));
      expect(Sprouting.riseAt(Sprouting.risen), isNull);
      expect(Sprouting.end, greaterThan(Sprouting.risen));
    });

    test('crumbs fly off to both sides and land, then go', () {
      final crumbs = SproutBurst.crumbs;
      expect(crumbs.where((c) => c.to.dx < 0), isNotEmpty);
      expect(crumbs.where((c) => c.to.dx > 0), isNotEmpty);
      for (final c in crumbs) {
        expect(c.at(0), Offset.zero, reason: 'from the hole');
        final mid = c.at(c.time / 2)!;
        expect(mid.dy, lessThan(c.to.dy), reason: 'up in an arc');
        expect(c.at(c.time), c.to, reason: 'lands');
        expect(c.at(c.time + SproutCrumb.lies), isNull, reason: 'and goes');
        expect(c.time + SproutCrumb.lies, lessThanOrEqualTo(Sprouting.after));
      }
    });

    test('sparkles twinkle, a cross then a pixel, within the burst', () {
      for (final s in SproutBurst.sparkles) {
        expect(s.sizeAt(s.delay), 2);
        expect(s.sizeAt(s.delay + SproutSparkle.life * 0.8), 1);
        expect(s.sizeAt(s.delay + SproutSparkle.life), 0);
        expect(
          s.delay + SproutSparkle.life,
          lessThanOrEqualTo(Sprouting.after),
        );
      }
    });
  });

  group('the squash and stretch', () {
    test('eases smoothly through its shapes and back to its own size', () {
      const step = PlantSprite.popFrame;
      final keys = PlantSprite.pop;
      for (var i = 0; i < keys.length; i++) {
        final (w, h) = PlantSprite.squashAt(keys, i * step, step);
        expect(w, closeTo(keys[i].$1, 1e-9), reason: 'on its shape');
        expect(h, closeTo(keys[i].$2, 1e-9));
      }
      final end = PlantSprite.squashAt(keys, keys.length * step, step);
      expect(end.$1, closeTo(1, 1e-9), reason: 'back to its own size');
      expect(end.$2, closeTo(1, 1e-9));
      // No jumps: each sixtieth of a second moves it a fraction of the gap
      // between two shapes (a step used to jump the whole gap, up to 0.5).
      var last = PlantSprite.squashAt(keys, 0, step);
      for (var t = 0.0; t <= keys.length * step; t += 1 / 60) {
        final k = PlantSprite.squashAt(keys, t, step);
        expect((k.$1 - last.$1).abs(), lessThan(0.1));
        expect((k.$2 - last.$2).abs(), lessThan(0.1));
        last = k;
      }
    });

    test('the sprout rises smoothly too', () {
      var last = Sprouting.riseAt(Sprouting.burstAt)!;
      for (var t = Sprouting.burstAt; t < Sprouting.risen; t += 1 / 60) {
        final k = Sprouting.riseAt(t)!;
        expect((k.$2 - last.$2).abs(), lessThan(0.12));
        last = k;
      }
    });
  });
}
