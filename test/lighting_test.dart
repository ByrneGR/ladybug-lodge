import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/lighting.dart';

void main() {
  test('the lodge is lit for the painting\'s midday', () {
    const day = Lighting.day;
    // Light shade and gentle beams: bright day, not golden hour.
    expect(day.shadeStrength, lessThan(0.3));
    expect(day.beamStrength, lessThan(0.4));
    // A high sun, near white, and a bright, nearly neutral sky light.
    final sun = day.scene;
    expect(sun.sunPos.$3, greaterThan(180));
    expect(sun.sunColor.$3, greaterThan(0.8));
    final (r, g, b) = sun.ambient;
    expect((r - b).abs(), lessThan(0.1));
    expect(g, greaterThan(0.75));
  });
}
