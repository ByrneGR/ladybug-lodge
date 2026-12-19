import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/level_badge.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget badge(int exp, {bool still = false, VoidCallback? onTap}) =>
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: Center(
              child: LevelBadge(exp: exp, onTap: onTap ?? () {}),
            ),
          ),
        ),
      );

  String number(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('levelNumber'))).data!;

  double bar(WidgetTester tester) =>
      (tester
                  .widget<CustomPaint>(find.byKey(const ValueKey('levelBar')))
                  .painter!
              as LevelBarPainter)
          .share;

  testWidgets('shows the level and the exp toward the next', (tester) async {
    await tester.pumpWidget(badge(55));
    expect(number(tester), '3');
    expect(bar(tester), closeTo(5 / 40, 0.001));
    expect(
      tester.getSemantics(find.byType(LevelBadge)).label,
      contains('Caretaker level 3, 35 exp to the next'),
    );
  });

  testWidgets('a level up rolls the number over, then settles', (tester) async {
    await tester.pumpWidget(badge(10));
    expect(number(tester), '1');
    await tester.pumpWidget(badge(25));
    // Still filling the old level's ring.
    await tester.pump(LevelBadge.levelTime * 0.15);
    expect(number(tester), '1');
    await tester.pump(LevelBadge.levelTime * 0.5);
    expect(number(tester), '2');
    await tester.pumpAndSettle();
    expect(number(tester), '2');
    expect(bar(tester), closeTo(5 / 30, 0.001));
  });

  testWidgets('new exp sweeps the bar on', (tester) async {
    await tester.pumpWidget(badge(20));
    expect(bar(tester), 0);
    await tester.pumpWidget(badge(35));
    await tester.pump(LevelBadge.fillTime * 0.1);
    expect(bar(tester), inExclusiveRange(0, 0.5));
    await tester.pumpAndSettle();
    expect(bar(tester), closeTo(0.5, 0.001));
  });

  testWidgets('with Reduce Motion it just changes', (tester) async {
    await tester.pumpWidget(badge(10, still: true));
    await tester.pumpWidget(badge(25, still: true));
    await tester.pump();
    expect(number(tester), '2');
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('its card says how far to the next level', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: LevelBadge(
                exp: 30,
                onTap: () => LevelCard.show(context, exp: 30),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(LevelBadge));
    await tester.pumpAndSettle();
    expect(find.text('Level 2'), findsOneWidget);
    expect(find.text('10 of 30 exp'), findsOneWidget);
    expect(find.text('20 to level 3'), findsOneWidget);
    await tester.tap(find.text(LevelCard.gotIt));
    await tester.pumpAndSettle();
    expect(find.byType(LevelCard), findsNothing);
  });
}
