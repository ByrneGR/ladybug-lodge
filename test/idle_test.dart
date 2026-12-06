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
        CritterPose.breathe => IdleAnimation.breath[1].$2,
        CritterPose.blink => IdleAnimation.blink[1].$2,
        CritterPose.twitch => IdleAnimation.twitch[1].$2,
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

  test('one move at a time, each eased in and out, back to rest between', () {
    final runs = run(IdleAnimation(random: math.Random(2)), 120);
    // Each move's frames, in order, from rest back to rest.
    final moves = [
      IdleAnimation.breath,
      IdleAnimation.blink,
      IdleAnimation.twitch,
    ];
    var seen = 0;
    for (var i = 1; i < runs.length; i++) {
      if (runs[i].$1 == CritterPose.rest ||
          runs[i - 1].$1 != CritterPose.rest) {
        continue;
      }
      // (a smile half-blinks into its happy face)
      final move = runs[i + 1].$1 == CritterPose.happy
          ? const [
              (CritterPose.blinkHalf, 0.0),
              (CritterPose.happy, 0.0),
              (CritterPose.blinkHalf, 0.0),
            ]
          : moves.firstWhere((m) => m.first.$1 == runs[i].$1);
      if (i + move.length >= runs.length) break;
      expect(
        [for (var j = 0; j < move.length; j++) runs[i + j].$1],
        [for (final f in move) f.$1],
      );
      expect(runs[i + move.length].$1, CritterPose.rest);
      seen++;
    }
    expect(seen, greaterThan(40));
  });

  test('every frame is on screen long enough to see, at 30 fps or slower', () {
    for (final move in [
      IdleAnimation.breath,
      IdleAnimation.blink,
      IdleAnimation.twitch,
    ]) {
      for (final (pose, held) in move) {
        expect(
          held,
          greaterThanOrEqualTo(IdleAnimation.minHold),
          reason: '$pose',
        );
      }
      // Each eases in and out through its half frame.
      expect(move.first.$1, move.last.$1);
      expect(move.first.$1, isNot(move[1].$1));
    }
    expect(
      IdleAnimation.smileBlink,
      greaterThanOrEqualTo(IdleAnimation.minHold),
    );
  });

  test('a smile half-blinks in and out', () {
    final runs = run(IdleAnimation(random: math.Random(3)), 600);
    var smiles = 0;
    for (var i = 1; i < runs.length - 1; i++) {
      if (runs[i].$1 != CritterPose.happy) continue;
      expect(runs[i - 1].$1, CritterPose.blinkHalf);
      expect(runs[i + 1].$1, CritterPose.blinkHalf);
      smiles++;
    }
    expect(smiles, greaterThan(5));
  });

  test('two critters don\'t breathe in step', () {
    final a = run(IdleAnimation(random: math.Random(3)), 10);
    final b = run(IdleAnimation(random: math.Random(4)), 10);
    expect(a.map((r) => r.$1).toList(), isNot(b.map((r) => r.$1).toList()));
  });
}
