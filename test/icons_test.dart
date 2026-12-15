import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the watering can is its size, every pixel on the palette', () async {
    await _onPalette(PixelIcon.wateringCan);
  });

  test('the tools share one canvas, every pixel on the palette', () async {
    for (final tool in JarTool.values) {
      expect((tool.icon.width, tool.icon.height), (20, 20));
      await _onPalette(tool.icon, solidShare: 0.15);
    }
  });

  test('a pixel icon scales by whole physical pixels, at least one', () {
    const icon = PixelIcon(PixelIcon.wateringCan, height: 22);
    expect(icon.scaleAt(3), 2, reason: '66 physical rows fit two of 31');
    expect(icon.scaleAt(2), 1);
    expect(icon.scaleAt(1), 1, reason: 'never smaller than the art');
    expect(icon.scaleAt(6), 4);
    const tool = PixelIcon(PixelIcon.waterTool, height: 40);
    expect(tool.scaleAt(3), 6, reason: '120 physical rows fit six of 20');
  });

  testWidgets('the Water button is dimmed and says so when nothing needs '
      'water', (tester) async {
    // A save whose bar has every tool up (a first jar's has Plant alone).
    SharedPreferences.setMockInitialValues({
      'critters_v2': jsonEncode({
        'settings': {
          'toolsShown': [for (final t in JarTool.values) t.name],
        },
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const LittleCrittersApp(),
      ),
    );
    await tester.pump();
    // The jar doesn't load in a widget test, so there's nothing to water
    // (watering_test.dart waters in a loaded jar).
    double opacityOf(String tool) => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byTooltip(tool),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;
    expect(opacityOf('Water'), lessThan(1));
    expect(opacityOf('Paint'), 1, reason: 'always something to paint');
    await tester.tap(find.byTooltip('Water'));
    await tester.pump();
    expect(find.text('Nothing needs water right now'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Nothing needs water right now'), findsNothing);
  });
}

/// Checks [icon] is its size, alpha on or off, every pixel on the palette,
/// and at least [solidShare] of it painted.
Future<void> _onPalette(PixelIconArt icon, {double solidShare = 0.5}) async {
  final image = await _decode(icon.asset);
  expect((image.width, image.height), (icon.width, icon.height));
  final px = (await image.toByteData())!.buffer.asUint8List();
  final palette = {for (final c in Palette.all) c.toARGB32() & 0xFFFFFF};
  var solid = 0;
  for (var i = 0; i < px.length; i += 4) {
    final a = px[i + 3];
    expect(a == 0 || a == 255, isTrue, reason: 'alpha is on or off');
    if (a == 0) continue;
    solid++;
    final rgb = px[i] << 16 | px[i + 1] << 8 | px[i + 2];
    expect(palette, contains(rgb), reason: '${icon.asset} pixel ${i ~/ 4}');
  }
  expect(solid, greaterThan(icon.width * icon.height * solidShare));
}

/// Decodes the image at [asset].
Future<ui.Image> _decode(String asset) async {
  final codec = await ui.instantiateImageCodec(File(asset).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}
