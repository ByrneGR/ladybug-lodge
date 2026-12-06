import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/world/cheer.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/flight.dart';
import 'package:little_critters/world/hop_flutter.dart';
import 'package:little_critters/world/idle.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

/// The adolescent ladybug trying its soft wings: a hop and a buzz on its
/// spot, never a flight.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.sunsetJar;
  const dt = 1 / 60;

  test('it cracks open, buzzes up and drops back with a bump', () {
    final f = HopFlutter();
    final poses = <CritterPose>[];
    var top = 0.0;
    while (!f.done) {
      if (poses.isEmpty || poses.last != f.pose) poses.add(f.pose);
      top = math.max(top, f.lift);
      if (!f.airborne) expect(f.lift, 0);
      f.update(dt);
    }
    // Its wings slide out and its shell parts a pixel at a time.
    expect(poses.take(4), CritterPose.liftoff);
    expect(poses.where(CritterPose.fly.contains), isNotEmpty);
    // Down with a squash, then folding away the way it opened.
    expect(poses.sublist(poses.length - 3), [
      CritterPose.flutterLand,
      CritterPose.liftoff1,
      CritterPose.liftoff0,
    ]);
    expect(top, inInclusiveRange(HopFlutter.height, HopFlutter.height + 1));
    expect(f.pose, CritterPose.rest);
    expect(f.lift, 0);
  });

  test('every frame is held long enough to see, at 30 fps or slower', () {
    for (final (pose, held) in [...HopFlutter.opening, ...HopFlutter.closing]) {
      expect(
        held,
        greaterThanOrEqualTo(IdleAnimation.minHold),
        reason: '$pose',
      );
    }
    // Buzzing, a frame every 1/24 s.
    expect(
      1 / (HopFlutter.beatRate * CritterPose.buzz.length),
      greaterThanOrEqualTo(IdleAnimation.minHold),
    );
    for (final t in [
      Cheer.crouchTime,
      Cheer.squashTime,
      Cheer.blinkTime,
      Flight.turnTime / 2,
      1 / (Flight.beatRate * CritterPose.fly.length),
    ]) {
      expect(t, greaterThanOrEqualTo(IdleAnimation.minHold - 1e-9));
    }
  });

  /// Runs [w] for [seconds], calling [each] every step.
  void run(Wander w, double seconds, void Function() each) {
    for (var t = 0.0; t < seconds; t += dt) {
      w.update(dt);
      each();
    }
  }

  test('resting, it tries its wings now and then, on its spot', () {
    var tries = 0;
    for (var seed = 0; seed < 6; seed++) {
      final w = Wander(
        map: map,
        node: 'middleWest',
        random: math.Random(seed),
        canFly: false,
        canFlutter: true,
      );
      HopFlutter? was;
      var at = w.at;
      run(w, 240, () {
        expect(w.flying, isFalse);
        final f = w.fluttering;
        if (f != null) {
          if (was == null) {
            tries++;
            at = w.at;
            expect(w.travelling, isFalse, reason: 'only from a rest');
          }
          expect(w.at, at, reason: 'it stays on its spot');
          expect(w.lift, f.lift);
          expect(w.pose, f.pose);
        }
        was = f;
      });
    }
    expect(tries, greaterThan(12));
  });

  test('not when it can fly, nor with Reduce Motion, nor asleep', () {
    for (final w in [
      Wander(map: map, node: 'middleWest', random: math.Random(1)),
      Wander(
        map: map,
        node: 'middleWest',
        random: math.Random(1),
        canFly: false,
        canFlutter: true,
        reduceMotion: true,
      ),
      Wander(
        map: map,
        node: 'middleWest',
        random: math.Random(1),
        canFly: false,
        canFlutter: true,
      )..night = true,
    ]) {
      run(w, 200, () => expect(w.fluttering, isNull));
    }
  });

  test('tapped mid-flutter, it carries on', () {
    final w = Wander(
      map: map,
      node: 'middleWest',
      random: math.Random(2),
      canFly: false,
      canFlutter: true,
    );
    for (var t = 0.0; w.fluttering == null; t += dt) {
      expect(t, lessThan(300));
      w.update(dt);
    }
    expect(w.cheer(toward: Facing.left), isFalse);
    expect(w.cheering, isNull);
  });

  group('the adolescent ladybug', () {
    final ladybug = testContent.critter('ladybug');
    final young = ladybug.stageNamed('adolescent')!;

    test('comes before the grown one, a day apart, and only flutters', () {
      expect([for (final s in ladybug.stages) s.name], ['adolescent', 'grown']);
      expect(young.growTime, const Duration(hours: 24));
      expect(young.flutters, isTrue);
      expect(young.flies, isFalse);
      expect(young.walks, isTrue);
      expect(ladybug.grown.flies, isTrue);
      expect(young.look.sprite, 'critters/ladybug_adolescent.png');
      // The same canvas and feet as grown, so it can take its place.
      expect(young.size, ladybug.grown.size);
      expect(young.foot, ladybug.grown.foot);
      expect(young.shadow.halfWidth, lessThan(ladybug.grown.shadow.halfWidth));
    });

    test('has no spots on its shell yet', () async {
      // The spots are the shell's chitin marks: count them in the rest
      // frame's shell rows (below the face, above the feet).
      Future<int> spots(CritterStage stage) async {
        final px = await bytesOf(await decode(stage.look.sprite));
        final w = stage.size.width.toInt() * stage.poses.length;
        const spot = Palette.chitin1;
        var n = 0;
        for (var y = 42; y < 56; y++) {
          for (var x = 18; x < 52; x++) {
            final i = (y * w + x) * 4;
            final c = Color.fromARGB(px[i + 3], px[i], px[i + 1], px[i + 2]);
            if (c == spot) n++;
          }
        }
        return n;
      }

      expect(await spots(ladybug.grown), greaterThan(10));
      expect(await spots(young), 0);
    });
  });
}
