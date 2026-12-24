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
    await tester.pumpAndSettle();
  });
}
