import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/dew_flight.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('one drop a dewdrop, up to a handful', () {
    expect(DewFlight.dropsFor(3), 3);
    expect(DewFlight.dropsFor(40), DewFlight.most);
    expect(DewFlight.dropsFor(0), 1);
  });

  test('each drop starts at the pill and ends at the bank', () {
    const from = Offset(200, 80);
    const to = Offset(40, 20);
    for (var i = 0; i < 5; i++) {
      expect(DewFlight.at(from, to, i, 5, 0).$1, from);
      final (end, _) = DewFlight.at(from, to, i, 5, 1);
      expect((end - to).distance, lessThan(0.01));
    }
  });

  testWidgets('each drop lands once, in turn, then it is done', (tester) async {
    final landed = <int>[];
    var done = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            DewFlight(
              from: const Offset(200, 80),
              to: const Offset(40, 20),
              drops: 4,
              onLand: landed.add,
              onDone: () => done++,
            ),
          ],
        ),
      ),
    );
    await tester.pump(DewFlight.travel ~/ 2);
    expect(landed, isEmpty);
    await tester.pump(
      DewFlight.travel ~/ 2 +
          DewFlight.stagger +
          const Duration(milliseconds: 20),
    );
    expect(landed, [0, 1]);
    await tester.pump(DewFlight.timeFor(4));
    expect(landed, [0, 1, 2, 3]);
    expect(done, 1);
  });
}
