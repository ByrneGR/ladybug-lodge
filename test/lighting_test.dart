import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/glow_and_grade.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/scene_light.dart';

void main() {
  test('the lodge is lit for the painting\'s midday', () {
    const day = Lighting.day;
    // Light shade and soft shafts: bright day, not golden hour.
    expect(day.shadeStrength, lessThan(0.3));
    expect(day.beamStrength, lessThan(0.6));
    // A high sun, near white, and a bright, nearly neutral sky light.
    final sun = day.scene;
    expect(sun.sunPos.$3, greaterThan(180));
    expect(sun.sunColor.$3, greaterThan(0.8));
    final (r, g, b) = sun.ambient;
    expect((r - b).abs(), lessThan(0.1));
    expect(g, greaterThan(0.75));
  });

  test('the night is darker and cooler, still lit, with a lamp on', () {
    const day = Lighting.day, night = Lighting.night;
    const middle = SceneLight.neutralAt, up = (0.0, 0.0, 1.0);
    final (r, g, b) = night.scene.relativeAt(middle, up);
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    expect(lum, inExclusiveRange(0.4, 0.8), reason: 'dim, not black');
    expect(b, greaterThan(r), reason: 'moonlight is cool');
    expect(
      night.scene.rampShiftAt(middle, up),
      lessThan(day.scene.rampShiftAt(middle, up)),
      reason: 'the moss steps down its ramp',
    );
    // A pool of moonlight still lifts the moss it falls on.
    expect(
      night.scene.rampShiftAt(middle, up, beam: 1),
      greaterThan(night.scene.rampShiftAt(middle, up)),
    );
    expect(night.shadeStrength, greaterThan(day.shadeStrength));
    expect(night.lampStrength, greaterThan(0));
    expect(day.lampStrength, 0);
    expect(day.washStrength, 0);
    final wash = night.washed;
    expect(wash.b, greaterThan(wash.r), reason: 'a cool moonlit wash');
    expect(wash.r, inExclusiveRange(0.3, 0.7), reason: 'darker, still lit');
    // The grade darkens a mid gray and leaves it bluer, never black.
    final (gr, _, gb) = applyColor(night.grade.matrix, (0.5, 0.5, 0.5));
    expect(gr, lessThan(0.5));
    expect(gb, greaterThan(gr));
    final (kr, kg, kb) = applyColor(night.grade.matrix, (0, 0, 0));
    expect(kb, greaterThan(kr), reason: 'shadows lifted blue');
    expect(kr + kg + kb, lessThan(0.2));
  });

  test('a blend runs from one light to the other', () {
    const day = Lighting.day, night = Lighting.night;
    expect(Lighting.lerp(day, night, 0).grade.matrix, day.grade.matrix);
    expect(
      Lighting.lerp(day, night, 1).grade.matrix,
      night.grade.matrix.map((v) => closeTo(v, 1e-9)).toList(),
    );
    final half = Lighting.lerp(day, night, 0.5);
    expect(half.lampStrength, closeTo(night.lampStrength / 2, 1e-9));
    expect(half.scene.sunStrength, closeTo(0.56, 1e-9));
    expect(
      Grade.lerp(day.grade, night.grade, 0.5).exposure,
      closeTo(0.96, 1e-9),
    );
  });
}
