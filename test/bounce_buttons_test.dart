import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/bounce_buttons.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('each button presses as the finger comes down, under the '
      'last press\'s word', (tester) async {
    final hits = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: BounceButtons(
            onHit: hits.add,
            call: const BounceCall(0, 'Perfect!', BounceCallHow.perfect),
          ),
        ),
      ),
    );
    expect(find.text('Perfect!'), findsOneWidget);
    for (final label in ['Left', 'Middle', 'Right']) {
      final finger = await tester.startGesture(
        tester.getCenter(find.bySemanticsLabel(label)),
      );
      expect(hits, hasLength(['Left', 'Middle', 'Right'].indexOf(label) + 1));
      await finger.up();
    }
    expect(hits, [-1, 0, 1]);
    // The side buttons' arrows point in, at the middle.
    expect(
      tester.getCenter(find.byIcon(Icons.arrow_forward_rounded)).dx,
      lessThan(tester.getCenter(find.byIcon(Icons.arrow_back_rounded)).dx),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('a streak shows its count from two in a row, with a flash on '
      'the button pressed and the fever\'s glow', (tester) async {
    Widget buttons(int streak, {BounceFlash? flash}) => MaterialApp(
      home: Stack(
        children: [
          if (streak >= 3) const BounceFever(tier: 1),
          Center(
            child: BounceButtons(
              onHit: (_) {},
              streak: streak,
              tier: streak ~/ 3,
              best: streak > 1 ? 23 : 0,
              beaten: streak > 1,
              flash: flash,
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(buttons(1));
    expect(find.textContaining('×'), findsNothing);
    expect(find.textContaining('Best'), findsNothing, reason: 'none yet');
    await tester.pumpWidget(
      buttons(5, flash: const BounceFlash(0, 1, good: true)),
    );
    expect(find.text('×5'), findsOneWidget);
    expect(find.text('Best 23'), findsOneWidget, reason: 'the high score');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(
      buttons(0, flash: const BounceFlash(1, -1, good: false)),
    );
    expect(find.textContaining('×'), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
