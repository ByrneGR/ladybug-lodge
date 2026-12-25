import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/room_cat.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/cat_visits.dart';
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

    test('comes, sleeps an hour and is gone', () {
      for (var i = 0; i < 40; i++) {
        final v = CatVisit(DateTime(2027).add(const Duration(hours: 2) * i));
        expect(v.wakesAt - v.asleepAt, closeTo(3600, 1e-6));
        expect(v.goneAt - v.wakesAt, lessThan(30));
        expect(v.at(-0.01), isNull);
        expect(v.at(0)!.$1, isA<CatJump>());
        expect(v.at(v.asleepAt + 1800)!.$1, isA<CatCurl>());
        expect(v.at(v.goneAt - 0.01)!.$1, isA<CatJump>());
        expect(v.at(v.goneAt), isNull);
      }
    });

    test('its visits aren\'t all alike', () {
      final visits = [
        for (var i = 0; i < 12; i++)
          CatVisit(DateTime(2027).add(const Duration(hours: 2) * i)),
      ];
      expect(
        {for (final v in visits) v.coming.length}.length,
        greaterThanOrEqualTo(3),
      );
    });

    test('goes in from past the left, along the frame and out to the right, '
        'never skipping', () {
      const screen = ui.Rect.fromLTRB(-25, -80, 377, 794);
      const top = RoomCat.frameTop + 1;
      for (var i = 0; i < 12; i++) {
        final v = CatVisit(DateTime(2027).add(const Duration(hours: 2) * i));
        for (final (from, to) in [(0.0, v.asleepAt), (v.wakesAt, v.goneAt)]) {
          ui.Offset? last;
          for (var t = from; t < to; t += 1 / 60) {
            final doing = v.at(t);
            final up = RoomCat.standing(doing, screen);
            if (up == null) continue;
            final at = up.$2;
            if (last != null) {
              expect((at - last).distance, lessThan(8));
              expect(at.dx, greaterThanOrEqualTo(last.dx));
            }
            last = at;
            if (doing!.$1 is CatJump) continue;
            expect(at.dy + RoomCat.moveSize.height - RoomCat.moveBelow, top);
            expect(
              at.dx + RoomCat.feet.$1,
              greaterThanOrEqualTo(RoomCat.frameFlatFrom),
            );
            expect(
              at.dx + RoomCat.feet.$2,
              lessThanOrEqualTo(RoomCat.frameFlatTo),
            );
          }
        }
        final first = RoomCat.standing(v.at(0), screen)!.$2;
        expect(first.dx + RoomCat.moveSize.width, screen.left);
        final end = RoomCat.standing(v.at(v.goneAt - 1e-4), screen)!.$2;
        expect(end.dx, screen.right);
      }
    });

    test('its moves are on the palette, its feet on the frame', () async {
      final codec = await ui.instantiateImageCodec(
        File('assets/images/${RoomCat.movesFile}').readAsBytesSync(),
      );
      final image = (await codec.getNextFrame()).image;
      final px = (await image.toByteData())!.buffer.asUint8List();
      final palette = {for (final c in Palette.all) c.toARGB32() & 0xFFFFFF};
      for (var i = 0; i < px.length; i += 4) {
        if (px[i + 3] == 0) continue;
        expect(palette, contains(px[i] << 16 | px[i + 1] << 8 | px[i + 2]));
      }
      final w = RoomCat.moveSize.width.toInt();
      final h = (RoomCat.moveSize.height - RoomCat.moveBelow).toInt();
      for (final m in CatMove.values) {
        final feet = [
          for (var x = 0; x < w; x++)
            if (px[((h - 1) * image.width + m.index * w + x) * 4 + 3] > 0) x,
        ];
        if (m == CatMove.leap || m == CatMove.fall) continue;
        expect(feet, isNotEmpty, reason: '$m');
        // Curling up, its tail swings down past this row behind it.
        if (!CatVisit.curling.contains(m)) {
          expect(feet.first, greaterThanOrEqualTo(RoomCat.feet.$1));
        }
        expect(feet.last, lessThanOrEqualTo(RoomCat.feet.$2));
      }
      image.dispose();
    });

    test('lies down and gets up a frame at a time, and walks a frame a '
        'pixel', () {
      final v = CatVisit(DateTime(2027));
      List<CatMove> held(List<CatBeat> beats) => [
        for (final b in beats)
          if (b is CatHold) b.move,
      ];
      // Down through every frame between, in order, to curled up, then
      // the sleeping cat; and back the same way.
      final down = held(v.coming);
      final settle = [
        CatMove.stand,
        ...CatVisit.lowering,
        CatMove.crouch,
        CatMove.crouchBlink,
        CatMove.crouch,
        ...CatVisit.curling,
        CatMove.curled,
      ];
      expect(down.sublist(down.length - settle.length), settle);
      expect(v.coming[v.coming.length - 2], isA<CatCurl>());
      final up = held(v.going);
      expect(up.sublist(0, 11), [
        CatMove.curled,
        ...CatVisit.curling.reversed,
        CatMove.crouch,
        ...CatVisit.lowering.reversed,
        CatMove.stand,
      ]);
      // Walking, each pixel on is the next frame, so its feet stay put.
      final walk = v.coming.whereType<CatWalk>().last;
      const screen = ui.Rect.fromLTRB(-25, -80, 377, 794);
      for (var px = 0; px < 40; px++) {
        final (move, at) = RoomCat.standing((
          walk,
          (px + 0.5) / CatVisit.speed,
        ), screen)!;
        expect(at.dx, walk.from + px);
        expect(move.index, px % CatVisit.walkFrames);
      }
    });

    testWithGame<TerrariumGame>(
      'hurried, it leaves if it\'s here and comes if it\'s away',
      () => TerrariumGame(
        random: math.Random(4),
        now: () => DateTime(2027, 1, 1, 12),
      ),
      (game) async {
        await game.ready();
        final cat = game.roomCat..update(0);
        for (var i = 0; i < 4; i++) {
          final here = cat.doing != null;
          cat
            ..hurry()
            ..update(0);
          if (here) {
            // Still curled up, just stirring.
            expect((cat.doing!.$1 as CatCurl).pose, CatPose.blink);
            await game.skipAhead(const Duration(minutes: 1));
            cat.update(0);
            expect(cat.doing, isNull);
          } else {
            expect((cat.doing!.$1 as CatJump).arriving, isTrue);
          }
        }
      },
    );

    test('comes in about one session in three, never missing four', () {
      final random = math.Random(7);
      var visits = const CatVisits();
      var came = 0;
      const sessions = 6000;
      for (var i = 0; i < sessions; i++) {
        visits = visits.opened(random);
        expect(visits.missed, lessThanOrEqualTo(CatVisits.missedMost));
        if (!visits.coming) continue;
        came++;
        visits = visits.arrived(DateTime(2027));
      }
      expect(came / sessions, closeTo(1 / 3, 0.02));
    });

    test('its visits are kept in the save, and a bad save is none', () {
      final at = DateTime.utc(2027, 1, 1, 12);
      final due = CatVisits.fromJson(
        CatVisits(arrivedAt: at, coming: true, missed: 2).toJson(),
      );
      expect((due.arrivedAt, due.coming, due.missed), (at, true, 2));
      final bad = CatVisits.fromJson({
        'arrivedAt': 'noon',
        'coming': 1,
        'missed': -3,
      });
      expect((bad.arrivedAt, bad.coming, bad.missed), (null, false, 0));
    });

    // A jar opened at noon, last open [away] before, with the cat's [visits].
    final noon = DateTime.utc(2027, 1, 1, 12);
    final saved = <CatVisits>[];
    TerrariumGame jar(CatVisits visits, {Duration? away}) => TerrariumGame(
      random: math.Random(4),
      now: () => noon,
      lastOpen: away == null ? null : noon.subtract(away),
      catVisits: visits,
      onCatVisits: saved.add,
    );
    setUp(saved.clear);

    testWithGame<TerrariumGame>(
      'due, it arrives once the player has settled, and that\'s saved',
      () => jar(const CatVisits(missed: CatVisits.missedMost)),
      (game) async {
        await game.ready();
        final cat = game.roomCat;
        expect(saved.single.coming, isTrue);
        final (from, to) = CatVisits.comesAfter;
        var t = 0.0;
        while (cat.doing == null && t <= to + 1) {
          cat.update(0.1);
          t += 0.1;
        }
        expect(t, inInclusiveRange(from - 1, to + 0.5));
        expect((cat.doing!.$1 as CatJump).arriving, isTrue);
        expect(saved.last.arrivedAt, noon);
        expect(saved.last.coming, isFalse);
        // Here already, a new session brings no other.
        final count = saved.length;
        cat.open(away: const Duration(minutes: 30));
        expect(saved.length, count);
      },
    );

    testWithGame<TerrariumGame>(
      'opened again within minutes, it\'s the same session',
      () => jar(
        const CatVisits(missed: CatVisits.missedMost),
        away: const Duration(minutes: 2),
      ),
      (game) async {
        await game.ready();
        expect(saved, isEmpty);
        game.roomCat.open(away: const Duration(minutes: 6));
        expect(saved.single.coming, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'closed before it arrived, it still comes',
      () =>
          jar(const CatVisits(coming: true), away: const Duration(minutes: 2)),
      (game) async {
        await game.ready();
        for (var i = 0; i < 62; i++) {
          game.roomCat.update(1);
        }
        expect(game.roomCat.doing, isNotNull);
      },
    );

    testWithGame<TerrariumGame>(
      'is still asleep within the hour',
      () => jar(
        CatVisits(arrivedAt: noon.subtract(const Duration(minutes: 40))),
        away: const Duration(minutes: 30),
      ),
      (game) async {
        await game.ready();
        game.roomCat.update(0);
        expect(game.roomCat.doing!.$1, isA<CatCurl>());
        expect(saved, isEmpty);
        await game.skipAhead(const Duration(minutes: 30));
        game.roomCat.update(0);
        expect(game.roomCat.doing, isNull);
      },
    );

    testWithGame<TerrariumGame>(
      'a jar left open still gets visits',
      () => jar(const CatVisits(), away: const Duration(minutes: 1)),
      (game) async {
        await game.ready();
        for (var i = 0; i < 4 * CatVisits.sessionLasts + 62; i++) {
          game.roomCat.update(1);
        }
        expect(saved.any((v) => v.arrivedAt != null), isTrue);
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
