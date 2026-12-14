import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/name_sheet.dart';
import 'package:little_critters/world/critter_names.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';

/// Naming a bug as it hatches: the names offered, and the sheet.
void main() {
  final ladybug = testContent.critter('ladybug');
  final now = DateTime.utc(2026, 12, 13, 9);

  test('the ladybug has plenty of names, none repeated', () {
    expect(ladybug.names.length, greaterThanOrEqualTo(20));
    final lower = {for (final n in ladybug.names) n.toLowerCase()};
    expect(lower.length, ladybug.names.length);
    for (final n in ladybug.names) {
      expect(Nursling.cleanName(n), n, reason: 'fits as it is: $n');
    }
  });

  test('a suggestion skips names taken and the one it replaces', () {
    final random = Random(1);
    final taken = ladybug.names.take(ladybug.names.length - 2).toList();
    for (var i = 0; i < 20; i++) {
      final name = suggestName(ladybug, taken: taken, random: random);
      expect(taken, isNot(contains(name)));
      final other = suggestName(ladybug, except: name, random: random);
      expect(other, isNot(name));
    }
    // With every name taken it still offers one.
    expect(ladybug.names, contains(suggestName(ladybug, taken: ladybug.names)));
  });

  test('a name is trimmed, kept short and saved', () {
    expect(Nursling.cleanName('   '), isNull);
    expect(Nursling.cleanName(' Dot  Dot '), 'Dot Dot');
    expect(Nursling.cleanName('x' * 40)!.length, Nursling.nameMost);
    final n = Nursling('ladybug', checkedAt: now).named('Freckles');
    expect(n.named('  ').name, 'Freckles', reason: 'blank keeps it');
    expect(n.hatched(now).name, 'Freckles');
    final back = Nursery.fromJson(Nursery([n]).toJson())!.critters.single;
    expect(back.name, 'Freckles');
    expect(back.checked(now).fed(now).name, 'Freckles');
    // One it can't read is none.
    final odd = Nursery.fromJson({
      'critters': [
        {'kind': 'ladybug', 'checkedAt': '2026-12-01T09:00:00Z', 'name': 7},
      ],
    })!;
    expect(odd.critters.single.name, isNull);
  });

  testWidgets('the sheet offers a name, another, or the player\'s own', (
    tester,
  ) async {
    final named = <String>[];
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: NameSheet(
              kindName: 'Ladybug',
              initial: 'Dotty',
              another: (current) => current == 'Dotty' ? 'Polka' : 'Dotty',
              onName: named.add,
              onClose: () => closed = true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Your ladybug hatched!'), findsOneWidget);
    expect(find.text('Dotty'), findsOneWidget);
    await tester.tap(find.byTooltip('Another name'));
    await tester.pump();
    expect(find.text('Polka'), findsOneWidget);
    await tester.tap(find.text(NameSheet.keep));
    expect(named, ['Polka']);

    await tester.tap(find.byTooltip('Clear name'));
    await tester.pump();
    await tester.tap(find.text(NameSheet.keep));
    expect(named, ['Polka'], reason: 'a blank name can\'t be kept');
    await tester.enterText(find.byType(TextField), 'Sir Wiggles');
    await tester.pump();
    await tester.tap(find.text(NameSheet.keep));
    expect(named, ['Polka', 'Sir Wiggles']);

    await tester.tap(find.byTooltip('Close'));
    expect(closed, isTrue);
  });
}
