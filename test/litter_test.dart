import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/terrarium_map.dart';

/// A plant for the rules: [height] tall.
class Shape implements Footprint {
  const Shape([this.height = 10]);
  @override
  final double height;
}

/// Pushes every piece on [plot]'s patch off the moss's left side.
List<String> sweep(Litter litter, Plot plot, Set<String> taken) {
  final cleared = <String>[];
  for (final d in litter.on(plot)) {
    final r = litter.push(d.id, Offset(-10, d.at.dy), taken);
    expect(r.swept, isTrue);
    cleared.addAll(r.cleared);
  }
  return cleared;
}

void main() {
  const map = TerrariumMap.planter;
  final bed = map.bed;
  final every = Litter.everyPlot(bed);
  final plot = bed.plot('r3c2');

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

  group('a plot\'s litter', () {
    test('lies on its patch, on whole pixels, and is always the same', () {
      for (final p in map.plots) {
        final litter = Litter.litterFor(p, 0);
        expect(litter, hasLength(Litter.perPlot));
        for (final d in litter) {
          expect(p.patch.contains(d.at), isTrue, reason: '${p.id}: $d');
          expect(d.at.dx, d.at.dx.roundToDouble());
          expect(d.at.dy, d.at.dy.roundToDouble());
          expect(Litter.kinds, contains(d.kind));
          expect(d.look, inInclusiveRange(0, Litter.looks - 1));
          expect(d.plot, p.id);
        }
        final again = Litter.litterFor(p, 0);
        expect([for (final d in again) d.at], [for (final d in litter) d.at]);
      }
    });

    test('differs from plot to plot', () {
      final a = Litter.litterFor(bed.plot('r1c1'), 0);
      final b = Litter.litterFor(bed.plot('r1c2'), 0);
      final shift = bed.plot('r1c2').foot - bed.plot('r1c1').foot;
      expect([
        for (final d in a) d.at + shift,
      ], isNot([for (final d in b) d.at]));
    });
  });

  group('a day\'s litter', () {
    test('lies on only a few plots, the same all day', () {
      final days = [for (var d = 0; d < 30; d++) DateTime(2026, 12, 1 + d)];
      final picks = [for (final d in days) Litter.daily(bed, d)];
      for (final pick in picks) {
        expect(
          pick.length,
          inInclusiveRange(Litter.plotsPerDay.fewest, Litter.plotsPerDay.most),
        );
        expect(pick.every((id) => bed.plotOrNull(id) != null), isTrue);
      }
      expect(
        Litter.daily(bed, DateTime(2026, 12, 1, 23, 30)),
        picks.first,
        reason: 'all day',
      );
      expect(picks.toSet().length, greaterThan(20), reason: 'changes daily');
    });

    test('is a few pieces in all, only its plots covered', () {
      final t = DateTime(2026, 12, 7, 9);
      final litter = Litter(bed, now: () => t);
      final today = Litter.daily(bed, t);
      expect(litter.covered(const {}), today);
      expect(litter.pieces, hasLength(today.length * Litter.perPlot));
      for (final d in litter.pieces) {
        expect(today, contains(d.plot));
      }
    });

    test('lies anywhere on its patch, differently each day', () {
      final p = bed.plot('r2c2');
      final a = Litter.litterFor(p, 0, day: DateTime(2026, 12, 7));
      final b = Litter.litterFor(p, 0, day: DateTime(2026, 12, 8));
      expect([for (final d in a) d.at], isNot([for (final d in b) d.at]));
      final again = Litter.litterFor(p, 0, day: DateTime(2026, 12, 7, 18));
      expect([for (final d in again) d.at], [for (final d in a) d.at]);
      final xs = <double>{};
      for (var day = 1; day <= 20; day++) {
        for (final d in Litter.litterFor(p, 0, day: DateTime(2026, 11, day))) {
          expect(p.patch.contains(d.at), isTrue);
          xs.add(d.at.dx);
        }
      }
      expect(xs.length, greaterThan(8), reason: 'scattered, not in rows');
    });

    test('raked off, it\'s gone for the day; at midnight the new day\'s '
        'comes, and what wasn\'t raked goes', () {
      var t = DateTime(2026, 12, 7, 9);
      final litter = Litter(bed, now: () => t);
      final first = Litter.daily(bed, t).first;
      sweep(litter, bed.plot(first), const {});
      for (var h = 10; h < 24; h++) {
        t = DateTime(2026, 12, 7, h);
        litter.update(const {});
        expect(litter.on(bed.plot(first)), isEmpty);
        expect(litter.covered(const {}), isNot(contains(first)));
      }
      t = DateTime(2026, 12, 8, 0, 0, 1);
      litter.update(const {});
      final tomorrow = Litter.daily(bed, t);
      expect(litter.covered(const {}), tomorrow);
      expect(litter.pieces, hasLength(tomorrow.length * Litter.perPlot));
    });
  });

  group('raking a plot clear', () {
    test('every empty plot starts covered; planted ones never are', () {
      final litter = Litter(bed, plotsFor: every, taken: {'r3c2'});
      final covered = litter.covered({'r3c2'});
      expect(covered, hasLength(map.plots.length - 1));
      expect(covered, isNot(contains('r3c2')));
      expect(litter.on(plot), isEmpty);
      expect(litter.pieces, hasLength((map.plots.length - 1) * Litter.perPlot));
    });

    test('a covered plot must be raked before planting', () {
      final litter = Litter(bed, plotsFor: every);
      final covered = litter.covered(const {});
      expect(
        bed.whyNot(const Shape(), plot.id, const {}, covered: covered),
        'Rake it clear first',
      );
      // Too tall says so first: raking wouldn't help.
      expect(
        bed.whyNot(const Shape(999), plot.id, const {}, covered: covered),
        'Too tall for here',
      );
      expect(bed.openSpots(const Shape(), const {}, covered: covered), isEmpty);
      // Settling a saved garden ignores litter.
      expect(
        bed.openSpots(const Shape(), const {}),
        hasLength(map.plots.length),
      );
    });

    test('sweeping its litter off clears it', () {
      final litter = Litter(bed, plotsFor: every);
      expect(sweep(litter, plot, const {}), [plot.id]);
      expect(litter.clearing.isClear(plot.id), isTrue);
      final covered = litter.covered(const {});
      expect(covered, isNot(contains(plot.id)));
      expect(
        bed.canPlace(const Shape(), plot.id, const {}, covered: covered),
        isTrue,
      );
    });

    test('pushing it aside onto the moss clears it too', () {
      final litter = Litter(bed, plotsFor: every);
      final cleared = <String>[];
      for (final d in litter.on(plot)) {
        final r = litter.push(d.id, d.at.translate(0, 20), const {});
        expect(r.swept, isFalse);
        cleared.addAll(r.cleared);
      }
      expect(cleared, [plot.id]);
      expect(litter.pieces, hasLength(map.plots.length * Litter.perPlot));
    });

    test('debris pushed onto a clear plot covers it until it\'s gone', () {
      final litter = Litter(bed, plotsFor: every);
      sweep(litter, plot, const {});
      final stray = litter.on(bed.plot('r3c1')).first;
      litter.push(stray.id, plot.foot, const {});
      expect(litter.covered(const {}), contains(plot.id));
      litter.push(stray.id, const Offset(-10, 400), const {});
      expect(litter.covered(const {}), isNot(contains(plot.id)));
    });

    test('it stays clear the rest of the day, then new litter comes at '
        'midnight', () {
      var t = DateTime(2026, 12, 7, 15, 30);
      final litter = Litter(bed, plotsFor: every, now: () => t);
      final before = [for (final d in litter.on(plot)) (d.kind, d.at)];
      sweep(litter, plot, const {});
      expect(litter.clearing.until(plot.id), DateTime(2026, 12, 8));
      t = DateTime(2026, 12, 7, 23, 59, 59);
      expect(litter.update(const {}), isEmpty);
      expect(litter.covered(const {}), isNot(contains(plot.id)));
      t = DateTime(2026, 12, 8);
      expect(litter.update(const {}), [plot.id]);
      expect(litter.covered(const {}), contains(plot.id));
      final after = [for (final d in litter.on(plot)) (d.kind, d.at)];
      expect(after, hasLength(Litter.perPlot));
      expect(after, isNot(before), reason: 'a new day, lying differently');
    });

    test('raked just before midnight, it still covers over at midnight', () {
      var t = DateTime(2026, 12, 7, 23, 50);
      final litter = Litter(bed, plotsFor: every, now: () => t);
      sweep(litter, plot, const {});
      expect(litter.clearing.timeLeft(plot.id, t), 600);
      t = DateTime(2026, 12, 8, 0, 0, 1);
      expect(litter.update(const {}), [plot.id]);
    });

    test('its own pieces left on the moss go back with it', () {
      var t = DateTime(2026, 12, 7, 9);
      final litter = Litter(bed, plotsFor: every, now: () => t);
      for (final d in litter.on(plot)) {
        litter.push(d.id, d.at.translate(0, 20), const {});
      }
      t = DateTime(2026, 12, 8, 9);
      litter.update(const {});
      expect(litter.pieces, hasLength(map.plots.length * Litter.perPlot));
      expect(litter.on(plot), hasLength(Litter.perPlot));
    });

    test('its clear is saved: read back the same day it holds, the next day '
        'it\'s over', () {
      var t = DateTime(2026, 12, 7, 15);
      final litter = Litter(bed, plotsFor: every, now: () => t);
      sweep(litter, plot, const {});
      final saved = PlotClearing.fromJson(litter.clearing.toJson());
      expect(saved, {plot.id: DateTime(2026, 12, 8).toUtc()});
      t = DateTime(2026, 12, 7, 22);
      final again = Litter(bed, plotsFor: every, now: () => t, cleared: saved);
      expect(again.clearing.isClear(plot.id), isTrue);
      expect(again.on(plot), isEmpty);
      expect(again.covered(const {}), isNot(contains(plot.id)));
      t = DateTime(2026, 12, 8, 7);
      final tomorrow = Litter(
        bed,
        plotsFor: every,
        now: () => t,
        cleared: saved,
      );
      expect(tomorrow.covered(const {}), contains(plot.id));
      expect(tomorrow.on(plot), hasLength(Litter.perPlot));
      // A clear it can't read is left out.
      expect(PlotClearing.fromJson({'r1c1': 'soon', 'r1c2': 3}), isEmpty);
      expect(PlotClearing.fromJson('nope'), isEmpty);
    });

    test('a plot planted in time never covers over', () {
      var t = DateTime(2026, 12, 7, 15);
      final litter = Litter(bed, plotsFor: every, now: () => t);
      sweep(litter, plot, const {});
      final taken = {plot.id};
      t = DateTime(2026, 12, 10);
      expect(litter.update(taken), isEmpty);
      expect(litter.on(plot), isEmpty);
      expect(litter.covered(taken), isNot(contains(plot.id)));
      expect(litter.clearing.isClear(plot.id), isFalse);
    });

    test('a plot whose plant goes is covered again', () {
      final litter = Litter(bed, plotsFor: every, taken: {plot.id});
      litter.update(const {});
      expect(litter.on(plot), hasLength(Litter.perPlot));
      expect(litter.covered(const {}), contains(plot.id));
    });
  });
}
