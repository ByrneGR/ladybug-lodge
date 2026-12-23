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
import 'package:little_critters/world/quest_queue.dart';
import 'package:little_critters/world/stats.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 13, 9);

/// A long wait (`docs/pacing-plan.md`): the milestone on show can only
/// move on with time, so its pill says to check back later.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the rules', () {
    const hours3 = Duration(hours: 3);

    test('a quest that waits on time is a long wait from 5 minutes', () {
      expect(
        LongWait.of(Milestone.growUp, const JarWaits(untilGrowUp: hours3)),
        hours3,
      );
      expect(
        LongWait.of(
          Milestone.growUp,
          const JarWaits(untilGrowUp: Duration(minutes: 4)),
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
      expect(LongWait.later(const Duration(minutes: 10)), 'in a little while');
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
    Nursery nursery({
      int happy = 2,
      Duration fedFor = const Duration(hours: 1),
    }) => Nursery([
      Nursling(
        'ladybug',
        stage: 1,
        name: 'Dotty',
        fedFor: fedFor,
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
        expect(game.waits.short, (bug: 'Dotty', stat: Stat.happy));
        final now = QuestQueue.showing(Milestone.growUp, game.waits);
        expect(now.short, Stat.happy);
        expect(now.rests, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a baby fed enough: ready, by name, but not to fly',
      () => jar(nursery(fedFor: const Duration(hours: 4))),
      (game) async {
        await game.ready();
        expect(game.waits.readyToGrowUp, (bug: 'Dotty'));
        expect(game.waits.readyToFly, isNull);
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
      expect(find.text("Dotty's ready to grow up!"), findsNothing);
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
      expect(find.text("Dotty's ready to grow up!"), findsOneWidget);
      expect(find.text(LongWait.title), findsNothing);
    });

    testWidgets('shows nothing while it rests, and the stat a bug is short '
        'of', (tester) async {
      Future<void> show({Stat? short, bool rests = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MilestoneCard(
                milestones: m,
                bug: 'Dotty',
                short: short,
                rests: rests,
                onCollect: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(rests: true);
      expect(find.byType(Text), findsNothing);
      await show(short: Stat.happy);
      expect(find.text('Make Dotty happier'), findsOneWidget);
      await tester.tap(find.byType(MilestoneCard));
      await tester.pumpAndSettle();
      expect(find.textContaining('Play ball with it'), findsOneWidget);
    });

    for (final still in [false, true]) {
      testWidgets('blows away once read, and stays gone till the next wait'
          '${still ? ' (Reduce Motion)' : ''}', (tester) async {
        var dusted = false;
        var tapsBehind = 0;
        Future<void> show(Duration? wait) => tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Scaffold(
                body: Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => tapsBehind++,
                      ),
                    ),
                    StatefulBuilder(
                      builder: (context, setState) => Align(
                        alignment: Alignment.topCenter,
                        child: MilestoneCard(
                          milestones: m,
                          bug: 'Dotty',
                          wait: wait,
                          dusted: dusted,
                          onDusted: () => setState(() => dusted = true),
                          onCollect: (_) {},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await show(const Duration(hours: 3));
        await tester.pump(const Duration(seconds: 1));
        final at = tester.getCenter(find.text(LongWait.title));
        await tester.pump(const Duration(milliseconds: 1500));
        expect(dusted, isFalse, reason: 'time to read it');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(dusted, still, reason: 'with Reduce Motion it just goes');
        await tester.tapAt(at);
        expect(tapsBehind, 1, reason: 'a tap reaches the jar through dust');
        await tester.pumpAndSettle();
        expect(dusted, isTrue);
        expect(find.text(LongWait.title), findsNothing);
        await show(null);
        await tester.pumpAndSettle();
        expect(find.text("Dotty's ready to grow up!"), findsOneWidget);
      });
    }

    testWidgets('waits while its help is open over it', (tester) async {
      var dusted = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MilestoneCard(
              milestones: m,
              bug: 'Dotty',
              wait: const Duration(hours: 3),
              onDusted: () => dusted = true,
              onCollect: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(LongWait.title));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(dusted, isFalse);
      await tester.tap(find.text(MilestoneHelp.gotIt));
      await tester.pumpAndSettle();
      await tester.pump(MilestoneCard.caughtUpFor);
      await tester.pumpAndSettle();
      expect(dusted, isTrue);
    });
  });
}
