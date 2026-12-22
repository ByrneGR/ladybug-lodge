import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/breeze.dart';
import 'package:little_critters/scene/grass.dart';
import 'package:little_critters/scene/layers/seed_fluff.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';

TerrariumGame _game() =>
    TerrariumGame(random: math.Random(4), plants: const [starterFern]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('grass', () {
    final tufts = Tuft.place(TerrariumMap.planter);

    test('grows along the walls, never on a plot', () {
      expect(tufts.length, inInclusiveRange(20, 220));
      for (final spot in TuftSpot.values) {
        expect(tufts.where((t) => t.spot == spot), isNotEmpty);
      }
      for (final t in tufts) {
        for (final plot in TerrariumMap.planter.plots) {
          final inPatch =
              (t.foot.dx - plot.foot.dx).abs() < 26 &&
              t.foot.dy > plot.foot.dy - 7 &&
              t.foot.dy < plot.foot.dy + 8;
          expect(inPatch, isFalse, reason: '${t.foot} on ${plot.id}');
        }
        expect(TerrariumArt.groundBand.contains(t.foot), isTrue);
        expect(t.foot.dx % 1, 0, reason: 'whole pixels');
      }
    });

    test('a wall\'s foot tufts stand in front of it, its top ones behind', () {
      for (final t in tufts) {
        final walls = TerrariumMap.planter.occluders.where(
          (o) => (t.foot.dx >= o.bounds.left && t.foot.dx <= o.bounds.right),
        );
        if (t.spot == TuftSpot.wallFoot) {
          expect(walls.any((o) => t.foot.dy > o.baseY), isTrue);
        } else if (t.spot == TuftSpot.wallTop) {
          expect(walls.any((o) => t.foot.dy < o.baseY), isTrue);
        }
      }
    });

    testWithGame<TerrariumGame>(
      'is still drawn after long frames (the device asleep and waking), so '
      'nothing in front of it goes missing',
      _game,
      (game) async {
        await game.ready();
        for (final gap in [5.0, 3.0, 16000.0]) {
          for (var i = 0; i < 60; i++) {
            game.update(gap);
          }
        }
        for (final tuft in game.grassTufts) {
          expect(tuft.bend.abs(), lessThan(20));
        }
        for (final plant in game.plantSprites) {
          expect(plant.lean.abs(), lessThan(20));
          expect(plant.aside.abs(), lessThan(40));
        }
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder));
        recorder.endRecording().dispose();
      },
    );

    testWithGame<TerrariumGame>(
      'sways in the breeze, harder in a gust',
      _game,
      (game) async {
        await game.ready();
        final tuft = game.grassTufts.first;
        final breeze = game.breeze;
        var calm = 0.0;
        for (var t = 0.0; t < 8; t += 1 / 30) {
          breeze.update(1 / 30);
          tuft.update(1 / 30);
          if (breeze.front == null) calm = math.max(calm, tuft.bend.abs());
        }
        expect(calm, greaterThan(0.3), reason: 'never quite still');
        breeze.gust();
        var most = 0.0;
        while (breeze.front != null) {
          breeze.update(1 / 30);
          tuft.update(1 / 30);
          most = math.max(most, tuft.bend);
        }
        expect(most, greaterThan(calm));
        expect(most, lessThan(GrassTuft.gustBend * 2));
      },
    );

    testWithGame<TerrariumGame>('parts for a bug walking through it', _game, (
      game,
    ) async {
      await game.ready();
      game.reduceMotion = true;
      final bug = game.critterSprites.first;
      final at = bug.at;
      final right = GrassTuft(
        Tuft(at + const Offset(4, 0), const [], TuftSpot.wallFoot),
      );
      final left = GrassTuft(
        Tuft(at - const Offset(4, 0), const [], TuftSpot.wallFoot),
      );
      final far = GrassTuft(
        Tuft(at + const Offset(40, 0), const [], TuftSpot.wallFoot),
      );
      await game.world.addAll([right, left, far]);
      await game.ready();
      expect(right.partingNow(), greaterThan(1));
      expect(left.partingNow(), lessThan(-1));
      expect(far.partingNow(), 0);
    });

    testWithGame<TerrariumGame>('holds still with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      game.reduceMotion = true;
      final calm = game.grassTufts.where((t) => t.partingNow() == 0).first;
      game.breeze.gust();
      for (var t = 0.0; t < 3; t += 1 / 30) {
        game.breeze.update(1 / 30);
        calm.update(1 / 30);
        expect(calm.bend, 0);
      }
    });

    test('blades are dark at their foot and light at their tip', () {
      const blade = GrassBlade(
        dx: 0,
        height: 6,
        splay: 0,
        flex: 1,
        phase: 0,
        tipStep: 3,
      );
      expect(GrassTuft.stepOf(blade, 0), 0);
      expect(GrassTuft.stepOf(blade, 5), 3);
      for (var k = 1; k < 6; k++) {
        expect(
          GrassTuft.stepOf(blade, k),
          greaterThanOrEqualTo(GrassTuft.stepOf(blade, k - 1)),
        );
      }
    });
  });

  group('plants', () {
    test('the breeze breathes between gusts, rolling across the planter', () {
      const p = Offset(176, 300);
      final values = [
        for (var t = 0.0; t < 20; t += 0.25) Breeze.breathAt(p, t),
      ];
      expect(values.reduce(math.max), greaterThan(Breeze.breathMost * 0.5));
      expect(values.reduce(math.min), lessThan(-Breeze.breathMost * 0.5));
      for (final v in values) {
        expect(v.abs(), lessThanOrEqualTo(Breeze.breathMost));
      }
      // Further along the gusts' way, it comes a little later.
      expect(
        Breeze.breathAt(p, 1),
        isNot(closeTo(Breeze.breathAt(const Offset(176, 500), 1), 0.01)),
      );
    });

    testWithGame<TerrariumGame>('sway a little between gusts', _game, (
      game,
    ) async {
      await game.ready();
      final plant = game.plantSprites.first;
      var most = 0.0;
      for (var t = 0.0; t < 8; t += 1 / 30) {
        game.breeze.update(1 / 30);
        plant.update(1 / 30);
        if (game.breeze.front == null) {
          most = math.max(most, plant.lean.abs());
        }
      }
      expect(most, greaterThan(0.25));
    });
  });

  group('seed fluff', () {
    testWithGame<TerrariumGame>(
      'drifts in at the window and down over the planter',
      _game,
      (game) async {
        await game.ready();
        final fluff = game.seedFluff;
        fluff.fluffs.clear();
        fluff.send();
        final f = fluff.fluffs.single;
        final start = f.position;
        expect(SeedFluff.enter.contains(start), isTrue);
        expect(fluff.opacityOf(f), 0, reason: 'fades in');
        for (var t = 0.0; t < 10; t += 1 / 30) {
          fluff.update(1 / 30);
        }
        expect(f.position.dy, greaterThan(start.dy + 30));
        expect(fluff.opacityOf(f), 1);
        for (var t = 0.0; t < 200 && fluff.fluffs.contains(f); t += 1 / 30) {
          fluff.update(1 / 30);
        }
        expect(fluff.fluffs, isNot(contains(f)), reason: 'gone once out');
      },
    );

    testWithGame<TerrariumGame>('none drift with Reduce Motion', _game, (
      game,
    ) async {
      await game.ready();
      game.reduceMotion = true;
      game.seedFluff
        ..send()
        ..update(1 / 30);
      expect(game.seedFluff.fluffs, isEmpty);
    });
  });
}
