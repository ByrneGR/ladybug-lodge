import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/world/critters.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final roly = testContent.critter('roly_poly');
  final ladybug = testContent.critter('ladybug');

  test('it walks and never flies, with every pose the ladybug has on the '
      'ground', () {
    expect(roly.grown.walks, isTrue);
    expect(roly.grown.flight, CritterFlight.none);
    final airborne = {
      ...CritterPose.liftoff,
      CritterPose.pushOff,
      CritterPose.touchdown,
      ...CritterPose.inFlight,
      ...CritterPose.airKicking,
    };
    expect(
      roly.grown.poses.toSet(),
      ladybug.grown.poses.toSet().difference(airborne),
    );
  });

  test('it is never sold', () => expect(roly.price, isNull));

  test('its feet are on the ground, and its head and lying body are all in '
      'what is drawn in bed', () async {
    final s = roly.grown;
    final w = s.size.width.toInt(), h = s.size.height.toInt();
    final sheet = w * s.poses.length;
    for (final facing in Facing.values) {
      final px = await bytesOf(await decode(s.look.facing(facing).sprite));
      bool filled(CritterPose p, int x, int y) =>
          px[(y * sheet + s.frameLeft(p).toInt() + x) * 4 + 3] != 0;
      for (final p in [CritterPose.rest, ...CritterPose.walk]) {
        expect(
          [for (var x = 0; x < w; x++) x].any((x) => filled(p, x, h - 1)),
          isTrue,
          reason: '$facing $p',
        );
      }
      if (facing == Facing.left) continue;
      final head = s.mouthFacing(facing).dx;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (y < s.chinRow - 8 && filled(CritterPose.rest, x, y)) {
            expect((x + 0.5 - head).abs(), lessThan(CritterSprite.headReach));
          }
          if (filled(CritterPose.lying, x, y)) {
            expect(y, greaterThanOrEqualTo(s.chinRow));
            expect(y, lessThan(s.chinRow + CritterSprite.lyingRows));
            expect((x + 0.5 - head).abs(), lessThan(CritterSprite.bodyReach));
          }
        }
      }
    }
  });

  test('its sheets are drawn both ways, not mirrored: the shine on its hood '
      'is on the sun\'s side either way', () async {
    final s = roly.grown;
    final w = s.size.width.toInt();
    final sheet = w * s.poses.length;
    for (final facing in Facing.values) {
      final px = await bytesOf(await decode(s.look.facing(facing).sprite));
      var sum = 0.0, count = 0;
      // Its hood's palest pixels (slate4), under its antennae.
      for (var y = 15; y < 24; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * sheet + x) * 4;
          if (px[i] == 0xDC && px[i + 1] == 0xD7 && px[i + 2] == 0xEC) {
            sum += x;
            count++;
          }
        }
      }
      expect(count, greaterThan(10), reason: '$facing');
      expect(sum / count, lessThan(s.footFacing(facing).dx), reason: '$facing');
    }
  });

  test('in the sun its shell never bleaches to its shine, and a contact '
      'shadow on it stays slate', () async {
    final ramps = await decode('sprite_ramps.png');
    final px = await bytesOf(ramps);
    final slate = [
      for (final c in Palette.ramps['slate']!) c.toARGB32() & 0xFFFFFF,
    ];
    final middle = ramps.height ~/ 2;
    int lit(int step, int row) {
      final column = Palette.all.indexOf(Palette.ramps['slate']![step]);
      final i = (row * ramps.width + column) * 4;
      return (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
    }

    for (var step = 0; step < 4; step++) {
      for (var row = middle; row < ramps.height; row++) {
        expect(slate.sublist(0, 4), contains(lit(step, row)));
      }
    }
    expect(lit(0, middle - 1), slate[0]);
  });
}
