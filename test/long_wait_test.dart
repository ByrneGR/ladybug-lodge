import 'package:flame_test/flame_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/milestone_card.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/long_wait.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/stats.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 13, 9);

/// A long wait (`docs/pacing-plan.md`): the milestone on show can only
/// move on with time, so its pill says to check back later.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the rules', () {
    const hours3 = Duration(hours: 3);

    test('a quest that waits on time is a long wait from 45 minutes', () {
      expect(
        LongWait.of(Milestone.growUp, const JarWaits(untilGrowUp: hours3)),
        hours3,
      );
      expect(
        LongWait.of(
          Milestone.growUp,
          const JarWaits(untilGrowUp: Duration(minutes: 30)),
        ),
        isNull,
        reason: 'a short wait: stick around',
      );
      expect(
        LongWait.of(Milestone.trim, const JarWaits(untilTrim: hours3)),
        hours3,
      );
      expect(
        LongWait.of(
          Milestone.regrow,
          const JarWaits(untilThirsty: hours3, untilHungry: Duration(hours: 1)),
        ),
        const Duration(hours: 1),
        reason: 'the sooner of the two',
      );
    });

    test('never while the jar wants the player, or for a quest they can '
        'do now', () {
      expect(
        LongWait.of(
          Milestone.growUp,
          const JarWaits(busy: true, untilGrowUp: hours3),
        ),
        isNull,
      );
      expect(
        LongWait.of(Milestone.play, const JarWaits(untilGrowUp: hours3)),
        isNull,
      );
      expect(LongWait.of(Milestone.growUp, JarWaits.none), isNull);
    });

    test('never says a time: later today, or tomorrow', () {
      expect(LongWait.later(hours3), 'later today');
      expect(LongWait.later(const Duration(hours: 16)), 'tomorrow');
      for (final m in Milestone.inPlay) {
        for (final d in [hours3, const Duration(hours: 16)]) {
          final said = [
            LongWait.title,
            LongWait.hint,
            ...LongWait.lines(m, d, 'Dotty'),
          ].join(' ');
          expect(said, isNot(matches(RegExp(r'\d'))), reason: '$m');
          expect(said, isNot(contains('hour')), reason: '$m');
        }
      }
      final lines = LongWait.lines(Milestone.growUp, hours3, 'Dotty');
      expect(lines.first, 'Dotty is busy growing up.');
      expect(lines.join(' '), contains('while you\'re away'));
      expect(lines.last, contains('check back later today'));
    });
  });

  group('in the jar', () {
    final fittonia = testContent.plant('fittonia');
    final baby = testContent.critter('ladybug').stages[1];
    // A grown fittonia, whole and misted: nothing to tend.
    final plants = [
      Plant(
        'fittonia',
        plot: Garden.startingPlot,
        stage: fittonia.stages.length - 1,
        plantedAt: arrived.subtract(const Duration(hours: 2)),
        mistedAt: arrived,
      ),
    ];
    // A baby an hour into its four, just fed.
    Nursery nursery({int happy = 2}) => Nursery([
      Nursling(
        'ladybug',
        stage: 1,
        name: 'Dotty',
        fedFor: const Duration(hours: 1),
        fedUntil: arrived.add(baby.mealTime),
        lasts: baby.mealTime,
        checkedAt: arrived,
        arrivedAt: arrived.subtract(const Duration(hours: 2)),
        stats: Stats(happy: happy.toDouble()),
      ),
    ]);
    TerrariumGame jar(Nursery n) => TerrariumGame(
      content: testContent,
      plants: plants,
      nursery: n,
      now: () => arrived,
    );

    testWithGame<TerrariumGame>(
      'a fed baby with its stats met: growing up is a wait of hours',
      () => jar(nursery()),
      (game) async {
        await game.ready();
        final w = game.waits;
        expect(w.busy, isFalse);
        expect(w.untilGrowUp, const Duration(hours: 3));
        expect(LongWait.of(Milestone.growUp, w), const Duration(hours: 3));
      },
    );

    testWithGame<TerrariumGame>(
      'a baby short of Happy: up to the player, not a wait',
      () => jar(nursery(happy: 1)),
      (game) async {
        await game.ready();
        expect(game.waits.untilGrowUp, isNull);
        expect(LongWait.of(Milestone.growUp, game.waits), isNull);
      },
    );
  });

  group('the pill', () {
    final upTo = Milestone.inPlay.takeWhile((m) => m != Milestone.growUp);
    final m = Milestones(done: {...upTo}, claimed: {...upTo});

    testWidgets('steps aside for "all caught up for now", and a tap says '
        'the jar keeps going', (tester) async {
      const wait = Duration(hours: 3);
      Future<void> show(Duration? wait) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MilestoneCard(
              milestones: m,
              bug: 'Dotty',
              wait: wait,
              onCollect: (_) {},
            ),
          ),
        ),
      );
      await show(wait);
      await tester.pumpAndSettle();
      expect(find.text(LongWait.title), findsOneWidget);
      expect(find.text(LongWait.hint), findsOneWidget);
      expect(find.text('Grow Dotty'), findsNothing);
      await tester.tap(find.byType(MilestoneCard));
      await tester.pumpAndSettle();
      for (final line in LongWait.lines(Milestone.growUp, wait, 'Dotty')) {
        expect(find.text(line), findsOneWidget);
      }
      await tester.tap(find.text(MilestoneHelp.gotIt));
      await tester.pumpAndSettle();
      expect(find.byType(CaughtUpHelp), findsNothing);
      // The wait over, the quest comes back.
      await show(null);
      await tester.pumpAndSettle();
      expect(find.text('Grow Dotty'), findsOneWidget);
      expect(find.text(LongWait.title), findsNothing);
    });
  });
}
