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
    expect(SaveStore(prefs).read('settings'), {'showMap': true});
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
}
