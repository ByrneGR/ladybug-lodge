import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the map button shows and hides the map, and is saved', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Show map'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Show map'));
    await tester.pump();
    expect(container.read(settingsProvider).showMap, isTrue);
    expect(find.bySemanticsLabel('Hide map'), findsOneWidget);
    expect(SaveStore(prefs).read('settings'), {
      'showMap': true,
      'freshLadybug': false,
    });
  });

  testWidgets('the debug clock button moves the jar an hour on a tap', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Move the clock an hour on'));
    await tester.pump();
    expect(find.bySemanticsLabel('Clock: 1h ahead'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Clock: 1h ahead'));
    await tester.pump();
    expect(find.text('+2h'), findsOneWidget);
  });

  testWidgets('the Plant button opens the seed tray, and it closes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    expect(find.text('Seeds'), findsNothing);
    await tester.tap(find.text('Plant'));
    await tester.pump();
    expect(find.text('Seeds'), findsOneWidget);
    expect(find.text('Plant'), findsNothing, reason: 'hidden under the tray');
    expect(find.text('Feed'), findsNothing, reason: 'hidden under the tray');
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    expect(find.text('Seeds'), findsNothing);
    expect(find.text('Plant'), findsOneWidget);
    expect(find.text('Feed'), findsOneWidget, reason: 'beside Plant');
  });

  testWidgets('the Paint button gets the paintbrush out, and Done puts it '
      'away', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Paint'));
    await tester.pump();
    expect(find.text('Tap a plant to change its color'), findsOneWidget);
    expect(find.text('Plant'), findsNothing, reason: 'the hint stands in');
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(find.text('Tap a plant to change its color'), findsNothing);
    expect(find.text('Paint'), findsOneWidget);
  });
}
