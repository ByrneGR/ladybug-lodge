import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a swipe slides the view, then it eases back to the window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    final game = tester
        .widget<GameWidget<TerrariumGame>>(
          find.byType(GameWidget<TerrariumGame>),
        )
        .game!;
    for (var i = 0; i < 50 && !game.isLoaded; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.isLoaded, isTrue);
    expect(game.fit!.panLimits.$2, greaterThan(0));

    await tester.drag(
      find.byType(GameWidget<TerrariumGame>),
      const Offset(200, 0),
    );
    await tester.pump();
    final rest = game.fit!.restPan;
    expect(rest, greaterThan(0));
    expect(game.pan, isNot(rest));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.pan, rest);
  });
}
