import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/critters.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('flying, the ladybug\'s wings come out from under its shell, '
      'joined to it in one piece and wider than it stands', () async {
    final stages = testContent.critter('ladybug').stages;
    for (final stage in stages.where((s) => s.flies)) {
      final px = await bytesOf(await decode(stage.look.sprite));
      final w = stage.size.width.toInt(), h = stage.size.height.toInt();
      final sheet = w * stage.poses.length;
      bool opaque(CritterPose pose, int x, int y) =>
          px[(y * sheet + stage.frameLeft(pose).toInt() + x) * 4 + 3] != 0;
      int width(CritterPose pose) {
        var lo = w, hi = -1;
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            if (opaque(pose, x, y)) {
              if (x < lo) lo = x;
              if (x > hi) hi = x;
            }
          }
        }
        return hi - lo + 1;
      }

      for (final pose in CritterPose.fly) {
        final name = '${stage.name} ${pose.name}';
        // one piece: every opaque pixel reaches every other (a wing never
        // floats beside the body)
        final seen = <int>{};
        final all = <int>{
          for (var y = 0; y < h; y++)
            for (var x = 0; x < w; x++)
              if (opaque(pose, x, y)) y * w + x,
        };
        final todo = [all.first];
        while (todo.isNotEmpty) {
          final p = todo.removeLast();
          if (!seen.add(p)) continue;
          final x = p % w, y = p ~/ w;
          for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            final q = (y + dy) * w + x + dx;
            if (x + dx >= 0 && x + dx < w && all.contains(q)) todo.add(q);
          }
        }
        expect(seen.length, all.length, reason: name);
        // its wings out past its sides
        expect(
          width(pose),
          greaterThan(width(CritterPose.rest) + 8),
          reason: name,
        );
      }
    }
  });
}
