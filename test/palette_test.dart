import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';

void main() {
  test('palette.dart matches art/palette/palette.json', () {
    final json = jsonDecode(
      File('art/palette/palette.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final colors = [
      for (final c in json['colors']! as List)
        int.parse((c as Map)['hex'].toString().substring(1), radix: 16) |
            0xFF000000,
    ];
    expect([for (final c in Palette.all) c.toARGB32()], colors);
  });

  test('every family ramp is darkest first and covers the palette', () {
    final inRamps = Palette.ramps.values.expand((r) => r).toSet();
    expect(inRamps, Palette.all.toSet());
    for (final MapEntry(key: name, value: ramp) in Palette.ramps.entries) {
      final lum = [for (final c in ramp) c.computeLuminance()];
      for (var i = 1; i < lum.length; i++) {
        expect(lum[i], greaterThanOrEqualTo(lum[i - 1] - 0.02), reason: name);
      }
    }
  });
}
