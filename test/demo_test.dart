import 'dart:async';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/bullseye_banner.dart';
import 'package:little_critters/demo/demo.dart';
import 'package:little_critters/demo/demo_screen.dart';
import 'package:little_critters/demo/demos.dart';
import 'package:little_critters/demo/raking_demo.dart';
import 'package:little_critters/milestone_card.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/terrarium_screen.dart' show JarTool;
import 'package:little_critters/world/milestones.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the raking quests have the raking demo', () {
    expect(demoFor(Milestone.rake), rakingDemo);
    expect(demoFor(Milestone.bullseye), rakingDemo);
    expect(demoFor(Milestone.warm), isNull);
    expect(demoFor(null), isNull);
  });

  /// Plays the raking demo out at [fps]; the stage and all it said.
  Future<(DemoStage, List<String>)> play(TerrariumGame game, int fps) async {
    final stage = DemoStage(game);
    final said = <String>[];
    stage.addListener(() {
      final says = stage.says;
      if (says != null && (said.isEmpty || said.last != says)) said.add(says);
    });
    var over = false;
    unawaited(rakingDemo.play(stage).then((_) => over = true));
    for (var i = 0; i < 40 * fps && !over; i++) {
      game.update(1 / fps);
      // The script goes on between frames.
      await pumpEventQueue(times: 4);
    }
    expect(over, isTrue, reason: 'it plays to its end');
    return (stage, said);
  }

  // The basket swings in at random, so each is another fling.
  for (final fps in [20, 20, 30, 60]) {
    testWithGame<TerrariumGame>(
      'the raking demo piles the leaves, pulls them past the line and hits '
      'the basket, at $fps frames a second',
      () => rakingJar(testContent),
      (game) async {
        await game.ready();
        final (stage, said) = await play(game, fps);
        expect(stage.shown.single, isA<BullseyeBanner>());
        expect(game.basket.caught, 4);
        expect(game.litter.pieces, isEmpty);
        expect(said.join(' '), contains('past the line'));
        expect(game.raking, isFalse);
        expect(stage.finger, isNull);
        stage.dispose();
      },
    );
  }

  testWithGame<TerrariumGame>(
    'with Reduce Motion it piles the leaves and flings them, with no basket',
    () => rakingJar(testContent),
    (game) async {
      await game.ready();
      game.reduceMotion = true;
      final (stage, said) = await play(game, 20);
      expect(game.litter.pieces, isEmpty);
      expect(said.join(' '), isNot(contains('basket')));
      stage.dispose();
    },
  );

  testWithGame<TerrariumGame>(
    'closed midway, a demo stops where it is',
    () => rakingJar(testContent),
    (game) async {
      await game.ready();
      final stage = DemoStage(game);
      unawaited(rakingDemo.play(stage));
      stage.dispose();
      game.update(5);
      await pumpEventQueue(times: 4);
      expect(game.raking, isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'the player\'s jar holds still under a demo, then goes on',
    () => rakingJar(testContent),
    (game) async {
      await game.ready();
      game.onHold = true;
      expect(game.paused, isTrue);
      game.onHold = false;
      expect(game.paused, isFalse);
    },
  );

  testWidgets('a quest\'s help has See demo only if there\'s one', (
    tester,
  ) async {
    var shown = 0;
    Future<void> open(VoidCallback? onDemo) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => MilestoneHelp.show(
                context,
                milestone: Milestone.rake,
                bug: 'Dotty',
                onDemo: onDemo,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(null);
    expect(find.text(MilestoneHelp.seeDemo), findsNothing);
    await tester.tap(find.text(MilestoneHelp.gotIt));
    await tester.pumpAndSettle();
    await open(() => shown++);
    await tester.tap(find.text(MilestoneHelp.seeDemo));
    await tester.pumpAndSettle();
    expect(shown, 1);
    expect(find.byType(MilestoneHelp), findsNothing);
  });

  testWidgets('a demo says what it is, and its x closes it', (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => DemoScreen.show(
              context,
              demo: rakingDemo,
              content: testContent,
              toolBar: (lit, keyOf) =>
                  SizedBox(key: keyOf(JarTool.rake), width: 56, height: 56),
              note: Text.new,
            ).then((_) => closed = true),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('${DemoScreen.badge}: ${rakingDemo.title}'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip(DemoScreen.close));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DemoScreen), findsNothing);
    expect(closed, isTrue);
  });
}
