import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/settings.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/garden_clock.dart';
import 'package:little_critters/world/wallet.dart';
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
    expect(SaveStore(prefs).read('settings')['showMap'], isTrue);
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

  testWidgets('the debug day button reopens the same jar on a later day', (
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
    final clock = SaveStore(prefs).read(GardenClock.section);
    final started = GardenClock.startedAt(clock);
    expect(started, isNotNull, reason: 'day 1 is kept');

    await tester.tap(find.bySemanticsLabel('Day 1: jump to a later day'));
    await tester.pump();
    // Not back, nor the day it is.
    await tester.enterText(find.byType(TextField), '1');
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('A day from 2 to 30'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '3');
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump();

    expect(find.bySemanticsLabel('Day 3: jump to a later day'), findsOneWidget);
    final after = SaveStore(prefs).read(GardenClock.section);
    expect(GardenClock.devSkip(after), const Duration(days: 2));
    expect(GardenClock.startedAt(after), started);
  });

  testWidgets('the play speed button steps the rate up a tap', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Play speed 1×'));
    await tester.pump();
    expect(find.bySemanticsLabel('Play speed 2×'), findsOneWidget);
    expect(SaveStore(prefs).read('settings')['playRate'], 2);
  });

  testWidgets('the tools are icons, named only in their tooltips', (
    tester,
  ) async {
    await _openJar(tester);
    final onBar = JarTool.values.where((t) => !t.shelved);
    for (final tool in onBar) {
      expect(find.byTooltip(tool.label), findsOneWidget);
      expect(find.text(tool.label), findsNothing, reason: 'no words');
    }
    // Feeding is shelved with nectar; misting isn't.
    expect(find.byTooltip('Mist'), findsOneWidget);
    expect(find.byTooltip('Feed'), findsNothing);
    expect(find.byType(PixelIcon), findsNWidgets(onBar.length));
  });

  testWidgets('a first jar\'s bar has Shop alone; the rest come later', (
    tester,
  ) async {
    await _openJar(tester, allTools: false);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Shop'), findsOneWidget);
    for (final tool in JarTool.values.skip(1)) {
      expect(find.byTooltip(tool.label), findsNothing, reason: tool.label);
    }
  });

  test('every tool in play has one slot, Plant first in the bottom row', () {
    final slots = [for (final row in JarTool.rows) ...row];
    expect(slots.toSet(), {...JarTool.values.where((t) => !t.shelved)});
    expect(slots.length, slots.toSet().length, reason: 'one slot each');
    for (final row in JarTool.rows) {
      expect(row.length, lessThanOrEqualTo(JarTool.rowMost));
    }
    expect(JarTool.rows.first.first, JarTool.shop);
  });

  testWidgets('a tool keeps its place on the bar as others come up', (
    tester,
  ) async {
    Future<Map<JarTool, Offset>> placesWith(List<JarTool> tools) async {
      await _openJar(tester, tools: tools);
      await tester.pump(const Duration(seconds: 1));
      return {
        for (final t in tools)
          if (find.byTooltip(t.label).evaluate().isNotEmpty)
            t: tester.getCenter(find.byTooltip(t.label)),
      };
    }

    final alone = await placesWith([JarTool.shop]);
    final some = await placesWith([JarTool.shop, JarTool.rake]);
    final all = await placesWith(JarTool.values);
    expect(alone[JarTool.shop], some[JarTool.shop]);
    expect(alone[JarTool.shop], all[JarTool.shop]);
    expect(some[JarTool.rake], all[JarTool.rake]);
    // The top row comes up over the bottom one, never beside it.
    expect(all[JarTool.mist]!.dy, lessThan(all[JarTool.shop]!.dy));
  });

  testWidgets('the bank shows the saved dewdrops, a first jar its starting '
      'ones', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel('${Wallet.startingDew} dewdrops. Open the shop'),
      findsOneWidget,
    );

    SharedPreferences.setMockInitialValues({
      'critters_v2': '{"wallet": {"dew": 42, "nectar": 7}}',
    });
    final saved = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [sharedPreferencesProvider.overrideWithValue(saved)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('42 dewdrops. Open the shop'), findsOneWidget);
  });

  testWidgets('the Shop button opens the seed tray, and it closes', (
    tester,
  ) async {
    await _openJar(tester);
    expect(find.text('Shop'), findsNothing);
    await tester.tap(find.byTooltip('Shop'));
    await tester.pump();
    expect(find.text('Shop'), findsOneWidget);
    expect(find.byTooltip('Water'), findsNothing, reason: 'under the tray');
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    expect(find.text('Shop'), findsNothing);
    expect(find.byTooltip('Shop'), findsOneWidget);
    expect(find.byTooltip('Water'), findsOneWidget, reason: 'beside Shop');
  });

  testWidgets('the shop opens on Plants, and Items is a tap away', (
    tester,
  ) async {
    await _openJar(tester);
    await tester.tap(find.byTooltip('Shop'));
    await tester.pump();
    expect(find.text('Plants'), findsOneWidget);
    expect(find.text('Items'), findsOneWidget);
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Plants')),
      isSemantics(isButton: true, isSelected: true),
    );
    await tester.tap(find.text('Items'));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Items')),
      isSemantics(isButton: true, isSelected: true),
    );
    // The ball, the first item, is there before the jar's content loads.
    expect(find.text('Ball'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the Paint button lights up with its hint, and a second tap '
      'puts it away', (tester) async {
    await _openJar(tester);
    _expectLit(tester, JarTool.paint, false);
    await tester.tap(find.byTooltip('Paint'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tap a plant to change its color'), findsOneWidget);
    _expectLit(tester, JarTool.paint, true);
    expect(find.byTooltip('Shop'), findsOneWidget, reason: 'the bar stays');
    await tester.tap(find.byTooltip('Paint'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tap a plant to change its color'), findsNothing);
    _expectLit(tester, JarTool.paint, false);
  });

  test('the paint hint shows until a plant is painted, then goes', () {
    expect(
      TerrariumScreen.paintingHint(painted: false),
      TerrariumScreen.paintHint,
    );
    expect(TerrariumScreen.paintingHint(painted: true), isNull);
  });

  testWidgets('a tap on the x of the tool that is out puts it away', (
    tester,
  ) async {
    await _openJar(tester);
    await tester.tap(find.byTooltip('Paint'));
    await tester.pump(const Duration(milliseconds: 300));
    _expectLit(tester, JarTool.paint, true);
    // Its middle, which is outside the round button.
    await tester.tapAt(tester.getCenter(find.byIcon(Icons.close)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tap a plant to change its color'), findsNothing);
    _expectLit(tester, JarTool.paint, false);
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('another tool swaps for the one that is out', (tester) async {
    await _openJar(tester);
    await tester.tap(find.byTooltip('Paint'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Shop'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tap a plant to change its color'), findsNothing);
    expect(find.text('Shop'), findsOneWidget);
  });

  testWidgets('a drag on the jar starts where the finger touched', (
    tester,
  ) async {
    await _openJar(tester);
    final jar = tester
        .widgetList<GestureDetector>(find.byType(GestureDetector))
        .where(
          (g) => g.behavior == HitTestBehavior.opaque && g.onTapUp != null,
        );
    expect(jar, isNotEmpty);
    expect(jar.first.dragStartBehavior, DragStartBehavior.down);
  });
}

/// Opens the app; [allTools] as a save from before the tool bar's tools
/// came up one by one (a first jar has Shop alone), or with just [tools]
/// come up.
Future<void> _openJar(
  WidgetTester tester, {
  bool allTools = true,
  List<JarTool>? tools,
}) async {
  final shown = tools ?? (allTools ? JarTool.values : null);
  SharedPreferences.setMockInitialValues({
    if (shown != null)
      'critters_v2': jsonEncode({
        'settings': {
          'toolsShown': [for (final t in shown) t.name],
        },
      }),
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const LittleCrittersApp(),
    ),
  );
  await tester.pump();
}

/// Checks whether [tool]'s button is lit, as screen readers hear it.
void _expectLit(WidgetTester tester, JarTool tool, bool lit) {
  final handle = tester.ensureSemantics();
  expect(
    tester.getSemantics(find.bySemanticsLabel(tool.label)),
    isSemantics(isButton: true, isSelected: lit),
  );
  handle.dispose();
}
