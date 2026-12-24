import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/level_badge.dart';
import 'package:little_critters/scene/planting_guide.dart';
import 'package:little_critters/scene/terrace_opening.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terraces.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

/// The terraces opening as the caretaker levels up
/// (`docs/terrace-unlock-plan.md`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bed = TerrariumMap.planter.bed;
  final fern = testContent.plant('fern');

  /// A plot on the middle terrace, closed at level 1.
  const middle = 'r4c2';

  test('each plot is on its row\'s terrace, the front the biggest', () {
    for (final p in bed.plots) {
      final row = int.parse(p.id.substring(1, p.id.indexOf('c')));
      expect(p.terrace, row <= 2 ? 2 : (row <= 4 ? 1 : 0), reason: p.id);
    }
    int count(int t) => bed.plots.where((p) => p.terrace == t).length;
    expect([count(0), count(1), count(2)], [14, 6, 5]);
  });

  test('they open front first, as the level goes up', () {
    expect(Terraces.openAt(1), 1);
    expect(Terraces.openAt(2), 1);
    expect(Terraces.openAt(3), 2);
    expect(Terraces.openAt(4), 3);
    expect(Terraces.nextAfter(2), 1);
    expect(Terraces.nextAfter(4), isNull);
  });

  test('a closed terrace says when it opens; loading ignores it', () {
    expect(bed.whyNot(fern, middle, {}, open: 1), Terraces.lockedNote(1));
    expect(bed.whyNot(fern, middle, {}, open: 2), isNull);
    expect(bed.whyNot(fern, middle, {}), isNull, reason: 'a save settling');
    expect(
      bed.openSpots(fern, {}, open: 1).map((id) => bed.plot(id).terrace),
      everyElement(0),
    );
    expect(bed.freePlots({}, open: 1), 14);
  });

  test('all a jar can hold now fits on the front terrace', () {
    // So a new player never hits the lock yet (the plan's pacing note):
    // the most of each kind sold, and one of each thing.
    final front = bed.plots.where((p) => p.terrace == 0).toList();
    final sold = [
      for (final k in testContent.plants)
        if (k.price != null) k,
    ];
    final most =
        sold.length * TerrariumGame.mostOfAKind + testContent.things.length;
    expect(most, lessThanOrEqualTo(front.length));
    for (final k in [...sold, ...testContent.things]) {
      expect(
        front.where((p) => k.height <= p.maxHeight),
        isNotEmpty,
        reason: k.id,
      );
    }
  });

  test('no plant on a terrace hides one on the terrace behind it', () {
    // So opening a terrace never undoes what was planted in front of it.
    final kinds = testContent.plants;
    for (final ahead in bed.plots) {
      for (final behind in bed.plots) {
        if (behind.terrace != ahead.terrace + 1) continue;
        for (final front in kinds) {
          for (final back in kinds) {
            expect(
              MossBed.hiddenShare(front, ahead, back, behind),
              lessThanOrEqualTo(MossBed.maxHidden),
              reason: '${front.id} on ${ahead.id}, ${back.id} on ${behind.id}',
            );
          }
        }
      }
    }
  });

  TerrariumGame jar() => TerrariumGame(
    content: testContent,
    plants: const [Plant('fern', plot: 'r6c2')],
    now: FakeClock(planted).call,
    withLitter: false,
  )..openTerraces = 1;

  testWithGame<TerrariumGame>(
    'planting and moving keep to the open terraces',
    jar,
    (game) async {
      await game.ready();
      game.startPlanting('fittonia');
      await game.ready();
      final guide = game.world.children.whereType<PlantingGuide>().single;
      expect(guide.looks[middle], PlotLook.locked);
      expect(guide.looks['r8c1'], PlotLook.open);
      final tap = await game.plantingTapAt(bed.footOf(middle));
      expect(tap.why, Terraces.lockedNote(1));
      final fittonia = game.content.plant('fittonia');
      expect(
        await game.plantOn(fittonia, middle, sow: true),
        Terraces.lockedNote(1),
      );
      expect(game.openSpotsFor(fittonia), isNot(contains(middle)));
      final held = game.plantSprites.single;
      expect(game.whyNotMoveTo(held, middle), Terraces.lockedNote(1));
      // Opened, it's room like any other.
      game.openTerraces = 2;
      expect(game.whyNotMoveTo(held, middle), isNull);
      expect(game.openSpotsFor(fittonia), contains(middle));
    },
  );

  testWithGame<TerrariumGame>(
    'a plant already on a closed terrace stays there',
    () => TerrariumGame(
      content: testContent,
      plants: const [Plant('fern', plot: middle)],
      now: FakeClock(planted).call,
      withLitter: false,
    )..openTerraces = 1,
    (game) async {
      await game.ready();
      expect(game.plantSprites.single.plant.plot, middle);
    },
  );

  testWithGame<TerrariumGame>(
    'with no room open, the shop says a level brings more',
    jar,
    (game) async {
      await game.ready();
      game.openTerraces = 0;
      expect(game.moreRoomLater(fern), Terraces.moreRoomAt(0));
      game.openTerraces = 1;
      expect(game.moreRoomLater(fern), isNull, reason: 'there is room now');
    },
  );

  testWithGame<TerrariumGame>(
    'a terrace opening lights its plots left to right, then goes',
    jar,
    (game) async {
      await game.ready();
      game.openTerrace(1);
      await game.ready();
      final opening = game.world.children.whereType<TerraceOpening>().single;
      expect(opening.plots.map((p) => p.terrace), everyElement(1));
      final xs = [for (final p in opening.plots) p.foot.dx];
      expect(xs, [...xs]..sort());
      expect(opening.shareOf(0), isNotNull);
      expect(opening.shareOf(opening.plots.length - 1), isNull);
      game.update(opening.length + 0.1);
      await game.ready();
      expect(game.world.children.whereType<TerraceOpening>(), isEmpty);
    },
  );

  testWidgets('the level card says what the next level opens', (tester) async {
    Future<void> card(int exp) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LevelCard(exp: exp)),
        ),
      );
    }

    await card(50); // level 2
    expect(find.text(Terraces.comingNote(1)), findsOneWidget);
    await card(200); // level 4: all open
    expect(find.textContaining('terrace'), findsNothing);
  });

  testWidgets('the level up card says what the level brought and what the '
      'next will, and closes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => LevelUpCard.show(
                context,
                level: 3,
                gains: [LevelGain.terrace(1, plots: 6)],
              ),
              child: const Text('up'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('up'));
    await tester.pumpAndSettle();
    expect(find.text('Caretaker level 3'), findsOneWidget);
    expect(find.text('The middle terrace'), findsOneWidget);
    expect(find.text('6 more spots to plant'), findsOneWidget);
    expect(find.text('Next: ${Terraces.comingNote(2)}'), findsOneWidget);
    await tester.tap(find.text(LevelCard.gotIt));
    await tester.pumpAndSettle();
    expect(find.byType(LevelUpCard), findsNothing);
  });

  testWidgets('the last terrace\'s level up card promises nothing more', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LevelUpCard(level: 4, gains: [LevelGain.terrace(2, plots: 5)]),
        ),
      ),
    );
    expect(find.text('The back terrace'), findsOneWidget);
    expect(find.textContaining('Next:'), findsNothing);
  });

  test('every node is on the terrace of the plots it walks among', () {
    final map = TerrariumMap.planter;
    int at(String id) => map.terraceOf(map.node(id).at);
    expect([at('lowLane'), at('front'), at('lowerStairsFoot')], [0, 0, 0]);
    expect([at('middle'), at('lowerStairsTop')], [1, 1]);
    expect([at('back'), at('upperStairsTop')], [2, 2]);
    expect(at(TerrariumGame.firstNode), 0);
  });

  testWithGame<TerrariumGame>(
    'eggs are only set on the open terraces',
    () => TerrariumGame(
      content: testContent,
      plants: const [],
      nursery: Nursery([
        for (var i = 0; i < 3; i++)
          Nursling('ladybug', checkedAt: planted, arrivedAt: planted),
      ]),
      now: FakeClock(planted).call,
      withLitter: false,
    )..openTerraces = 1,
    (game) async {
      await game.ready();
      final map = game.map;
      expect(
        game.critters.map((c) => map.terraceOf(map.node(c.node).at)),
        everyElement(0),
      );
      expect(game.critters.map((c) => c.node).toSet(), hasLength(3));
      expect(game.critters.first.node, TerrariumGame.firstNode);
      await game.buyEgg(game.content.critter('ladybug'));
      final bought = game.critters.last;
      expect(map.terraceOf(map.node(bought.node).at), 0);
    },
  );
}
