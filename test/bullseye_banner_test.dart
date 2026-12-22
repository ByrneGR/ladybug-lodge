import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/bullseye_banner.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the bullseye banner says the bonus and level, then goes', (
    tester,
  ) async {
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            BullseyeBanner(
              at: const Offset(200, 200),
              dew: 10,
              level: 3,
              onDone: () => done = true,
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text(BullseyeBanner.title), findsOneWidget);
    expect(find.text('+10 bonus dew'), findsOneWidget);
    expect(find.text('Leaf toss level 3 cleared!'), findsOneWidget);
    expect(done, isFalse);
    await tester.pump(BullseyeBanner.duration);
    expect(done, isTrue);
  });
}
