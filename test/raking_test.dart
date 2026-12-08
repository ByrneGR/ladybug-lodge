import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/debris_sprite.dart';
import 'package:little_critters/scene/rake_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/rake.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;
import 'plants_test.dart' show bytesOf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TerrariumGame jar() =>
      TerrariumGame(content: testContent, now: FakeClock(planted).call);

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
        ui.Offset(0, row),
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

  test('the rake\'s drawing has its tips at its head, its handle past the '
      'finger', () {
    final xs = [for (final (x, _) in RakeSprite.right.keys) x];
    final ys = [for (final (_, y) in RakeSprite.right.keys) y];
    expect(xs.reduce((a, b) => a < b ? a : b), -1, reason: 'outline');
    expect(
      xs.reduce((a, b) => a > b ? a : b),
      RakeSprite.neck + Rake.lift.toInt() + RakeSprite.past + 1,
    );
    expect(ys.reduce((a, b) => a < b ? a : b), -Rake.reach.toInt() - 1);
    expect(ys.reduce((a, b) => a > b ? a : b), Rake.reach.toInt() + 1);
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
      const from = ui.Offset(250, 660), to = ui.Offset(150, 660);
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
    'a hard flick launches the heap off the side in an arc',
    jar,
    (game) async {
      await game.ready();
      final plot = game.map.bed.plot('r4c2');
      final row = plot.foot.dy;
      game.startRaking();
      final from = ui.Offset(plot.patch.right + 24, row);
      final to = ui.Offset(plot.patch.left + 4, row);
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
      expect(flying.first.at.dy, lessThan(start.dy), reason: 'up first');
      expect(flying.first.at.dx, lessThan(start.dx), reason: 'and away');
      for (var i = 0; i < 90; i++) {
        game.update(1 / 60);
      }
      expect(
        game.world.children.query<DebrisSprite>().where((s) => s.launched),
        isEmpty,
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
        final to = ui.Offset(plot.patch.left + 10, row);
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
      game.litter.update(1000, game.takenPlots);
      game.update(0);
      final (calm, still) = await pull();
      expect(calm, 0);
      expect(still, 0);
    },
  );

  test('whichever of its eight ways it pulls, the rake\'s handle runs that '
      'way from its head, lit along its top', () {
    final end = RakeSprite.neck + Rake.lift + RakeSprite.past;
    for (var d = 0; d < 8; d++) {
      final px = RakeSprite.drawing(d);
      expect(px[(0, 0)], isNot(Palette.wood0), reason: 'its head, $d');
      final way = Rake.wayOf(d) * end;
      final tip = (way.dx.round(), way.dy.round());
      expect(px[tip], Palette.wood9, reason: 'its handle\'s end, $d');
      // Lit on top: its shaded row is below (right of it, up or down).
      final below = d == Rake.down || d == Rake.up
          ? (tip.$1 + 1, tip.$2)
          : (tip.$1, tip.$2 + 1);
      expect(px[below], Palette.wood6, reason: 'shaded below, $d');
      // Every pixel is on the palette and its outline closes it in.
      expect(px.values.every(Palette.all.contains), isTrue);
    }
    // Pulling left is pulling right mirrored.
    final right = RakeSprite.drawing(Rake.right);
    final left = RakeSprite.drawing(Rake.left);
    expect({for (final (x, y) in right.keys) (-x, y)}, left.keys.toSet());
  });

  test('turning round, the rake hops a little and lands', () {
    expect(RakeSprite.hopAt(-0.1), 0);
    expect(RakeSprite.hopAt(RakeSprite.hopTime / 2), RakeSprite.hopHeight);
    expect(RakeSprite.hopAt(RakeSprite.hopTime), 0);
  });
}
