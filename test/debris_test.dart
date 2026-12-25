import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/scene/debris_sprite.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A few pieces lying on the open moss, the next drift a day off.
  final lying = LitterState(
    pieces: const [
      (kind: 'leaf', at: ui.Offset(80, 420), look: 0, flip: false),
      (kind: 'twig', at: ui.Offset(200, 470), look: 1, flip: true),
      (kind: 'frond', at: ui.Offset(260, 380), look: 0, flip: false),
    ],
    next: planted.add(const Duration(days: 1)),
  );

  TerrariumGame jar({bool withLitter = true, LitterState? litter}) =>
      TerrariumGame(
        content: testContent,
        now: FakeClock(planted).call,
        litter: litter ?? lying,
        withLitter: withLitter,
        random: math.Random(3),
      );

  group('the kinds of debris', () {
    test('every kind litter lays has a manifest, with its looks', () {
      for (final id in Litter.kinds) {
        final kind = testContent.debrisKind(id);
        expect(kind, isNotNull, reason: id);
        expect(kind!.looks, Litter.looks, reason: id);
        expect(kind.name, isNot(id), reason: 'a name for the player');
      }
    });

    test('their sheets and maps exist', () {
      for (final kind in testContent.debris) {
        for (final f in [kind.sheet, kind.normal, kind.occlusion, kind.haze]) {
          expect(File('assets/images/$f').existsSync(), isTrue, reason: f);
        }
      }
    });

    test('a flipped piece shows its look in the mirrored row', () {
      final leaf = testContent.debrisKind('leaf')!;
      Debris piece({int look = 0, bool flip = false}) => Debris(
        id: 0,
        kind: 'leaf',
        at: ui.Offset.zero,
        look: look,
        flip: flip,
      );
      expect(leaf.cellOf(piece()), 0);
      expect(leaf.cellOf(piece(look: 1)), 1);
      expect(leaf.cellOf(piece(flip: true)), leaf.looks);
      expect(leaf.cellOf(piece(look: 9, flip: true)), 2 * leaf.looks - 1);
    });
  });

  testWithGame<TerrariumGame>(
    'the litter it was given is drawn, a piece each',
    jar,
    (game) async {
      await game.ready();
      expect(game.debrisSprites, hasLength(lying.pieces.length));
      // One batch per kind, a slot per piece.
      for (final kind in testContent.debris) {
        final batch = game.batches['debris:${kind.id}']!;
        final count = game.litter.pieces.where((d) => d.kind == kind.id);
        expect(batch.slots, hasLength(count.length), reason: kind.id);
      }
    },
  );

  testWithGame<TerrariumGame>(
    'a piece is drawn where it lies, on whole pixels, under what stands there',
    jar,
    (game) async {
      await game.ready();
      final sprite = game.debrisSprites.values.first;
      final d = sprite.debris;
      final kind = sprite.kind;
      expect(sprite.topLeft, d.at - kind.middle);
      expect(sprite.slot.cell, kind.cellOf(d));
      // Behind a critter's feet on its row; in front of the row above.
      expect(sprite.priority, lessThan(Depth.of(d.at.dy)));
      expect(sprite.priority, greaterThan(Depth.of(d.at.dy - 1)));
    },
  );

  testWithGame<TerrariumGame>(
    'a piece pushed along is saved where it lies, and the next drift kept',
    jar,
    (game) async {
      await game.ready();
      final first = game.litter.pieces.first;
      final to = first.at + const ui.Offset(-12, 0);
      game.litter.push(first.id, to);
      game.update(0);
      expect(game.debrisSprites[first.id]!.debris.at, to);
      final saved = game.gardenNow.litter;
      expect(saved.pieces.map((p) => p.at), contains(to));
      expect(saved.next, lying.next);
    },
  );

  testWithGame<TerrariumGame>(
    'litter never stops a planting; planting sweeps what lies on the plot',
    () => jar(
      litter: LitterState(
        pieces: [
          (
            kind: 'leaf',
            at: TerrariumMap.planter.bed.plot('r4c3').patch.center,
            look: 0,
            flip: false,
          ),
        ],
        next: planted.add(const Duration(days: 1)),
      ),
    ),
    (game) async {
      await game.ready();
      expect(game.litter.pieces, hasLength(1));
      expect(await game.plantOn(testContent.plant('fittonia'), 'r4c3'), isNull);
      game.update(0);
      expect(game.litter.pieces, isEmpty);
      expect(game.debrisSprites, isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'a new jar\'s first drift comes after a wait, off what\'s planted, '
    'falling in one piece after another',
    () => jar(litter: LitterState.none),
    (game) async {
      await game.ready();
      game.update(0);
      expect(game.litter.pieces, isEmpty, reason: 'not yet');
      await game.skipAhead(Litter.every.most);
      game.update(0);
      final fresh = game.debrisSprites.values.toList();
      expect(fresh, isNotEmpty);
      final taken = [
        for (final id in game.takenPlots) game.map.bed.plot(id).patch,
      ];
      for (final s in fresh) {
        expect(taken.any((r) => r.contains(s.debris.at)), isFalse);
      }
      expect(fresh.every((s) => s.dropping), isTrue);
      if (fresh.length > 1) {
        expect(fresh.where((s) => s.waiting), isNotEmpty, reason: 'staggered');
      }
      final most =
          fresh.length * TerrariumGame.fallStagger.$2 +
          DebrisSprite.blowLongest +
          1;
      for (var i = 0; i < most * 60; i++) {
        game.update(1 / 60);
      }
      expect(fresh.where((s) => s.dropping), isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'a jar without litter has none',
    () => jar(withLitter: false),
    (game) async {
      await game.ready();
      expect(game.litter.pieces, isEmpty);
      expect(game.batches.keys.where((k) => k.startsWith('debris:')), isEmpty);
      await game.skipAhead(const Duration(days: 1));
      game.update(0);
      expect(game.litter.pieces, isEmpty, reason: 'nothing drifts in');
    },
  );

  test('blown in, a piece is carried in fast, then swings down to land '
      'where it lies', () {
    const start = ui.Offset(-300, 200);
    ui.Offset at(double k) =>
        DebrisSprite.blownAt(start, k, swings: 3, sway: 10, bob: 4);
    expect(at(0), start);
    expect(at(1).dx, closeTo(0, 1e-9));
    expect(at(1).dy, closeTo(0, 1e-9));
    final early = (at(0.1).dx - at(0).dx).abs();
    final late = (at(0.9).dx - at(0.8).dx).abs();
    expect(early, greaterThan(late * 3), reason: 'the wind lets it go');
    expect(at(0.1).dy, greaterThan(start.dy * 0.9), reason: 'carried level');
    for (var k = 0.0; k <= 1; k += 0.01) {
      expect(at(k).dy, greaterThanOrEqualTo(-1e-9), reason: 'never under');
    }
  });

  test('swept off, a piece crouches back, then whooshes off the jar the '
      'way it was flung, swirling', () {
    const from = ui.Offset(170, 450), way = ui.Offset(1, 0);
    final back = DebrisSprite.sweptAt(from, way, DebrisSprite.windup);
    expect(back.dx, lessThan(from.dx), reason: 'winds up against the sweep');
    var last = back;
    for (var t = DebrisSprite.windup + 0.05; t < 1; t += 0.05) {
      final p = DebrisSprite.sweptAt(from, way, t);
      expect(p.dx, greaterThan(last.dx), reason: 'its way, faster and faster');
      last = p;
    }
    final out = (ui.Offset.zero & TerrariumArt.size).inflate(
      DebrisSprite.offBy,
    );
    // Any way at all: up, down toward the front, sideways or between.
    for (final fling in const [
      ui.Offset(1, 0),
      ui.Offset(-1, 0),
      ui.Offset(0, -1),
      ui.Offset(0, 1),
      ui.Offset(0.6, 0.8),
      ui.Offset(-0.8, -0.6),
    ]) {
      final p = DebrisSprite.sweptAt(from, fling, 1.4);
      expect(out.contains(p), isFalse, reason: 'off the jar, flung $fling');
      final gone = p - from;
      expect(
        (gone.dx * fling.dx + gone.dy * fling.dy) / gone.distance,
        greaterThan(0.9),
        reason: 'flung $fling, it goes that way',
      );
    }
  });

  test('flung roughly up, a pile goes out the window, not off the top', () {
    final opening = DebrisSprite.opening;
    expect(
      DebrisSprite.windowGate(const ui.Offset(170, 450), const ui.Offset(1, 0)),
      isNull,
      reason: 'sideways goes off the side as ever',
    );
    expect(
      DebrisSprite.windowGate(
        const ui.Offset(170, 450),
        const ui.Offset(0.9, -0.44),
      ),
      isNull,
      reason: 'mostly sideways too',
    );
    // From all over the moss, straight up or well off it either way.
    for (final from in const [
      ui.Offset(20, 200),
      ui.Offset(176, 400),
      ui.Offset(330, 600),
    ]) {
      for (final fling in const [
        ui.Offset(0, -1),
        ui.Offset(0.7, -0.7),
        ui.Offset(-0.7, -0.7),
      ]) {
        for (final fan in const [-DebrisSprite.sweepFan, 0.0]) {
          final gate = DebrisSprite.windowGate(from, fling, fan: fan)!;
          expect(gate.dy, opening.bottom);
          expect(
            gate.dx,
            inInclusiveRange(opening.left + 8, opening.right - 8),
            reason: 'from $from flung $fling, through the opening',
          );
          // Its flight there crosses the sill inside the opening.
          final to = gate - from;
          final way = to / to.distance;
          var t = 0.0;
          var p = from;
          while (p.dy >= opening.bottom && t < 2) {
            t += 1 / 60;
            p = DebrisSprite.sweptAt(from, way, t);
          }
          expect(t, lessThan(1.5), reason: 'it gets there quickly');
          expect(p.dx, inInclusiveRange(opening.left, opening.right));
        }
      }
    }
  });

  test('flung at an angle, a pile passes the basket\'s height on the line '
      'it was flung', () {
    final sill = DebrisSprite.opening.bottom;
    const mouthAbove = 45.0, from = ui.Offset(120, 450);
    for (final degrees in const [-8.0, 0.0, 10.0, 20.0, 28.0]) {
      final a = degrees * math.pi / 180;
      final fling = ui.Offset(math.sin(a), -math.cos(a));
      final gate = DebrisSprite.windowGate(from, fling)!;
      final way = (gate - from) / (gate - from).distance;
      expect(way.dx, closeTo(fling.dx, 1e-6), reason: 'not bent to the edge');
      // To the sill, then on out as [PileBundle] takes it.
      const dt = 1 / 120;
      var t = 0.0;
      var was = from, p = from;
      while (p.dy >= sill) {
        was = p;
        t += dt;
        p = DebrisSprite.sweptAt(from, way, t, straight: true);
      }
      final out = (p - was) / (p - was).distance;
      final speed = (p - was).distance / dt;
      var at = p;
      for (var o = 0.0; at.dy > sill - mouthAbove; o += dt) {
        at = DebrisSprite.outsideAt(p, out, o, speed: speed).at;
      }
      final aimed = from.dx + fling.dx / -fling.dy * (from.dy - at.dy);
      expect(
        at.dx,
        closeTo(aimed, 2),
        reason: 'flung $degrees° off straight up',
      );
    }
  });

  test('out the window, a piece sails off into the view, shrinking to a '
      'speck and fading', () {
    final opening = DebrisSprite.opening;
    for (final (from, way) in const [
      (ui.Offset(64, 148), ui.Offset(-0.6, -0.8)),
      (ui.Offset(176, 148), ui.Offset(0, -1)),
      (ui.Offset(288, 148), ui.Offset(0.6, -0.8)),
    ]) {
      var last = DebrisSprite.outsideAt(from, way, 0);
      expect(last.scale, 1);
      expect(last.alpha, 1);
      final steps = <double>[];
      for (var t = 0.05; t <= DebrisSprite.outLife; t += 0.05) {
        final now = DebrisSprite.outsideAt(from, way, t);
        expect(now.scale, lessThanOrEqualTo(last.scale), reason: 'receding');
        expect(now.alpha, lessThanOrEqualTo(last.alpha));
        if (now.alpha > 0) {
          expect(now.at.dy, lessThan(opening.bottom), reason: 'outside');
          expect(now.at.dy, greaterThan(opening.top), reason: 'in the view');
        }
        steps.add(now.scale);
        last = now;
      }
      expect(steps.toSet(), {1.0, 0.5, 0.0}, reason: 'whole, half, a speck');
      expect(last.alpha, lessThan(0.1), reason: 'gone by the end');
    }
  });

  test('through the window a piece keeps the speed it flew in at, then '
      'eases to a drift, never jumping or stopping dead', () {
    final opening = DebrisSprite.opening;
    const from = ui.Offset(176, 148), way = ui.Offset(0.6, -0.8);
    for (final speed in const [200.0, 700.0, 1200.0]) {
      final start = DebrisSprite.outsideAt(from, way, 0, speed: speed);
      expect(start.at, from, reason: 'no jump at the sill');
      const dt = 1 / 120;
      final first = DebrisSprite.outsideAt(from, way, dt, speed: speed);
      final pace = (first.at - from).distance / dt;
      expect(
        pace,
        closeTo(speed, speed * 0.1),
        reason: 'it goes on as fast as it came',
      );
      var last = first;
      for (var t = 2 * dt; t <= DebrisSprite.outLife; t += dt) {
        final now = DebrisSprite.outsideAt(from, way, t, speed: speed);
        final step = (now.at - last.at).distance / dt;
        expect(step, lessThan(speed * 1.05), reason: 'only slowing');
        if (now.alpha > 0) {
          expect(now.at.dy, greaterThan(opening.top), reason: 'in the view');
        }
        last = now;
      }
    }
  });

  group('falling in', () {
    test('leaves and fronds flutter; twigs drop', () {
      expect(testContent.debrisKind('leaf')!.fall, DebrisFall.flutter);
      expect(testContent.debrisKind('frond')!.fall, DebrisFall.flutter);
      expect(testContent.debrisKind('twig')!.fall, DebrisFall.drop);
    });

    /// Steps [sprite] in 60ths of a second until it's landed (at most
    /// [most] seconds), calling [each] after every step.
    void fall(DebrisSprite sprite, void Function() each, {double most = 16}) {
      for (var i = 0; i < most * 60 && sprite.dropping; i++) {
        sprite.update(1 / 60);
        each();
      }
    }

    for (final kind in ['leaf', 'twig']) {
      testWithGame<TerrariumGame>(
        'a $kind waits its turn, falls in on whole pixels and lands as it '
        'lies',
        jar,
        (game) async {
          await game.ready();
          final sprite = game.debrisSprites.values.firstWhere(
            (s) => s.kind.id == kind,
          );
          final lies = sprite.debris;
          final cell = sprite.slot.cell;
          var landed = 0;
          sprite
            ..onLanded = ((at) {
              landed++;
              expect(at, lies.at);
            })
            ..fallIn(delay: 0.5);
          expect(sprite.waiting, isTrue);
          expect(sprite.shadowShare, 0, reason: 'no shadow before it falls');
          final flutter = kind == 'leaf';
          var t = 0.0, flips = 0, highest = 0.0, lastShare = 0.0;
          var lastCell = cell;
          ui.Offset? first;
          fall(sprite, () {
            t += 1 / 60;
            if (t < 0.5 - 1e-9) {
              expect(sprite.waiting, isTrue, reason: 'at $t');
              return;
            }
            first ??= sprite.at;
            final at = sprite.topLeft;
            expect(at.dx, at.dx.roundToDouble());
            expect(at.dy, at.dy.roundToDouble());
            expect(sprite.lift, greaterThanOrEqualTo(0));
            if (sprite.lift > DebrisSprite.shadowFrom) {
              expect(sprite.shadowShare, 0, reason: 'no shadow up high');
            }
            highest = sprite.lift > highest ? sprite.lift : highest;
            if (sprite.slot.cell != lastCell) flips++;
            lastCell = sprite.slot.cell;
            if (sprite.lift > 2) {
              expect(
                sprite.shadowShare,
                greaterThanOrEqualTo(lastShare),
                reason: 'its shadow grows as it comes down',
              );
              lastShare = sprite.shadowShare;
            }
          });
          expect(sprite.dropping, isFalse);
          expect(landed, 1);
          expect(sprite.at, lies.at, reason: 'where it lies');
          expect(sprite.slot.cell, cell, reason: 'as it lies');
          expect(sprite.shadowShare, 1);
          expect(highest, greaterThan(100), reason: 'from up high');
          final start = first!;
          expect(
            start.dy < -100 ||
                start.dx < -DebrisSprite.blowSide + 10 ||
                start.dx > TerrariumArt.size.width + DebrisSprite.blowSide - 10,
            isTrue,
            reason: 'it blows in from off the screen: $start',
          );
          expect(t, greaterThan(2.5), reason: 'it takes its time');
          if (flutter) {
            expect(flips, greaterThanOrEqualTo(4), reason: 'it turns over');
          } else {
            expect(flips, 0, reason: 'a twig doesn\'t turn over');
          }
        },
      );
    }

    testWithGame<TerrariumGame>(
      'opening the jar, its litter is already lying there',
      jar,
      (game) async {
        await game.ready();
        game.update(1 / 60);
        expect(game.debrisSprites.values.where((s) => s.dropping), isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion a drift is just there',
      () => jar(litter: LitterState.none),
      (game) async {
        await game.ready();
        game.reduceMotion = true;
        await game.skipAhead(const Duration(days: 1));
        game.update(0);
        expect(game.debrisSprites, isNotEmpty);
        expect(game.debrisSprites.values.where((s) => s.dropping), isEmpty);
      },
    );
  });
}
