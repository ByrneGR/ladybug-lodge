import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/bullseye_banner.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the bullseye banner says the bonus, then goes', (tester) async {
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Stack(
          children: [
            BullseyeBanner(
              at: const Offset(200, 200),
              dew: 10,
              onDone: () => done = true,
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(BullseyeBanner.title), findsOneWidget);
    expect(find.text('+10 bonus dew'), findsOneWidget);
    expect(done, isFalse);
    await tester.pump(BullseyeBanner.duration);
    expect(done, isTrue);
  });
}
