import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/ball_moves.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';

/// Ball moves are data (`BallMove`, a stage's manifest `ball`): each
/// stage's moves are on its sheet, a baby kicks and smacks with its tail,
/// a grown one now and then flies up to kick a hard throw, and a stage
/// without any plays the old hops.
void main() {
  final ladybug = testContent.critters.firstWhere((c) => c.id == 'ladybug');

  test('every stage that plays has a header and a way to play a lying ball, '
      'every frame on its sheet', () {
    for (final kind in testContent.critters) {
      for (final stage in kind.stages.where((s) => !s.isEgg && s.walks)) {
        final moves = stage.ballMoves;
        expect(stage.ballMovesFor(BallTouch.header), isNotEmpty);
        expect(stage.ballMovesFor(BallTouch.rest), isNotEmpty);
        for (final m in moves) {
          for (final (pose, _) in m.steps) {
            expect(stage.has(pose), isTrue, reason: '${stage.name} $pose');
          }
          // It meets the ball on a frame of its own, not the end.
          if (m.steps.isNotEmpty) {
            expect(m.poseAt(m.contactAt), isNotNull);
            expect(m.contactAt, lessThan(m.length));
          }
        }
      }
    }
  });

  test('the baby kicks in front and smacks with its tail behind', () {
    final baby = ladybug.stageNamed('baby')!;
    final byName = {for (final m in baby.ballMoves) m.name: m};
    expect(byName.keys, containsAll(['header', 'kick', 'tail']));
    expect(byName['kick']!.poseAt(byName['kick']!.contactAt), CritterPose.kick);
    expect(byName['kick']!.backwardOn(baby), isFalse);
    expect(
      byName['tail']!.poseAt(byName['tail']!.contactAt),
      CritterPose.tailSwipe,
    );
    expect(byName['tail']!.backwardOn(baby), isTrue);
    // A tail can't head a ball.
    expect(byName['tail']!.touches, isNot(contains(BallTouch.header)));
  });

  test('the grown one flies up to kick a hard throw, now and then', () {
    final grown = ladybug.stageNamed('grown')!;
    final air = grown.ballMoves.firstWhere((m) => m.airborne);
    expect(grown.flies, isTrue);
    // Up a header's way, but on a hard throw, and less often than a header.
    expect(air.touches, {BallTouch.header});
    expect(air.minPower, greaterThan(0.4));
    final header = grown.ballMovesFor(BallTouch.header);
    expect(header.map((m) => m.name), containsAll(['header', 'airKick']));
    expect(air.weight, lessThan(1));
    // Its foot out as the ball's met, well up in the air; on the ground
    // at each end.
    expect(air.poseAt(air.contactAt), CritterPose.airKick);
    expect(air.liftAt(air.contactAt), greaterThan(20));
    expect(air.liftAt(0), 0);
    expect(air.liftAt(air.length), 0);
    // Its wings beat on the way up and down (cycled from `fly`).
    final shown = {for (final (p, _) in air.steps) p};
    expect(shown, containsAll(CritterPose.fly));
    // No frame held too short to show.
    var from = 0.0;
    for (final (_, until) in air.steps) {
      expect(until - from, greaterThan(1 / 40));
      from = until;
    }
    // A stage that can't fly can't have one.
    final adolescent = ladybug.stageNamed('adolescent')!;
    expect(adolescent.ballMoves.any((m) => m.airborne), isFalse);
  });

  test('a move off the ground must start and end on it, and only for a '
      'stage that flies', () {
    Map<String, Object?> move(List<List<num>> lift) => {
      'name': 'up',
      'touches': ['header'],
      'steps': [
        ['rest', 0.2],
        ['fly', 0.6],
        ['happy', 1.0],
      ],
      'contact': 0.4,
      'reach': [18, 18],
      'lift': lift,
    };
    final m = BallMove.fromJson(
      move([
        [0.2, 0],
        [0.4, 20],
        [0.8, 0],
      ]),
    );
    expect(m.airborne, isTrue);
    expect(m.liftAt(0.4), 20);
    expect(m.liftAt(0.3), inExclusiveRange(0, 20));
    expect(
      () => BallMove.fromJson(
        move([
          [0.2, 0],
          [0.4, 20],
        ]),
      ),
      throwsFormatException,
    );
    expect(
      () => CritterStage.fromJson({
        'name': 'grown',
        'sheet': 'x',
        'size': [20, 20],
        'foot': [10, 20],
        'shadow': {'halfWidth': 4, 'halfHeight': 1},
        'poses': ['rest', 'happy', ...CritterPose.fly.map((p) => p.name)],
        'flight': 'none',
        'ball': [
          move([
            [0.2, 0],
            [0.4, 20],
            [0.8, 0],
          ]),
        ],
      }),
      throwsFormatException,
    );
  });

  test('a stage with no moves of its own hops to play', () {
    const stage = CritterStage(
      name: 'grown',
      look: CritterLook.named('x'),
      size: Size(20, 20),
      foot: Offset(10, 20),
      shadow: FootShadow(halfWidth: 4, halfHeight: 1),
    );
    expect(stage.ballMoves.map((m) => m.name), ['header', 'bump']);
    expect(stage.ballMoves.every((m) => m.hopHeight > 0), isTrue);
  });

  test('a move naming a frame its sheet lacks, or a contact outside its '
      'steps, is refused', () {
    Map<String, Object?> stage(Map<String, Object?> move) => {
      'name': 'grown',
      'sheet': 'x',
      'size': [20, 20],
      'foot': [10, 20],
      'shadow': {'halfWidth': 4, 'halfHeight': 1},
      'poses': ['rest', 'happy'],
      'ball': [move],
    };
    final good = {
      'name': 'kick',
      'touches': ['roll'],
      'steps': [
        ['rest', 0.1],
        ['happy', 0.3],
      ],
      'contact': 0.15,
      'reach': [18, 18],
    };
    expect(CritterStage.fromJson(stage(good)).ballMoves.length, 2);
    expect(
      () => CritterStage.fromJson(
        stage({
          ...good,
          'steps': [
            ['kick', 0.3],
          ],
        }),
      ),
      throwsFormatException,
    );
    expect(
      () => CritterStage.fromJson(stage({...good, 'contact': 0.5})),
      throwsFormatException,
    );
  });
}
