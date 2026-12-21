import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/terrain_picker.dart';
import 'package:little_critters/world/terrain.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';

void main() {
  testWidgets('shows every terrain, lights the pick, and picks on a tap', (
    tester,
  ) async {
    final kinds = testContent.terrains;
    TerrainKind? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TerrainPicker(
            kinds: kinds,
            picked: kinds[1],
            onPick: (k) => picked = k,
          ),
        ),
      ),
    );
    for (final name in ['Moss', 'Sand', 'Pebbles']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('Sand')),
      isSemantics(isSelected: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Moss')),
      isSemantics(isSelected: false),
    );
    await tester.tap(find.text('Pebbles'));
    expect(picked?.id, 'pebbles');
    // Tapping the one already picked does nothing.
    picked = null;
    await tester.tap(find.text('Sand'));
    expect(picked, isNull);
  });
}
