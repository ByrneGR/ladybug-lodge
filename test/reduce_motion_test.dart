import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The game, as the app shows it with the platform's accessibility
/// [features].
Future<TerrariumGame> gameWith(
  WidgetTester tester,
  FakeAccessibilityFeatures features,
) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue = features;
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const LittleCrittersApp(),
    ),
  );
  return tester
      .widget<GameWidget<TerrariumGame>>(find.byType(GameWidget<TerrariumGame>))
      .game!;
}

void main() {
  testWidgets('the scene moves when nothing asks it not to', (tester) async {
    final game = await gameWith(tester, const FakeAccessibilityFeatures());
    expect(game.reduceMotion, isFalse);
  });

  testWidgets("iOS's Reduce Motion holds the scene still", (tester) async {
    final game = await gameWith(
      tester,
      const FakeAccessibilityFeatures(reduceMotion: true),
    );
    expect(game.reduceMotion, isTrue);
  });

  testWidgets("Android's Remove animations holds the scene still", (
    tester,
  ) async {
    final game = await gameWith(
      tester,
      const FakeAccessibilityFeatures(disableAnimations: true),
    );
    expect(game.reduceMotion, isTrue);
  });
}
