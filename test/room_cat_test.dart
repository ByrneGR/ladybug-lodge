import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/room_cat.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/idle.dart';

/// Steps [nap] [seconds] in frames of [dt], calling [each] after each.
void _run(
  CatNap nap,
  double seconds,
  void Function() each, {
  double dt = 1 / 60,
}) {
  for (var t = 0.0; t < seconds; t += dt) {
    nap.update(dt);
    each();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the room cat', () {
    test(
      'breathes, sways its tail, and now and then flicks, twitches and peeks',
      () {
        final nap = CatNap(random: math.Random(3));
        final poses = <CatPose>{};
        final tails = <int>{};
        _run(nap, CatNap.peekEvery.$2 + 5, () {
          poses.add(nap.pose);
          tails.add(nap.tail);
        });
        expect(poses, CatPose.values.toSet());
        expect(tails, {
          for (var i = 0; i < CatNap.tailSways; i++) i,
          CatNap.tailFlick,
        });
      },
    );

    test('is asleep most of the time', () {
      final nap = CatNap(random: math.Random(5));
      var awake = 0;
      var frames = 0;
      _run(nap, 600, () {
        frames++;
        if (nap.peeking) awake++;
      });
      expect(awake / frames, lessThan(0.1));
    });

    test('holds no pose too briefly to see', () {
      for (final (from, to) in CatNap.twitches) {
        expect(to - from, greaterThanOrEqualTo(IdleAnimation.minHold));
      }
      var last = 0.0;
      for (final (until, _) in CatNap.peek) {
        expect(until - last, greaterThanOrEqualTo(IdleAnimation.minHold));
        last = until;
      }
      expect(CatNap.flickFor, greaterThanOrEqualTo(IdleAnimation.minHold));
    });

    test('a peek opens its eyes, blinks slowly and settles back to sleep', () {
      final nap = CatNap(random: math.Random(1))..peekNow();
      final seen = <CatPose>[];
      _run(nap, CatNap.peek.last.$1 + 0.5, () {
        if (seen.isEmpty || seen.last != nap.pose) seen.add(nap.pose);
      });
      expect(seen.sublist(0, 5), [
        CatPose.blink,
        CatPose.peek,
        CatPose.blink,
        CatPose.peek,
        CatPose.blink,
      ]);
      expect(nap.peeking, isFalse);
      expect([CatPose.rest, CatPose.breathe], contains(seen.last));
    });

    test('holds still with Reduce Motion', () {
      final nap = CatNap(random: math.Random(2))..still = true;
      nap.peekNow();
      nap.flickNow();
      _run(nap, 200, () {
        expect(nap.pose, CatPose.rest);
        expect(nap.tail, CatNap.tailSways ~/ 2);
      });
    });

    test('lies on the window frame\'s flat top, its tail hanging from it', () {
      final body = RoomCat.bodyAt & RoomCat.bodySize;
      expect(body.bottom - 1, RoomCat.frameTop);
      expect(body.right, lessThanOrEqualTo(RoomCat.frameFlatTo));
      expect(RoomCat.tailAt.dy, body.bottom);
    });

    test(
      'its sheet is its frames, on the palette, each lying on the frame',
      () async {
        final codec = await ui.instantiateImageCodec(
          File('assets/images/${RoomCat.file}').readAsBytesSync(),
        );
        final image = (await codec.getNextFrame()).image;
        final bw = RoomCat.bodySize.width.toInt();
        final bh = RoomCat.bodySize.height.toInt();
        final th = RoomCat.tailSize.height.toInt();
        expect(image.width, bw * CatPose.values.length);
        expect(image.height, bh + th);
        final px = (await image.toByteData())!.buffer.asUint8List();
        final palette = {for (final c in Palette.all) c.toARGB32() & 0xFFFFFF};
        int at(int x, int y) => (y * image.width + x) * 4;
        for (var i = 0; i < px.length; i += 4) {
          if (px[i + 3] == 0) continue;
          expect(px[i + 3], 255);
          expect(palette, contains(px[i] << 16 | px[i + 1] << 8 | px[i + 2]));
        }
        for (var f = 0; f < CatPose.values.length; f++) {
          final bottom = [
            for (var x = 0; x < bw; x++) px[at(f * bw + x, bh - 1) + 3],
          ];
          expect(bottom.where((a) => a > 0).length, greaterThan(bw ~/ 2));
        }
        image.dispose();
      },
    );

    testWithGame<TerrariumGame>(
      'sleeps in the room, over the window\'s view and under the ground',
      () => TerrariumGame(random: math.Random(4)),
      (game) async {
        await game.ready();
        expect(game.roomCat.priority, Depth.roomCat);
        expect(Depth.roomCat, greaterThan(Depth.afterRain));
        expect(Depth.roomCat, lessThan(Depth.ground));
        game.reduceMotion = true;
        game.roomCat.update(1);
        expect(game.roomCat.nap.still, isTrue);
      },
    );
  });
}
