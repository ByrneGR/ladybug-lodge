import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/cheer.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/flight.dart';
import 'package:little_critters/world/hop_flutter.dart';
import 'package:little_critters/world/idle.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

/// A young critter trying its soft wings: a buzz on its spot, or a short
/// wobbly hop along, never a flight.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.planter;
  const dt = 1 / 60;

  test('it cracks open, buzzes up, drops back with a bump and stumbles', () {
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
    // Down with a squash, pitched forward, then catching itself.
    expect(poses.sublist(poses.length - 3), CritterPose.tryingWings);
    expect(top, inInclusiveRange(HopFlutter.height, HopFlutter.height + 1));
    expect(f.pose, CritterPose.rest);
    expect(f.lift, 0);
  });

  test('it teeters in the air and skids on as it stumbles, then steps back '
      'to its spot', () {
    for (final way in [1, -1]) {
      final f = HopFlutter();
      var furthest = 0.0, teetered = false;
      while (!f.done) {
        final d = f.drift(way);
        if (f.airborne && d * way < 0) teetered = true;
        if (f.pose == CritterPose.stumble || f.pose == CritterPose.steady) {
          expect(d * way, greaterThanOrEqualTo(0), reason: 'ahead, not back');
        }
        furthest = math.max(furthest, d * way);
        f.update(dt);
      }
      expect(teetered, isTrue);
      expect(furthest, closeTo(HopFlutter.skid, 0.2));
      expect(f.drift(way), 0, reason: 'back on its spot');
    }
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
      1 / (Flight.beatRate * Flight.beatFrames.length),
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

  test('resting, it tries its wings now and then: on its spot, or a short '
      'wobbly hop to the next node along the way it faces', () {
    var tries = 0, hops = 0;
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
      var from = w.node;
      run(w, 240, () {
        expect(w.flying, isFalse);
        final f = w.fluttering;
        if (f != null) {
          if (was == null) {
            tries++;
            at = w.at;
            from = w.node;
            expect(w.travelling, isFalse, reason: 'only from a rest');
          }
          if (!f.hops) expect(w.at, at, reason: 'it stays on its spot');
          expect(w.lift, f.lift);
          expect(w.pose, f.pose);
        } else if (was case final f? when f.hops) {
          hops++;
          // Down on the next node along a straight path, ahead of it.
          expect(w.node, isNot(from));
          expect(map.edgeBetween(from, w.node)?.via, isEmpty);
          expect(w.at, map.node(w.node).at);
          final d = (w.at - at).distance;
          expect(d, inInclusiveRange(Wander.hopLeast, Wander.hopMost));
          final way = w.facing == Facing.right ? 1 : -1;
          expect((w.at.dx - at.dx) * way, greaterThan(0));
        }
        was = f;
      });
    }
    expect(tries, greaterThan(8));
    expect(hops, greaterThan(3));
    expect(hops, lessThan(tries), reason: 'some still flop on the spot');
  });

  test('a hop lurches along from its spot to where it lands, higher and '
      'longer the further it goes', () {
    const from = Offset(100, 200), to = Offset(130, 196);
    final f = HopFlutter(from: from, to: to);
    final spot = HopFlutter();
    expect(f.duration, greaterThan(spot.duration));
    var top = 0.0, along = 0.0;
    final line = to - from;
    while (!f.done) {
      final at = f.at!;
      if (f.time < HopFlutter.opening.length * 0.08) expect(at, from);
      final share =
          ((at - from).dx * line.dx + (at - from).dy * line.dy) /
          line.distanceSquared;
      expect(
        share,
        greaterThanOrEqualTo(along - 1e-9),
        reason: 'no going back',
      );
      along = share;
      top = math.max(top, f.lift);
      f.update(dt);
    }
    expect(f.at, to);
    expect(top, greaterThan(HopFlutter.height));
    expect(
      top,
      lessThanOrEqualTo(HopFlutter.hopHeightMost + HopFlutter.wobble),
    );
  });

  test('not when it can fly, nor with Reduce Motion', () {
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
}
