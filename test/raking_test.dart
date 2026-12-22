import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/debris_sprite.dart';
import 'package:little_critters/scene/layers/rope_basket.dart';
import 'package:little_critters/scene/pile_bundle.dart';
import 'package:little_critters/world/wallet.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/pile_glow.dart';
import 'package:little_critters/scene/rake_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/leaf_toss.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/rake.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Two pieces on r6c2's patch (on the front terrace, past the shooting line), and one further along its row.
  final plot = TerrariumMap.planter.bed.plot('r6c2');
  final row = plot.foot.dy;
  TerrariumGame jar({Wallet? wallet}) => TerrariumGame(
    content: testContent,
    now: FakeClock(planted).call,
    wallet: wallet,
    litter: LitterState(
      pieces: [
        (
          kind: 'leaf',
          at: ui.Offset(plot.foot.dx - 10, row),
          look: 0,
          flip: false,
        ),
        (
          kind: 'twig',
          at: ui.Offset(plot.foot.dx + 10, row),
          look: 1,
          flip: false,
        ),
        (
          kind: 'frond',
          at: ui.Offset(plot.foot.dx - 50, row),
          look: 0,
          flip: true,
        ),
      ],
      next: planted.add(const Duration(days: 1)),
    ),
    random: math.Random(2),
  );

  /// The pieces lying on [plot]'s patch.
  List<Object> onPlot(TerrariumGame game) => [
    for (final d in game.litter.pieces)
      if (plot.patch.contains(d.at)) d,
  ];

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

  /// Rakes the jar's litter left along its row into one pile.
  void pileUp(TerrariumGame game) {
    game.startRaking();
    drag(game, ui.Offset(plot.patch.right + 24, row), ui.Offset(80, row));
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
  }

  testWithGame<TerrariumGame>(
    'a drag along a row pulls the litter together into a glowing pile',
    jar,
    (game) async {
      await game.ready();
      var piled = 0;
      game.onPiled = () => piled++;
      game.update(0);
      expect(game.pileGlow.at, isNull);
      pileUp(game);
      expect(game.litter.pieces, hasLength(3), reason: 'nothing leaves');
      expect(game.litter.pile, hasLength(3));
      expect(game.pileGlow.at, isNotNull);
      expect(piled, 1);
      expect(game.debrisSprites, hasLength(3));
      // Plainly ready to fling: gold, bursting, every piece bouncing.
      expect(game.pileGlow.whole, isTrue);
      expect(game.pileGlow.reachNow, PileGlow.wholeReach);
      expect(game.debrisSprites.values.every((s) => s.ready), isTrue);
      final hops = <double>{};
      for (var i = 0; i < 90; i++) {
        game.update(1 / 60);
        hops.add(game.debrisSprites.values.first.at.dy);
      }
      expect(hops.length, greaterThan(1), reason: 'it bounces, itching to go');
    },
  );

  testWithGame<TerrariumGame>(
    'two pulled together start a glowing pile; the loose one glows to be '
    'brought, and pops as it joins',
    jar,
    (game) async {
      await game.ready();
      final grew = <int>[];
      game.onPileGrew = grew.add;
      game.update(0);
      expect(game.pileGlow.at, isNull);
      expect(game.debrisSprites.values.where((s) => s.beckoning), isEmpty);
      game.startRaking();
      drag(
        game,
        ui.Offset(plot.patch.right + 24, row),
        ui.Offset(plot.foot.dx - 30, row),
      );
      game.update(1 / 60);
      expect(game.gathering.members, hasLength(2));
      expect(grew, [2]);
      expect(game.pileGlow.at, isNotNull);
      expect(game.pileGlow.whole, isFalse);
      expect(game.pileGlow.reachNow, lessThan(PileGlow.wholeReach));
      expect(game.debrisSprites.values.where((s) => s.ready), isEmpty);
      final loose = game.debrisSprites.values.where((s) => s.beckoning);
      expect(loose.single.debris.kind, 'frond');
      pileUp(game);
      expect(grew.last, 3);
      expect(game.pileGlow.whole, isTrue);
      expect(game.debrisSprites.values.where((s) => s.beckoning), isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'scattered litter lies flat; raked together, it heaps up',
    jar,
    (game) async {
      await game.ready();
      game.update(0);
      expect(game.debrisSprites.values.map((s) => s.heaped), everyElement(0));
      pileUp(game);
      final sprites = [
        for (final id in game.heapOrder) game.debrisSprites[id]!,
      ];
      final top = sprites.last;
      expect(top.heaped, greaterThan(0), reason: 'it climbed onto the heap');
      expect(top.at.dy, lessThan(top.debris.at.dy), reason: 'drawn up');
      for (final under in sprites.take(sprites.length - 1)) {
        expect(top.priority, greaterThanOrEqualTo(under.priority));
      }
    },
  );

  for (final reduce in [false, true]) {
    testWithGame<TerrariumGame>(
      'a stroke into the glowing pile sweeps the whole of it off the jar'
      '${reduce ? ' (at once, with Reduce Motion)' : ''}',
      jar,
      (game) async {
        await game.ready();
        game.reduceMotion = reduce;
        var swept = 0;
        game.onPileSwept = () => swept++;
        pileUp(game);
        final mid = game.pileGlow.at!;
        drag(
          game,
          mid - const ui.Offset(0, 30 - Rake.lift),
          mid + const ui.Offset(0, 20),
          frames: 30,
        );
        expect(swept, 1);
        expect(game.mossTidied, isTrue, reason: "the egg's home is ready");
        expect(game.litter.pieces, isEmpty);
        expect(game.debrisSprites, isEmpty);
        expect(game.pileGlow.at, isNull);
        expect(game.gardenNow.litter.pieces, isEmpty);
        expect(game.raking, isTrue, reason: 'the screen puts it away');
        final flying = game.world.children.query<DebrisSprite>().where(
          (s) => s.launched,
        );
        if (reduce) {
          expect(flying, isEmpty);
          expect(game.pileGlow.bursting, isNull);
          return;
        }
        expect(flying, hasLength(3));
        expect(game.pileGlow.bursting, isNotNull);
        final one = flying.first;
        for (var i = 0; i < 30; i++) {
          game.update(1 / 60);
        }
        expect(one.at.dy, greaterThan(mid.dy + 40), reason: 'flung down');
        for (var i = 0; i < 60; i++) {
          game.update(1 / 60);
        }
        expect(
          game.world.children.query<DebrisSprite>().where((s) => s.launched),
          isEmpty,
          reason: 'off the jar in a second and a half',
        );
      },
    );
  }

  testWithGame<TerrariumGame>(
    'a pile flung up flies out the window and off into the view',
    jar,
    (game) async {
      await game.ready();
      pileUp(game);
      final mid = game.pileGlow.at!;
      drag(
        game,
        mid + const ui.Offset(8, 30 + Rake.lift),
        mid - const ui.Offset(-8, 20),
        frames: 30,
      );
      expect(game.litter.pieces, isEmpty);
      final flying = game.world.children
          .query<DebrisSprite>()
          .where((s) => s.launched)
          .toList();
      expect(flying, hasLength(3));
      final bundle = game.flungPile;
      expect(bundle, isNotNull, reason: 'flung at the window, it goes as one');
      final out = <DebrisSprite>{};
      for (var i = 0; i < 90; i++) {
        game.update(1 / 60);
        out.addAll(flying.where((s) => s.outside));
        for (final s in flying.where((s) => s.isMounted && !s.outside)) {
          expect(
            (s.at - bundle!.at).distance,
            lessThanOrEqualTo(PileBundle.spreadMost + 1),
            reason: 'its pieces ride together in one clump',
          );
        }
      }
      expect(out, hasLength(3), reason: 'every piece went out the window');
      for (final s in out) {
        expect(s.priority, Depth.outside, reason: 'behind the frame');
      }
      for (var i = 0; i < 180; i++) {
        game.update(1 / 60);
      }
      expect(
        game.world.children.query<DebrisSprite>().where((s) => s.launched),
        isEmpty,
        reason: 'gone into the distance',
      );
    },
  );

  testWithGame<TerrariumGame>(
    'a pile ready lowers the basket into the window',
    jar,
    (game) async {
      await game.ready();
      expect(game.basket.showing, isFalse);
      pileUp(game);
      expect(game.basket.phase, BasketPhase.lowering);
      final from = game.basket.mouth.dy;
      game.update(1 / 10);
      expect(
        game.basket.mouth.dy,
        greaterThan(from),
        reason: 'it is lowered in from above the window, on its rope',
      );
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      expect(game.basket.catching, isTrue);
      final opening = RopeBasket.opening;
      for (var i = 0; i < 600; i++) {
        game.update(1 / 60);
        expect(
          opening.deflate(20).contains(game.basket.mouth),
          isTrue,
          reason: 'its basket stays well in the view, where leaves can reach',
        );
      }
    },
  );

  testWithGame<TerrariumGame>(
    'a pile flung into the basket pays and hauls the basket up',
    () => jar(wallet: const Wallet(0)),
    (game) async {
      await game.ready();
      var hits = 0, pops = 0;
      game.onBasketHit = () => hits++;
      game.onBasketFirework = () => pops++;
      pileUp(game);
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      // Flung straight up as the basket swings over to the pile's side
      // of the window, where it's slowest.
      final mid = game.pileGlow.at!;
      for (var i = 0; i < 1200; i++) {
        if (game.basket.mouth.dx < RopeBasket.opening.center.dx - 70) {
          break;
        }
        game.update(1 / 60);
      }
      drag(
        game,
        mid + const ui.Offset(8, 30 + Rake.lift),
        mid - const ui.Offset(-8, 20),
        frames: 30,
      );
      expect(game.litter.pieces, isEmpty, reason: 'flung');
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      expect(hits, 1, reason: 'one hit for the pile');
      expect(game.basket.caught, 3, reason: 'the whole bundle dropped in');
      expect(game.basket.full, isTrue, reason: 'heaped with leaves');
      expect(game.basket.jiggling, isTrue, reason: "it bounces on its rope");
      expect(game.basket.fireworks, isTrue, reason: 'fireworks go up');
      expect(game.litter.tosses, 1, reason: 'its level is cleared');
      expect(game.gardenNow.litter.tosses, 1, reason: 'and saved');
      expect(game.wallet!.dew, Earning.raked.dew + Earning.basket.dew);
      for (var i = 0; i < 240; i++) {
        game.update(1 / 60);
      }
      expect(game.basket.poppedDown, isTrue, reason: 'down a size');
      expect(game.basket.width, LeafToss.widthAt(2));
      // It's gone, once hauled up, and comes back the next level's size.
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      expect(game.basket.showing, isFalse, reason: 'it was hauled up');
      game.basket.arrive(level: game.litter.tossLevel);
      expect(game.basket.level, 2);
      expect(game.basket.width, LeafToss.widthAt(2));
      expect(
        game.basket.reach,
        lessThan(LeafToss.reachAt(1)),
        reason: 'harder to hit',
      );
      expect(pops, greaterThanOrEqualTo(5), reason: 'each firework pops');
      expect(
        Earning.basket.dew,
        greaterThan(Earning.raked.dew * 3),
        reason: 'a bonus worth aiming for',
      );
    },
  );

  testWithGame<TerrariumGame>(
    'a fling that misses the basket hauls the basket away',
    jar,
    (game) async {
      await game.ready();
      var hits = 0;
      game.onBasketHit = () => hits++;
      pileUp(game);
      for (var i = 0; i < 120; i++) {
        game.update(1 / 60);
      }
      final mid = game.pileGlow.at!;
      drag(
        game,
        mid - const ui.Offset(30, 0),
        mid + const ui.Offset(60, 0),
        frames: 20,
      );
      expect(game.litter.pieces, isEmpty, reason: 'flung off sideways');
      for (var i = 0; i < 300; i++) {
        game.update(1 / 60);
      }
      expect(hits, 0);
      expect(game.litter.tosses, 0, reason: 'a miss clears nothing');
      expect(game.basket.showing, isFalse);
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
      final steps = drag(
        game,
        ui.Offset(plot.patch.right + 24, plot.foot.dy),
        ui.Offset(0, plot.foot.dy),
      );
      expect(steps.every((s) => s.swept.isEmpty), isTrue);
      expect(onPlot(game), hasLength(2));
    },
  );

  test('the rake\'s drawing has its tips at its head, half a plot wide, '
      'its handle past the finger', () {
    final px = RakeSprite.right;
    final xs = [for (final (x, _) in px.keys) x];
    final ys = [for (final (_, y) in px.keys) y];
    // Outlined all round: its middle tip is just inside its left edge and
    // its top tip just inside its top.
    expect(xs.reduce(math.min), -1);
    expect(px[(0, 0)], Palette.dirt6, reason: 'the middle tip');
    expect(px[(-1, 0)], Palette.bark2, reason: 'outlined');
    expect(xs.reduce(math.max), Rake.lift.toInt() + RakeSprite.past + 1);
    expect(ys.reduce(math.min), -Rake.reach.toInt() - 1);
    expect(ys.reduce(math.max), Rake.reach.toInt() + 1);
    // A tip for each furrow it combs, the outer ones curving back.
    for (final s in Rake.tines) {
      final back = RakeSprite.setback * (s / Rake.reach) * (s / Rake.reach);
      expect(px[(back.round(), s)], Palette.dirt6, reason: 'tip $s');
    }
    // Half a plot wide: two strokes clear one.
    expect(Rake.reach * 2 + 1, greaterThanOrEqualTo(MossBed.plotWidth / 2));
  });

  test('whichever of its eight ways it pulls, the rake\'s handle runs that '
      'way from its head, lit along its top, the moss showing between its '
      'tines', () {
    for (var d = 0; d < 8; d++) {
      final px = RakeSprite.drawing(d);
      expect(px[(0, 0)], Palette.dirt6, reason: 'its middle tip, $d');
      // Its cane, short of its end: lit on top, its shaded row below
      // (right of it, up or down), a node or the plain cane.
      final at = RakeSprite.at(d, Rake.lift + RakeSprite.past - 3.0, 0);
      expect(
        [Palette.dirt5, Palette.dirt2],
        contains(px[at]),
        reason: 'its cane, $d',
      );
      final below = d == Rake.down || d == Rake.up
          ? (at.$1 + 1, at.$2)
          : (at.$1, at.$2 + 1);
      expect(
        px[below],
        px[at] == Palette.dirt5 ? Palette.dirt2 : Palette.dirt0,
        reason: 'shaded below, $d',
      );
      // Under the finger it's cane (or the ferrule's end), not tines.
      final finger = RakeSprite.at(d, Rake.lift, 0);
      expect(
        [Palette.dirt5, Palette.dirt2, Palette.bark7, Palette.bark4],
        contains(px[finger]),
        reason: 'held, $d',
      );
      // Halfway out to the brace, the moss shows between the teeth.
      final gap = RakeSprite.at(d, RakeSprite.braceAt / 2, -5.0);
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

  testWithGame<TerrariumGame>(
    'a leaf lying right at a wall\'s foot is caught, the rake laid on it',
    () => TerrariumGame(
      content: testContent,
      now: FakeClock(planted).call,
      litter: LitterState(
        pieces: const [
          // Just under the upper wall's face (its foot is row 429).
          (kind: 'leaf', at: ui.Offset(192, 433), look: 0, flip: false),
          (kind: 'leaf', at: ui.Offset(120, 480), look: 0, flip: false),
          (kind: 'leaf', at: ui.Offset(260, 480), look: 0, flip: false),
        ],
        next: planted.add(const Duration(days: 1)),
      ),
      random: math.Random(2),
    ),
    (game) async {
      await game.ready();
      game.startRaking();
      drag(game, const ui.Offset(192, 433), const ui.Offset(192, 500));
      final leaf = game.litter.pieces.firstWhere((d) => d.id == 0);
      expect(leaf.at.dy, greaterThan(470));
    },
  );

  test('the shooting line runs between the front wall and the front plots', () {
    final map = TerrariumMap.planter;
    for (final o in map.occluders) {
      expect(Litter.frontLine, greaterThan(o.baseY), reason: o.id);
      for (final p in o.outline) {
        expect(Litter.frontLine, greaterThan(p.dy), reason: o.id);
      }
    }
    for (final p in map.plots.where((p) => p.terrace == 0)) {
      expect(Litter.frontLine, lessThan(p.patch.top), reason: p.id);
    }
  });

  // Flung straight up at a spread of moments from just past the shooting
  // line, the nearest the window a fling can come from: the first level's
  // basket is a good size, but it isn't hit every time.
  final lineHits = <bool>[];
  final front = ui.Offset(176, Litter.frontLine + 4);
  TerrariumGame frontJar() => TerrariumGame(
    content: testContent,
    now: FakeClock(planted).call,
    litter: LitterState(
      pieces: [
        (
          kind: 'leaf',
          at: front + const ui.Offset(-4, 2),
          look: 0,
          flip: false,
        ),
        (kind: 'twig', at: front + const ui.Offset(4, 4), look: 1, flip: false),
        (kind: 'frond', at: front, look: 0, flip: true),
      ],
      next: planted.add(const Duration(days: 1)),
    ),
    random: math.Random(2),
  );
  for (var wait = 0; wait < 600; wait += 50) {
    testWithGame<TerrariumGame>(
      'a fling from the shooting line $wait frames after the basket comes',
      frontJar,
      (game) async {
        await game.ready();
        var hit = false;
        game.onBasketHit = () => hit = true;
        game.startRaking();
        for (var i = 0; i < 120 + wait; i++) {
          game.update(1 / 60);
        }
        final mid = game.pileGlow.at!;
        drag(
          game,
          mid + const ui.Offset(8, 30 + Rake.lift),
          mid - const ui.Offset(-8, 20),
          frames: 30,
        );
        expect(game.litter.pieces, isEmpty, reason: 'flung');
        for (var i = 0; i < 200; i++) {
          game.update(1 / 60);
        }
        lineHits.add(hit);
      },
    );
  }
  test('flung at random from the shooting line, it takes some aim', () {
    expect(lineHits, hasLength(12));
    final hits = lineHits.where((h) => h).length;
    expect(hits, greaterThan(0), reason: 'a well-timed fling lands');
    expect(hits, lessThanOrEqualTo(7), reason: 'it takes some aim');
  });

  // A pile already gathered on the middle terrace, behind the line.
  final back = TerrariumMap.planter.bed.plot('r4c2').foot;
  TerrariumGame backJar() => TerrariumGame(
    content: testContent,
    now: FakeClock(planted).call,
    litter: LitterState(
      pieces: [
        (kind: 'leaf', at: back + const ui.Offset(-3, 0), look: 0, flip: false),
        (kind: 'twig', at: back + const ui.Offset(3, 0), look: 1, flip: false),
      ],
      next: planted.add(const Duration(days: 1)),
    ),
    random: math.Random(2),
  );

  testWithGame<TerrariumGame>(
    'a pile behind the shooting line is dragged, not flung, till it crosses',
    backJar,
    (game) async {
      await game.ready();
      game.startRaking();
      game.update(1 / 60);
      expect(game.litter.pile, isNotNull);
      expect(game.litter.ready, isNull, reason: 'behind the line');
      expect(game.shootingLine.showing, isTrue);
      expect(game.basket.showing, isFalse);
      expect(game.pileGlow.whole, isFalse);
      // Pulled down over the line: still on the moss, now ready.
      final steps = drag(
        game,
        back - const ui.Offset(0, 6),
        ui.Offset(back.dx, Litter.frontLine + 30),
      );
      expect(steps.any((s) => s.swept.isNotEmpty), isFalse);
      expect(game.litter.pieces, hasLength(2));
      expect(game.litter.ready, isNotNull, reason: 'pulled past the line');
      expect(game.shootingLine.showing, isFalse);
      expect(game.basket.phase, BasketPhase.lowering);
      expect(game.pileGlow.whole, isTrue);
      // The next stroke flings it.
      final mid = Litter.pileMiddle(game.litter.pieces);
      final fling = drag(
        game,
        mid + const ui.Offset(0, 6),
        mid - const ui.Offset(0, 80),
        frames: 20,
      );
      expect(fling.any((s) => s.swept.isNotEmpty), isTrue);
      expect(game.litter.pieces, isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'with Reduce Motion there is no line: a pile anywhere can be flung',
    backJar,
    (game) async {
      await game.ready();
      game.reduceMotion = true;
      game.startRaking();
      game.update(1 / 60);
      expect(game.litter.ready, isNotNull);
      expect(game.shootingLine.showing, isFalse);
    },
  );
}
