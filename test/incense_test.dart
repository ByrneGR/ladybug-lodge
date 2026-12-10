import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/incense.dart';
import 'package:little_critters/scene/terrarium_game.dart';

TerrariumGame _game() => TerrariumGame(random: math.Random(4));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the burner is drawn whole: every row as wide, one tip', () {
    final w = incenseRows.first.length;
    for (final row in incenseRows) {
      expect(row.length, w, reason: row);
    }
    expect(incenseRows.where((r) => r.contains('*')), hasLength(1));
  });

  test('it stands in the room, beside the planter, on the tatami', () {
    final left = Incense.foot.dx - incenseRows.first.length ~/ 2;
    final right = left + incenseRows.first.length;
    // Clear of the planter's left wall, whose outside is at about x 14.
    expect(right, lessThanOrEqualTo(12));
    expect(TerrariumArt.roomRect.contains(Incense.foot), isTrue);
    expect(TerrariumArt.roomRect.contains(Incense.ember), isTrue);
  });

  test('the smoke rises, then levels off and drifts sideways', () {
    SmokeBit at(double age) =>
        SmokeBit(born: 0, spread: Offset.zero, life: Incense.life)..age = age;
    final tip = Incense.ember;
    final early = Incense.positionOf(at(1));
    expect(tip.dy - early.dy, greaterThan(5), reason: 'it rises off the tip');
    expect((early.dx - tip.dx).abs(), lessThan(2), reason: 'a straight thread');

    // Rising slows: the last stretch climbs far less than the first.
    final firstRise = Incense.riseAt(8) - Incense.riseAt(0);
    final lastRise = Incense.riseAt(34) - Incense.riseAt(26);
    expect(lastRise, lessThan(firstRise / 4));
    // While it drifts across far more than it climbs at the end.
    final lastAcross = Incense.acrossAt(34) - Incense.acrossAt(26);
    expect(lastAcross, greaterThan(lastRise * 4));
    expect(Incense.acrossAt(34), greaterThan(200), reason: 'across the room');

    // It stays where it's drawn.
    for (var a = 0.0; a < Incense.life + Incense.lifeJitter; a += 0.5) {
      final p = Incense.positionOf(at(a));
      expect(Incense.area.inflate(-1).contains(p), isTrue, reason: '$a: $p');
    }
  });

  testWithGame<TerrariumGame>(
    'smokes steadily, in the room behind the planter',
    _game,
    (game) async {
      await game.ready();
      final incense = game.incense;
      expect(incense.priority, Depth.incense);
      expect(Depth.incense, greaterThan(Depth.birds));
      expect(Depth.incense, lessThan(Depth.ground));
      for (var t = 0.0; t < 30; t += 1 / 30) {
        incense.update(1 / 30);
      }
      expect(incense.bits.length, greaterThan(400));
      final shows = incense.pixels();
      final lit = shows.where((s) => s > 0.01).length;
      expect(lit, greaterThan(300), reason: 'a plume, not a thread');
      expect(shows.every((s) => s <= Incense.thick + 1e-6), isTrue);
      // The shoji's paper is light behind it; the window's sky isn't.
      expect(incense.lightBehind(-20, 60), isTrue);
      expect(incense.lightBehind(60, 40), isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'an update never works out where the smoke is',
    _game,
    (game) async {
      await game.ready();
      final incense = game.incense;
      for (var t = 0.0; t < 10; t += 0.1) {
        incense.update(0.1);
      }
      expect(incense.bits.every((b) => b.age == 0), isTrue);
      incense.settle();
      expect(incense.bits.first.age, closeTo(10, 0.2));
    },
  );

  testWithGame<TerrariumGame>('no smoke with Reduce Motion', _game, (
    game,
  ) async {
    await game.ready();
    final incense = game.incense;
    for (var t = 0.0; t < 5; t += 0.1) {
      incense.update(0.1);
    }
    expect(incense.bits, isNotEmpty);
    game.reduceMotion = true;
    incense.update(0.1);
    expect(incense.bits, isEmpty);
  });
}
