import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/critters.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a bite\'s frames fall back to the eating faces', () {
    expect(CritterPose.biting, [
      CritterPose.reach,
      CritterPose.chomp,
      CritterPose.tug,
    ]);
    expect(CritterPose.reach.fallback, CritterPose.gulp);
    expect(CritterPose.chomp.fallback, CritterPose.munch);
    expect(CritterPose.tug.fallback, CritterPose.munchDown);
    for (final pose in CritterPose.biting) {
      expect(pose.airborne, isFalse);
    }
  });

  test('every ladybug leans its head toward the plant to bite, its feet '
      'planted and its body whole', () async {
    final stages = testContent.critter('ladybug').stages;
    // The ones drawn with them (the baby shows its eating faces instead).
    for (final stage in stages.where((s) => s.has(CritterPose.reach))) {
      final name = '${stage.look.sprite} ${stage.name}';
      // after the eating faces, in order
      final poses = stage.poses;
      expect(
        poses.sublist(
          poses.indexOf(CritterPose.yum) + 1,
          poses.indexOf(CritterPose.tug) + 1,
        ),
        CritterPose.biting,
        reason: name,
      );
      final px = await bytesOf(await decode(stage.look.sprite));
      final w = stage.size.width.toInt(), h = stage.size.height.toInt();
      final sheet = w * poses.length;
      // A coarse pixel, as far as it leans and steps.
      const k = TerrariumArt.coarse;
      bool opaque(CritterPose pose, int x, int y) =>
          px[(y * sheet + stage.frameLeft(pose).toInt() + x) * 4 + 3] != 0;
      int color(CritterPose pose, int x, int y) {
        final i = (y * sheet + stage.frameLeft(pose).toInt() + x) * 4;
        return (px[i] << 24) | (px[i + 1] << 16) | (px[i + 2] << 8) | px[i + 3];
      }

      List<int> row(CritterPose pose, int y) => [
        for (var x = 0; x < w; x++)
          if (opaque(pose, x, y)) x,
      ];
      // its head's middle: the mean column of its top rows (hood and
      // antennae), from the frame's top down to its middle
      double headX(CritterPose pose) {
        var sum = 0, n = 0;
        for (var y = 0; y < h ~/ 2; y++) {
          for (final x in row(pose, y)) {
            sum += x;
            n++;
          }
        }
        return sum / n;
      }

      final rest = headX(CritterPose.rest);
      final reach = headX(CritterPose.reach);
      final chomp = headX(CritterPose.chomp);
      final tug = headX(CritterPose.tug);
      // reaching, its head leans right (the way it faces), further in to
      // chomp, then back a little with the bite
      expect(reach, greaterThan(rest + 0.5 * k), reason: name);
      expect(chomp, greaterThan(reach), reason: name);
      expect(tug, inInclusiveRange(rest, chomp), reason: name);
      for (final pose in CritterPose.biting) {
        // Its feet stay planted, pixel for pixel: it bites standing.
        for (var y = h - k; y < h; y++) {
          for (var x = 0; x < w; x++) {
            expect(
              color(pose, x, y),
              color(CritterPose.rest, x, y),
              reason: '$name $pose',
            );
          }
        }
        // No hole opens where its head leaned off its shell: every row
        // from under the antennae to above its feet is one solid run, as
        // standing.
        final top = h * 3 ~/ 8, bottom = h - 4 * k;
        for (var y = top; y < bottom; y++) {
          final xs = row(pose, y);
          if (xs.isEmpty) continue;
          expect(xs.length, xs.last - xs.first + 1, reason: '$name $pose $y');
        }
      }
    }
  });
}
