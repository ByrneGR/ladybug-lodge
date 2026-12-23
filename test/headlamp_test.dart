import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/headlamp_light.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';
import 'package:little_critters/world/headlamp.dart';
import 'package:little_critters/world/headlamp_spots.dart';
import 'package:little_critters/world/nursery.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

const _midday = 0;
const _night = 3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => WindowDays.enabled = true);
  tearDown(() => WindowDays.enabled = false);

  late FakeClock clock;

  /// A jar opened on [day], a minute in.
  TerrariumGame jar(int day) {
    final start = DateTime.utc(2026, 12, 1, 9);
    clock = FakeClock(start.add(const Duration(minutes: 1)));
    return TerrariumGame(
      content: testContent,
      plants: const [],
      nursery: Nursery([
        Nursling('ladybug', stage: 1, checkedAt: start, arrivedAt: start),
      ]),
      now: clock.call,
      dayRun: DayRun(first: day, from: start),
      random: math.Random(3),
    );
  }

  Future<void> place(TerrariumGame game, String id) async {
    final kind = testContent.thing(id)!;
    expect(await game.placeOn(kind, game.openSpotsFor(kind).first), isNull);
    game.update(0);
  }

  test('every frame of each ant knows where its headlamp is', () {
    for (final id in TerrariumGame.builderIds) {
      final ant = testContent.visitor(id)!;
      expect(headlampSpots[id]!.keys, ant.frames, reason: id);
    }
    final randy = testContent.visitor('ant_randy')!;
    expect(randy.headlampIn('rest')!.way, HeadlampWay.side);
    expect(randy.headlampIn('climb1')!.way, HeadlampWay.back);
    expect(randy.headlampIn('carry1')!.way, HeadlampWay.front);
    // Wearing one, it's drawn on the sheet's last rows: right, left, then
    // right and left again with it on, each as many rows as its frames need.
    final rows = (randy.frames.length / randy.columns).ceil();
    expect(
      randy.cellOf('rest', left: true, headlamp: true),
      randy.columns * rows * 3,
    );
  });

  testWithGame<TerrariumGame>(
    'at night the builders come with their headlamps on, till day',
    () => jar(_night),
    (game) async {
      await game.ready();
      await place(game, 'trampoline');
      expect(game.carpenterAnts, hasLength(2));
      for (final ant in game.carpenterAnts) {
        expect(ant.headlamp, isTrue);
        expect(
          ant.slot.cell,
          ant.kind.cellOf(ant.frame, left: ant.left, headlamp: true),
        );
        expect(ant.light!.strength, Lighting.night.headlampStrength);
      }
      // At work, the light falls ahead of each, the way it faces.
      for (var t = 0.0; t < 40; t += 1 / 30) {
        game.update(1 / 30);
        for (final ant in game.carpenterAnts) {
          final light = ant.light!;
          if (light.lens!.way != HeadlampWay.side) continue;
          final dx = light.poolAt!.dx - ant.physicalAt.dx;
          expect(dx, ant.left ? isNegative : isPositive);
        }
      }
      // Day comes: they keep them on their hats, switched off.
      final ant = game.carpenterAnts.first;
      clock.time = clock.time.add(WindowDays.every);
      game.update(1 / 30);
      expect(game.lighting.dark, isFalse);
      expect(ant.headlamp, isTrue);
      expect(ant.light!.strength, 0);
    },
  );

  testWithGame<TerrariumGame>(
    'the movers wear them at night too, and the light goes with them',
    () => jar(_night),
    (game) async {
      await game.ready();
      await place(game, 'boombox');
      expect(game.movers, hasLength(2));
      expect(game.movers.every((a) => a.headlamp), isTrue);
      expect(game.world.children.whereType<HeadlampLight>(), hasLength(2));
      for (var t = 0.0; t < 120 && game.moveIns.isNotEmpty; t += 1 / 30) {
        game.update(1 / 30);
      }
      game.update(0);
      expect(game.world.children.whereType<HeadlampLight>(), isEmpty);
    },
  );

  testWithGame<TerrariumGame>('by day they come without', () => jar(_midday), (
    game,
  ) async {
    await game.ready();
    await place(game, 'trampoline');
    expect(game.carpenterAnts.every((a) => !a.headlamp), isTrue);
    expect(game.world.children.whereType<HeadlampLight>(), isEmpty);
  });
}
