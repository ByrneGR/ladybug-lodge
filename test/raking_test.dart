import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/debris_sprite.dart';
import 'package:little_critters/scene/rake_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/rake.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;
import 'plants_test.dart' show bytesOf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Seeded, so the rake spills ([Rake.spillAfter]) the same each run.
  TerrariumGame jar() => TerrariumGame(
    content: testContent,
    now: FakeClock(planted).call,
    litterPlots: Litter.everyPlot(TerrariumMap.planter.bed),
    random: math.Random(2),
  );

  ui.Offset screen(TerrariumGame game, ui.Offset art) =>
      game.fit!.artOrigin + art * game.fit!.zoom;

  /// Drags the rake from [from] to [to] (art pixels) over [frames] frames.
  List<RakeStep> drag(
    TerrariumGame game,
    ui.Offset from,
    ui.Offset to, {
    int frames = 120,
  }) {
    game.rakeStart(screen(game, from));
    final steps = <RakeStep>[];
    for (var i = 1; i <= frames; i++) {
      game.update(1 / 60);
      steps.add(
        game.rakeMove(screen(game, ui.Offset.lerp(from, to, i / frames)!)),
      );
    }
    game.rakeEnd();
    return steps;
  }

  testWithGame<TerrariumGame>(
    'the rake is out only while there\'s something to rake',
    jar,
    (game) async {
      await game.ready();
      expect(game.anyToRake, isTrue);
      expect(game.startRaking(), isTrue);
      expect(game.raking, isTrue);
      game.stopRaking();
      expect(game.raking, isFalse);
    },
  );

  testWithGame<TerrariumGame>(
    'a drag along a plot pulls its litter off the side and clears it',
    jar,
    (game) async {
      await game.ready();
      final plot = game.map.bed.plot('r4c2');
      final row = plot.foot.dy;
      final before = game.debrisSprites.length;
      game.startRaking();
      final steps = drag(
        game,
        ui.Offset(plot.patch.right + 24, row),
        ui.Offset(-10, row),
      );
      expect(steps.expand((s) => s.cleared), contains(plot.id));
      expect(game.litter.on(plot), isEmpty);
      expect(game.coveredPlots, isNot(contains(plot.id)));
      expect(game.debrisSprites.length, lessThan(before));
      expect(
        game.debrisSprites.length,
        game.litter.pieces.length,
        reason: 'a sprite per piece left',
      );
    },
  );

  testWithGame<TerrariumGame>(
    'the rake is drawn only while the finger is down',
    jar,
    (game) async {
      await game.ready();
      game.update(0);
      expect(game.world.children.whereType<RakeSprite>(), hasLength(1));
      expect(game.rake.head, isNull);
      game.startRaking();
      game.rakeStart(screen(game, const ui.Offset(200, 500)));
      expect(game.rake.head, isNotNull);
      game.rakeEnd();
      expect(game.rake.head, isNull);
    },
  );

  testWithGame<TerrariumGame>(
    'a drag with the rake put away does nothing',
    jar,
    (game) async {
      await game.ready();
      final plot = game.map.bed.plot('r4c2');
      final steps = drag(
        game,
        ui.Offset(plot.patch.right + 24, plot.foot.dy),
        ui.Offset(0, plot.foot.dy),
      );
      expect(steps.every((s) => s.cleared.isEmpty && s.swept == 0), isTrue);
      expect(game.litter.on(plot), hasLength(Litter.perPlot));
    },
  );

  test('the rake\'s drawing has its tips at its head, half a plot wide, '
      'its handle past the finger', () {
    final px = RakeSprite.right;
    final xs = [for (final (x, _) in px.keys) x];
    final ys = [for (final (_, y) in px.keys) y];
    // Its tines are outlined only on their shaded side, so its middle tip
    // is its left edge and its top tip its top.
    expect(xs.reduce(math.min), 0);
    expect(px[(0, 0)], Palette.dirt3, reason: 'the middle tip');
    expect(xs.reduce(math.max), Rake.lift.toInt() + RakeSprite.past + 1);
    expect(ys.reduce(math.min), -Rake.reach.toInt());
    expect(ys.reduce(math.max), Rake.reach.toInt() + 1);
    // A tip for each furrow it combs, the outer ones curving back.
    for (final s in Rake.tines) {
      final back = RakeSprite.setback * (s / Rake.reach) * (s / Rake.reach);
      expect(px[(back.round(), s)], Palette.dirt3, reason: 'tip $s');
    }
    // Half a plot wide: two strokes clear one.
    expect(Rake.reach * 2 + 1, greaterThanOrEqualTo(MossBed.plotWidth / 2));
  });

  testWithGame<TerrariumGame>(
    'its furrows and the debris\'s shadows darken the moss, then fluff away',
    jar,
    (game) async {
      await game.ready();
      // The light holds still, so only the marks relight the art.
      game.reduceMotion = true;
      game.update(0);
      final plot = game.map.bed.plot('r4c2');
      final d = game.litter.on(plot).first;
      final under = await bytesOf(game.litArt.shadows);
      final aw = game.litArt.shadows.width;
      int at(ui.Offset p) => (p.dy.floor() * aw + p.dx.floor()) * 4;
      expect(
        under[at(d.at.translate(0, 1))],
        greaterThan(0),
        reason: 'a piece\'s shadow under it',
      );
      // Comb an empty stretch of moss.
      game.startRaking();
      const from = ui.Offset(250, 486), to = ui.Offset(150, 486);
      drag(game, from, to, frames: 60);
      expect(game.rake.furrows, isNotEmpty);
      game.relight(0);
      final combed = await bytesOf(game.litArt.shadows);
      final f = game.rake.furrows.last.head;
      expect(combed[at(f)], greaterThan(under[at(f)]), reason: 'a furrow');
      for (var i = 0; i < (Rake.furrowLife * 10).ceil() + 2; i++) {
        game.update(1 / 10);
      }
      expect(game.rake.furrows, isEmpty);
      final fluffed = await bytesOf(game.litArt.shadows);
      expect(fluffed[at(f)], under[at(f)]);
    },
  );

  testWithGame<TerrariumGame>(
    'a flick launches the heap skimming off the side',
    jar,
    (game) async {
      await game.ready();
      final plot = game.map.bed.plot('r4c2');
      final row = plot.foot.dy;
      game.startRaking();
      final from = ui.Offset(plot.patch.right + 24, row);
      final to = ui.Offset(plot.patch.left - 20, row);
      game.rakeStart(screen(game, from));
      // Quick: about 400 art pixels a second.
      for (var i = 1; i <= 10; i++) {
        game.update(1 / 60);
        game.rakeMove(screen(game, ui.Offset.lerp(from, to, i / 10)!));
      }
      expect(game.rake.held, isNotEmpty);
      final held = game.rake.held.toSet();
      final r = game.rakeEnd();
      expect(r.launched.map((l) => l.debris.id).toSet(), held);
      final flying = game.world.children.query<DebrisSprite>().where(
        (s) => s.launched,
      );
      expect(flying, hasLength(held.length));
      expect(game.debrisSprites.keys.toSet().intersection(held), isEmpty);
      final start = flying.first.at;
      for (var i = 0; i < 6; i++) {
        game.update(1 / 60);
      }
      final moved = flying.first.at - start;
      expect(moved.dx, lessThan(-40), reason: 'fast and away');
      expect(moved.dy.abs(), lessThan(moved.dx.abs() / 4), reason: 'flat');
      for (var i = 0; i < 40; i++) {
        game.update(1 / 60);
      }
      expect(
        game.world.children.query<DebrisSprite>().where((s) => s.launched),
        isEmpty,
        reason: 'off the screen in well under a second',
      );
    },
  );

  testWithGame<TerrariumGame>(
    'pulling, it kicks up moss and its heap drags behind, but not with '
    'Reduce Motion',
    jar,
    (game) async {
      await game.ready();
      final plot = game.map.bed.plot('r4c2');
      final row = plot.foot.dy;
      Future<(int, double)> pull() async {
        game.startRaking();
        final from = ui.Offset(plot.patch.right + 30, row);
        final to = ui.Offset(plot.patch.left - 20, row);
        game.rakeStart(screen(game, from));
        var flecks = 0;
        var lag = 0.0;
        for (var i = 1; i <= 40; i++) {
          game.update(1 / 60);
          game.rakeMove(screen(game, ui.Offset.lerp(from, to, i / 40)!));
          flecks = flecks > game.rakeFlecks.count
              ? flecks
              : game.rakeFlecks.count;
          if (game.pileLag > lag) lag = game.pileLag;
        }
        game.stopRaking();
        return (flecks, lag);
      }

      final (flecks, lag) = await pull();
      expect(flecks, greaterThan(0));
      expect(lag, greaterThan(1));
      expect(lag, lessThanOrEqualTo(TerrariumGame.pileLagMost));
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      expect(game.rakeFlecks.count, 0);
      expect(game.pileLag, lessThan(0.1));
      expect(
        game.debrisSprites.values.every((s) => s.shift == ui.Offset.zero),
        isTrue,
      );
      game.reduceMotion = true;
      // The next day, its litter is back.
      final t = game.gardenTime;
      await game.skipAhead(PlotClearing.nextDay(t).difference(t));
      game.update(0);
      final (calm, still) = await pull();
      expect(calm, 0);
      expect(still, 0);
    },
  );

  test('whichever of its eight ways it pulls, the rake\'s handle runs that '
      'way from its head, lit along its top, the moss showing between its '
      'tines', () {
    for (var d = 0; d < 8; d++) {
      final px = RakeSprite.drawing(d);
      expect(px[(0, 0)], Palette.dirt3, reason: 'its middle tip, $d');
      // Its handle, short of its rounded end: lit on top, its shaded row
      // below (right of it, up or down).
      final at = RakeSprite.at(d, Rake.lift + RakeSprite.past - 3.0, 0);
      expect(px[at], Palette.wood14, reason: 'its handle, $d');
      final below = d == Rake.down || d == Rake.up
          ? (at.$1 + 1, at.$2)
          : (at.$1, at.$2 + 1);
      expect(px[below], Palette.wood10, reason: 'shaded below, $d');
      // Under the finger it's handle (or the ferrule's end), not tines.
      final finger = RakeSprite.at(d, Rake.lift, 0);
      expect(
        [Palette.wood14, Palette.bark7, Palette.bark4],
        contains(px[finger]),
        reason: 'held, $d',
      );
      // Halfway out to the outer tines, the moss shows between them.
      final gap = RakeSprite.at(d, RakeSprite.neck / 3, -5.0);
      expect(px.containsKey(gap), isFalse, reason: 'between its tines, $d');
      expect(px.values.every(Palette.all.contains), isTrue);
    }
    // Straight up or down it's foreshortened: its handle ends nearer.
    final down = RakeSprite.drawing(Rake.down);
    final downEnd = down.keys.map((p) => p.$2).reduce(math.max);
    final rightEnd = RakeSprite.right.keys.map((p) => p.$1).reduce(math.max);
    expect(downEnd, lessThan(rightEnd));
  });

  test('turning round, the rake hops a little and lands', () {
    expect(RakeSprite.hopAt(-0.1), 0);
    expect(RakeSprite.hopAt(RakeSprite.hopTime / 2), RakeSprite.hopHeight);
    expect(RakeSprite.hopAt(RakeSprite.hopTime), 0);
  });
}
