import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/terrarium_map.dart';

void main() {
  const map = TerrariumMap.planter;

  test('the moss\'s inside matches the pipeline\'s', () {
    final src = File('art/pipeline/build_planter.py').readAsStringSync();
    final line = RegExp(r'^INSIDE = (.*)$', multiLine: true).firstMatch(src)!;
    final inside = [
      for (final p in TerrariumArt.mossInside)
        '(${p.dx.toInt()}, ${p.dy.toInt()})',
    ].join(', ');
    expect(line[1], '[$inside]');
  });

  group('the moss\'s edges', () {
    test('narrow toward the back', () {
      expect(MossEdges.leftAt(MossEdges.back), 20);
      expect(MossEdges.rightAt(MossEdges.back), 331);
      expect(MossEdges.leftAt(MossEdges.front), 6);
      expect(MossEdges.rightAt(MossEdges.front), 345);
    });

    test('debris over any edge is swept off', () {
      expect(MossEdges.sweptOff(const Offset(15, 200)), isTrue);
      expect(MossEdges.sweptOff(const Offset(15, 540)), isFalse);
      expect(MossEdges.sweptOff(const Offset(341, 300)), isTrue);
      expect(
        MossEdges.sweptOff(const Offset(100, 175)),
        isTrue,
        reason: 'back',
      );
      expect(
        MossEdges.sweptOff(const Offset(100, 592)),
        isTrue,
        reason: 'front',
      );
      expect(MossEdges.sweptOff(const Offset(100, 400)), isFalse);
    });

    test('every plot\'s patch lies on the moss', () {
      for (final p in map.plots) {
        final patch = p.patch;
        expect(MossEdges.contains(patch.topLeft), isTrue, reason: p.id);
        expect(MossEdges.contains(patch.bottomRight), isTrue, reason: p.id);
      }
    });
  });

  group('drifting in', () {
    final start = DateTime(2026, 12, 7, 9);

    test('nothing lands until the first wait is over', () {
      var t = start;
      final litter = Litter(now: () => t, random: math.Random(1));
      final wait = litter.next.difference(start);
      expect(
        wait.inSeconds,
        inInclusiveRange(
          Litter.every.fewest.inSeconds,
          Litter.every.most.inSeconds,
        ),
      );
      t = litter.next.subtract(const Duration(seconds: 1));
      expect(litter.drift(), isEmpty);
      expect(litter.pieces, isEmpty);
    });

    test('a drift brings a few pieces onto the open moss, on whole pixels, '
        'and sets the next a whole wait on', () {
      var t = start;
      final litter = Litter(now: () => t, random: math.Random(2));
      final due = litter.next;
      t = due;
      final landed = litter.drift();
      expect(
        landed.length,
        inInclusiveRange(Litter.perDrift.fewest, Litter.perDrift.most),
      );
      for (final d in landed) {
        expect(MossEdges.contains(d.at), isTrue, reason: '$d');
        expect(d.at.dx, d.at.dx.roundToDouble());
        expect(d.at.dy, d.at.dy.roundToDouble());
        expect(Litter.kinds, contains(d.kind));
        expect(d.look, inInclusiveRange(0, Litter.looks - 1));
      }
      expect(
        litter.next.difference(due).inSeconds,
        inInclusiveRange(
          Litter.every.fewest.inSeconds,
          Litter.every.most.inSeconds,
        ),
      );
    });

    test('it keeps off what it\'s told to, and pieces lie apart', () {
      var t = start;
      final litter = Litter(now: () => t, random: math.Random(3));
      final keepOff = map.bed.plots.first.patch.inflate(40);
      for (var i = 0; i < 4; i++) {
        t = litter.next;
        litter.drift(keepOff: keepOff.contains);
      }
      expect(litter.pieces, isNotEmpty);
      for (final d in litter.pieces) {
        expect(keepOff.contains(d.at), isFalse, reason: '$d');
        for (final o in litter.pieces) {
          if (o.id == d.id) continue;
          expect((o.at - d.at).distance, greaterThanOrEqualTo(Litter.apart));
        }
      }
    });

    test(
      'a drift comes only onto bare moss; a long absence brings just one',
      () {
        var t = start;
        final litter = Litter(now: () => t, random: math.Random(4));
        t = start.add(const Duration(days: 30));
        final first = litter.drift();
        expect(first.length, greaterThanOrEqualTo(Litter.pileOf));
        expect(litter.pieces, hasLength(first.length));
        expect(litter.next.isAfter(t), isTrue, reason: 'a whole wait from now');
        t = litter.next.add(const Duration(minutes: 1));
        expect(litter.drift(), isEmpty, reason: 'the moss isn\'t bare');
        expect(litter.pieces, hasLength(first.length));
      },
    );

    test('a drift is always enough for a pile, scattered apart', () {
      for (var seed = 0; seed < 20; seed++) {
        var t = start;
        final litter = Litter(now: () => t, random: math.Random(seed));
        t = litter.next;
        final landed = litter.drift();
        expect(landed.length, greaterThanOrEqualTo(Litter.pileOf));
        expect(litter.pile, isNull, reason: 'scattered: there\'s raking to do');
      }
    });

    test('sweeping the moss clear gives it a whole wait before the next', () {
      var t = start;
      final litter = Litter(now: () => t, random: math.Random(8));
      t = litter.next;
      litter.drift();
      // Raked slowly: the next drift is long due by the time it's swept.
      t = litter.next.add(const Duration(minutes: 10));
      final mid = Litter.pileMiddle(litter.pieces);
      for (final d in litter.pieces.toList()) {
        litter.push(d.id, mid);
      }
      expect(litter.sweep(), isNotEmpty);
      expect(litter.drift(), isEmpty, reason: 'not straight after a sweep');
      expect(
        litter.next.difference(t).inSeconds,
        inInclusiveRange(
          Litter.every.fewest.inSeconds,
          Litter.every.most.inSeconds,
        ),
      );
      t = litter.next;
      expect(litter.drift(), isNotEmpty);
    });

    test('planting sweeps what lies on the plot', () {
      var t = start;
      final litter = Litter(now: () => t, random: math.Random(5));
      final patch = map.bed.plots.first.patch;
      litter.add((kind: 'leaf', at: patch.center, look: 0, flip: false));
      litter.add((
        kind: 'twig',
        at: const Offset(100, 400),
        look: 1,
        flip: true,
      ));
      litter.plantedOn(patch);
      expect([for (final d in litter.pieces) d.kind], ['twig']);
    });
  });

  group('the rake', () {
    test('pushes a piece along, but never off the moss', () {
      final litter = Litter(random: math.Random(6));
      final d = litter.add((
        kind: 'leaf',
        at: const Offset(100, 400),
        look: 0,
        flip: false,
      ));
      litter.push(d.id, const Offset(100, 420));
      expect(litter.piece(d.id)!.at, const Offset(100, 420));
      litter.push(d.id, const Offset(-10, 420));
      final p = litter.piece(d.id)!.at;
      expect(MossEdges.contains(p), isTrue);
      expect(p.dx, MossEdges.leftAt(420) + Litter.edgeKeep);
    });
  });

  test('the litter is saved and read back, with when the next is due', () {
    var t = DateTime(2026, 12, 7, 9);
    final litter = Litter(now: () => t, random: math.Random(7));
    t = litter.next;
    litter.drift();
    litter.clearToss();
    final saved = LitterState.fromJson(litter.state.toJson());
    expect(saved.next, litter.next.toUtc());
    expect(
      [for (final p in saved.pieces) (p.kind, p.at, p.look, p.flip)],
      [for (final d in litter.pieces) (d.kind, d.at, d.look, d.flip)],
    );
    final again = Litter(now: () => t, saved: saved);
    expect(again.pieces, hasLength(litter.pieces.length));
    expect(again.next, saved.next);
    expect(again.tossLevel, 2, reason: 'the leaf toss keeps its level');
    // What it can't read is left out.
    expect(LitterState.fromJson('nope').isEmpty, isTrue);
    expect(
      LitterState.fromJson({
        'next': 'soon',
        'debris': [
          {'kind': 'leaf', 'x': 1},
          {'kind': 'leaf', 'x': 100, 'y': 400},
        ],
      }).pieces,
      hasLength(1),
    );
  });
}
