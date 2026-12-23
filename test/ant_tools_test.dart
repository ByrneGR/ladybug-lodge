import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';

/// A visitor's manifest and its sheet's pixels.
Future<(Map<String, dynamic>, Uint8List, int)> _sheetOf(String id) async {
  final manifest = jsonDecode(
    File('assets/content/visitors/$id.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final codec = await ui.instantiateImageCodec(
    File('assets/images/visitors/$id.png').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  final width = image.width;
  final px = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return (manifest, px, width);
}

/// How many pixels of [colors] lie in [frame] (facing right) within
/// columns [x0] to [x1] and rows [y0] to [y1] of its canvas.
Future<int> _count(
  String id,
  String frame,
  List<ui.Color> colors,
  int x0,
  int x1,
  int y0,
  int y1,
) async {
  final (manifest, px, width) = await _sheetOf(id);
  final w = (manifest['size'] as List)[0] as int;
  final i = (manifest['frames'] as List).indexOf(frame);
  expect(i, isNot(-1), reason: '$id has no $frame');
  final columns = width ~/ w;
  final h = (manifest['size'] as List)[1] as int;
  final (left, top) = (i % columns * w, i ~/ columns * h);
  final wanted = colors.map((c) => c.toARGB32() & 0xFFFFFF).toSet();
  var n = 0;
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      final at = ((top + y) * width + left + x) * 4;
      if (px[at + 3] == 0) continue;
      final rgb = px[at] << 16 | px[at + 1] << 8 | px[at + 2];
      if (wanted.contains(rgb)) n++;
    }
  }
  return n;
}

void main() {
  final walk = [
    for (final i in [1, 2, 3, 4]) ...['walk$i', 'walk${i}b'],
  ];

  test('Chip walks with his saw slung on his back, not in his hand', () async {
    const steel = [
      Palette.room48,
      Palette.room77,
      Palette.room90,
      Palette.room103,
    ];
    // Facing right, in front of his middle: where the saw hung in his hand.
    for (final frame in walk) {
      expect(
        await _count('ant_chip', frame, steel, 32, 63, 0, 87),
        0,
        reason: frame,
      );
    }
    // The rest frame still holds it there, so the check can see it.
    expect(await _count('ant_chip', 'rest', steel, 32, 63, 0, 87), isPositive);
  });

  test('Randy walks with his mallet on his belt, not swinging it', () async {
    const gold = [
      Palette.bark8,
      Palette.bark12,
      Palette.bark13,
      Palette.bark16,
    ];
    // In front of him between his hat and his belt: where he held it up.
    for (final frame in walk) {
      expect(
        await _count('ant_randy', frame, gold, 40, 63, 27, 43),
        0,
        reason: frame,
      );
    }
    expect(await _count('ant_randy', 'rest', gold, 40, 63, 27, 43), isPositive);
  });

  test('Chip holds a leg steady down on one knee, not squatting', () async {
    const boot = [Palette.wood4, Palette.wood8, Palette.wood13, Palette.wood15];
    // Behind him on the moss, facing right: his back boot, standing on its
    // toe, with his knee down beside it. Standing, both boots are under him.
    for (final frame in ['steady', 'brace', 'jolted']) {
      expect(
        await _count('ant_chip', frame, boot, 14, 24, 76, 87),
        isPositive,
        reason: frame,
      );
    }
    expect(await _count('ant_chip', 'rest', boot, 14, 24, 76, 87), 0);
  });
}
