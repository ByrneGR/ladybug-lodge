import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/idle.dart';

void main() {
  /// Runs [idle] for [seconds] at 60 frames a second, returning each
  /// stretch of one pose as (pose, seconds held).
  List<(CritterPose, double)> run(IdleAnimation idle, double seconds) {
    const dt = 1 / 60;
    final out = <(CritterPose, double)>[];
    for (var t = 0.0; t < seconds; t += dt) {
      idle.update(dt);
      if (out.isNotEmpty && out.last.$1 == idle.pose) {
        out.last = (idle.pose, out.last.$2 + dt);
      } else {
        out.add((idle.pose, dt));
      }
    }
    return out;
  }

  test('it mostly rests, and shows each pose for its hold', () {
    final runs = run(IdleAnimation(random: math.Random(1)), 120);
    final total = {for (final p in CritterPose.values) p: 0.0};
    for (final (pose, held) in runs) {
      total[pose] = total[pose]! + held;
      final hold = switch (pose) {
        CritterPose.rest => null,
        CritterPose.breathe => IdleAnimation.breathHold,
        CritterPose.blink => IdleAnimation.blinkHold,
        CritterPose.twitch => IdleAnimation.twitchHold,
        _ => null,
      };
      if (hold != null) expect(held, closeTo(hold, 1 / 30), reason: '$pose');
    }
    expect(total[CritterPose.rest]!, greaterThan(120 * 0.6));
    // Every pose comes back again and again, none in lockstep.
    final count = {for (final p in CritterPose.values) p: 0};
    for (final (pose, _) in runs) {
      count[pose] = count[pose]! + 1;
    }
    expect(count[CritterPose.breathe], inInclusiveRange(30, 60));
    expect(count[CritterPose.blink], inInclusiveRange(15, 60));
    expect(count[CritterPose.twitch], inInclusiveRange(10, 35));
  });

  test('one pose at a time: each goes back to rest before the next', () {
    final runs = run(IdleAnimation(random: math.Random(2)), 120);
    for (var i = 1; i < runs.length; i++) {
      if (runs[i].$1 != CritterPose.rest) {
        expect(runs[i - 1].$1, CritterPose.rest);
      }
    }
  });

  test('two critters don\'t breathe in step', () {
    final a = run(IdleAnimation(random: math.Random(3)), 10);
    final b = run(IdleAnimation(random: math.Random(4)), 10);
    expect(a.map((r) => r.$1).toList(), isNot(b.map((r) => r.$1).toList()));
  });
}
