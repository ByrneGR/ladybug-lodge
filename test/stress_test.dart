import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/frame_stats.dart';
import 'package:little_critters/main.dart';
import 'package:little_critters/save/save_store.dart';
import 'package:little_critters/scene/stress.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content_helper.dart';

void main() {
  final mushroom = testContent.plant('mushroom');

  group('StressScene', () {
    test('fills the jar: n ladybugs and three mushrooms per four', () {
      final scene = StressScene.of(40);
      expect(scene.critters, hasLength(40));
      expect(scene.plants, hasLength(30));
    });

    test('every critter is on a node and every plant on its own plot', () {
      final scene = StressScene.of(20);
      for (final c in scene.critters) {
        expect(scene.map.node(c.node), isNotNull);
      }
      for (final p in scene.plants) {
        final at = scene.map.bed.footOf(p.plot);
        expect(at.dx, at.dx.roundToDouble(), reason: 'whole pixels');
        expect(at.dx, inInclusiveRange(0, TerrariumArt.size.width));
        expect(scene.map.bed.plot(p.plot).hill, isNull);
        expect(
          scene.map.bed.canPlace(mushroom, p.plot, const {}),
          isTrue,
          reason: 'room for a mushroom',
        );
      }
      final strips = {for (final p in scene.plants) p.plot};
      expect(strips, hasLength(scene.plants.length));
      // The jar's own plots and paths are kept.
      expect(scene.map.nodes, TerrariumMap.sunsetJar.nodes);
      expect(
        scene.map.plots.take(TerrariumMap.sunsetJar.plots.length),
        TerrariumMap.sunsetJar.plots,
      );
    });

    test('is the same every time for a seed', () {
      final a = StressScene.of(10), b = StressScene.of(10);
      expect(
        [for (final c in a.critters) c.node],
        [for (final c in b.critters) c.node],
      );
      expect(
        [for (final p in a.plants) a.map.bed.footOf(p.plot)],
        [for (final p in b.plants) b.map.bed.footOf(p.plot)],
      );
    });
  });

  group('FrameStats', () {
    test('summarizes frame rate, averages, worst and slow frames', () {
      // Four frames 1/60 s apart: 60 fps.
      final samples = <FrameSample>[
        (ui: 2, raster: 4, vsyncMicros: 0),
        (ui: 4, raster: 6, vsyncMicros: 16667),
        (ui: 3, raster: 10, vsyncMicros: 33333),
        (ui: 20, raster: 5, vsyncMicros: 50000),
      ];
      final s = FrameStats.of(samples);
      expect(s.frames, 4);
      expect(s.fps, closeTo(60, 0.01));
      expect(s.uiAvg, closeTo(7.25, 1e-9));
      expect(s.rasterAvg, closeTo(6.25, 1e-9));
      expect(s.uiP95, 20);
      expect(s.worst, 20);
      expect(s.over8, 2, reason: '10 ms raster and 20 ms ui miss 120 Hz');
      expect(s.over16, 1);
      expect(s.line('jar'), contains('60.0 fps'));
    });
  });

  testWithGame<TerrariumGame>(
    'a stress scene loads every plant and critter',
    () {
      final scene = StressScene.of(4);
      return TerrariumGame(
        map: scene.map,
        plants: scene.plants,
        critters: scene.critters,
      );
    },
    (game) async {
      await game.ready();
      expect(game.critterSprites, hasLength(4));
      expect(game.plantSprites, hasLength(3));
    },
  );

  testWidgets('the stress button steps through its levels', (tester) async {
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
    TerrariumGame game() => tester
        .widget<GameWidget<TerrariumGame>>(
          find.byType(GameWidget<TerrariumGame>),
        )
        .game!;
    final first = game();
    expect(find.byType(FrameStatsOverlay), findsNothing);

    // The jar as it is, now with frame stats.
    await tester.tap(find.bySemanticsLabel('Start stress test'));
    await tester.pump();
    expect(find.byType(FrameStatsOverlay), findsOneWidget);
    expect(game().critters, hasLength(1));
    expect(game(), isNot(same(first)));

    // Then the first level of ladybugs.
    await tester.tap(find.bySemanticsLabel('Stress test: 0 bugs'));
    await tester.pump();
    expect(game().critters, hasLength(StressScene.levels[1]));

    // Unmount so the game's timers stop.
    await tester.pumpWidget(const SizedBox());
  });
}
