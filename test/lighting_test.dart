import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/lighting.dart';

void main() {
  group('Lighting', () {
    test('lerp starts at one preset and ends at the other', () {
      final a = Lighting.sunset, b = Lighting.night;
      expect(Lighting.lerp(a, b, 0).glow, a.glow);
      expect(Lighting.lerp(a, b, 1).glow, b.glow);
      expect(
        Lighting.lerp(a, b, 0.5).townGlowStrength,
        closeTo((a.townGlowStrength + b.townGlowStrength) / 2, 1e-9),
      );
    });

    test('the lodge shows the painting\'s midday', () {
      expect(TimeOfDay.values.first, TimeOfDay.day);
      expect(Lighting.of(TimeOfDay.day), same(Lighting.day));
      final day = Lighting.day;
      // No dusk: the sky untinted, no lit windows, light shade, paler and
      // gentler beams than sunset's.
      expect(day.skyTintStrength, 0);
      expect(day.townGlowStrength, 0);
      expect(day.shadeStrength, lessThan(Lighting.sunset.shadeStrength));
      expect(day.beamStrength, lessThan(Lighting.sunset.beamStrength));
      // A high sun, whiter than sunset's, and a brighter, more neutral sky.
      final sun = day.scene, dusk = Lighting.sunset.scene;
      expect(sun.sunPos.$3, greaterThan(dusk.sunPos.$3));
      expect(sun.sunColor.$3, greaterThan(dusk.sunColor.$3));
      final (r, g, b) = sun.ambient;
      expect((r - b).abs(), lessThan(0.1));
      expect(g, greaterThan(dusk.ambient.$2));
    });

    test('night lights the town and darkens the sky more than sunset', () {
      expect(
        Lighting.night.townGlowStrength,
        greaterThan(Lighting.sunset.townGlowStrength),
      );
      expect(
        Lighting.night.skyTintStrength,
        greaterThan(Lighting.sunset.skyTintStrength),
      );
    });
  });

  group('LightingClock', () {
    test('eases to a new time of day', () {
      final clock = LightingClock(TimeOfDay.sunset);
      expect(clock.current.glow, Lighting.sunset.glow);
      clock.change(TimeOfDay.night, seconds: 4);
      expect(clock.time, TimeOfDay.night);
      expect(clock.current.glow, Lighting.sunset.glow);
      clock.update(2);
      final halfway = clock.current.townGlowStrength;
      expect(halfway, greaterThan(Lighting.sunset.townGlowStrength));
      expect(halfway, lessThan(Lighting.night.townGlowStrength));
      clock.update(10);
      expect(clock.current.glow, Lighting.night.glow);
    });

    test('changes at once with no duration', () {
      final clock = LightingClock(TimeOfDay.sunset)
        ..change(TimeOfDay.sunrise, seconds: 0);
      expect(clock.current.glow, Lighting.sunrise.glow);
    });
  });
}
