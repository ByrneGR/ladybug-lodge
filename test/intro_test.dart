import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:little_critters/intro/gardens_scene.dart';
import 'package:little_critters/intro/intro_art.dart';
import 'package:little_critters/intro/intro_screen.dart';
import 'package:little_critters/intro/opening_lines.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/settings.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => IntroScreen.enabled = true);
  tearDown(() => IntroScreen.enabled = false);

  test('it plays on a first launch only', () {
    expect(IntroScreen.shouldPlay(seen: false, hasJar: false), isTrue);
    expect(IntroScreen.shouldPlay(seen: true, hasJar: false), isFalse);
    expect(IntroScreen.shouldPlay(seen: false, hasJar: true), isFalse);
  });

  test('having seen it is saved', () {
    expect(Settings.fromJson(const {}).introSeen, isFalse);
    final seen = Settings.fromJson(
      const Settings().copyWith(introSeen: true).toJson(),
    );
    expect(seen.introSeen, isTrue);
  });

  test('every line is short enough for the box', () {
    for (final line in OpeningLines.all) {
      expect(line.length, lessThanOrEqualTo(100), reason: line);
    }
  });

  test('the ladybugs walk over to their eggs and stay on the rim', () {
    expect(GardensScene.motherAt(0), GardensScene.walkFrom);
    expect(GardensScene.motherAt(60), GardensScene.walkTo);
    expect(GardensScene.motherAt(0, still: true), GardensScene.walkTo);
    for (var t = 0.0; t < 20; t += .5) {
      final mother = GardensScene.motherAt(t);
      // Her shell's right edge, and the last baby's tail.
      expect(mother + 20, lessThan(GardensScene.rimTo));
      final tail = mother - GardensScene.babies.first - 46;
      expect(tail, greaterThanOrEqualTo(GardensScene.rimFrom));
    }
    expect(GardensScene.walkTo + 20, lessThan(GardensScene.clutch.first.$1));
  });

  test('the egg rides in Piper\'s basket', () {
    expect(
      (Offset.zero & IntroArt.courierSize).contains(IntroArt.eggSeat),
      isTrue,
    );
  });

  Future<ProviderContainer> app(
    WidgetTester tester,
    Map<String, Object> save,
  ) async {
    SharedPreferences.setMockInitialValues(save);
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
    return container;
  }

  testWidgets('a first launch opens on it, and Skip goes to the jar', (
    tester,
  ) async {
    final container = await app(tester, {});
    expect(find.byType(IntroScreen), findsOneWidget);
    expect(find.byType(TerrariumScreen), findsNothing);

    await tester.tap(find.bySemanticsLabel(IntroScreen.skipLabel));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(IntroScreen), findsNothing);
    expect(find.byType(TerrariumScreen), findsOneWidget);
    expect(container.read(settingsProvider).introSeen, isTrue);
  });

  testWidgets('a player with a jar never sees it', (tester) async {
    await app(tester, {SaveStore.defaultKey: '{"nursery": {"critters": []}}'});
    expect(find.byType(IntroScreen), findsNothing);
    expect(find.byType(TerrariumScreen), findsOneWidget);
  });

  testWidgets('it plays through to its title, answering Piper', (tester) async {
    var done = false;
    await tester.pumpWidget(
      MaterialApp(home: IntroScreen(onDone: () => done = true)),
    );
    // Its images load off the test's fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    var answered = false, replied = false, titled = false;
    for (var i = 0; i < 1000 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final choice = find.text(OpeningLines.choices.last);
      if (choice.evaluate().isNotEmpty) {
        await tester.tap(choice);
        answered = true;
        continue;
      }
      final reply = find.textContaining(OpeningLines.replies.last);
      if (reply.evaluate().isNotEmpty) replied = true;
      if (find.text('Tap to start').evaluate().isNotEmpty) titled = true;
      if (i.isEven) await tester.tapAt(const Offset(200, 200));
    }
    expect(answered, isTrue);
    expect(replied, isTrue, reason: 'Piper answers what was picked');
    expect(titled, isTrue);
    expect(done, isTrue);
  });
}
