import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/grow_up_intro.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';

void main() {
  final ladybug = testContent.critter('ladybug');
  final adolescent = ladybug.stages.firstWhere((s) => s.name == 'adolescent');
  final baby = ladybug.stages.firstWhere((s) => s.name == 'baby');

  testWidgets('introduces the bug by name, stage and what it can do', (
    tester,
  ) async {
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GrowUpIntro(
            name: 'Dotty',
            type: ladybug,
            from: baby,
            to: adolescent,
            onDone: () => done++,
          ),
        ),
      ),
    );
    await tester.pump(growUpIntroDuration * 0.8);
    expect(find.text('DOTTY'), findsWidgets);
    expect(find.text('ADOLESCENT LADYBUG'), findsWidgets);
    expect(find.text('Trying its wings!'), findsOneWidget);
    expect(done, 0);
    await tester.pump(growUpIntroDuration * 0.3);
    expect(done, 1);
  });

  testWidgets('a tap skips it, once', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GrowUpIntro(
            name: 'Dotty',
            type: ladybug,
            from: baby,
            to: adolescent,
            onDone: () => done++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(GrowUpIntro));
    await tester.pump(growUpIntroDuration);
    expect(done, 1);
  });

  test('every pose it shows is on the stage\'s sheet or falls back to one', () {
    for (final stage in ladybug.stages.skip(ladybug.firstAfterEgg)) {
      for (var t = 0.0; t <= 1; t += 0.01) {
        expect(stage.poses, contains(stage.shown(GrowUpIntro.poseAt(t))));
        expect(stage.poses, contains(stage.shown(GrowUpIntro.oldPoseAt(t))));
      }
    }
  });

  test('its tagline says how the new stage gets about', () {
    expect(growUpTagline(ladybug.grown), 'Takes to the sky!');
    expect(growUpTagline(adolescent), 'Trying its wings!');
    expect(growUpTagline(baby), 'Ready to explore!');
  });
}
