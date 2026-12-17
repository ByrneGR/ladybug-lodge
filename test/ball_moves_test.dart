import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/plants.dart';

import 'content_helper.dart';

/// Ball moves are data (`BallMove`, a stage's manifest `ball`): each
/// stage's moves are on its sheet, a baby kicks and smacks with its tail,
/// and a stage without any plays the old hops.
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
