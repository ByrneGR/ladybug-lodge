import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:little_critters/color_toast.dart';

Future<void> _show(WidgetTester tester, {bool still = false}) =>
    tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: ColorToast(text: 'Mushroom: Rose')),
        ),
      ),
    );

double _opacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(
        of: find.text('Mushroom: Rose'),
        matching: find.byType(Opacity),
      ),
    )
    .opacity;

double _scale(WidgetTester tester) => tester
    .widget<Transform>(
      find.ancestor(
        of: find.text('Mushroom: Rose'),
        matching: find.byType(Transform),
      ),
    )
    .transform
    .entry(0, 0);

void main() {
  testWidgets('pops in small and faint, holds, then fades away', (
    tester,
  ) async {
    await _show(tester);
    expect(_opacity(tester), 0);
    expect(_scale(tester), closeTo(ColorToast.startScale, 1e-6));

    await tester.pump(ColorToast.popIn);
    expect(_opacity(tester), closeTo(ColorToast.peak, 1e-6));
    expect(_scale(tester), closeTo(1, 1e-6));

    await tester.pump(ColorToast.hold);
    expect(
      _opacity(tester),
      closeTo(ColorToast.peak, 1e-6),
      reason: 'still holding',
    );

    await tester.pump(ColorToast.fadeOut ~/ 2);
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(ColorToast.peak)));

    await tester.pump(ColorToast.fadeOut ~/ 2);
    expect(_opacity(tester), 0);
  });

  testWidgets('with Reduce Motion it only fades, never scales', (tester) async {
    await _show(tester, still: true);
    expect(_scale(tester), 1);
    await tester.pump(ColorToast.popIn ~/ 2);
    expect(_scale(tester), 1);
    await tester.pump(ColorToast.total);
    expect(_opacity(tester), 0);
  });
}
