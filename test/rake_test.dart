import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/rake.dart';
import 'package:little_critters/world/terrarium_map.dart';

void main() {
  final bed = TerrariumMap.lodge.bed;
  final every = Litter.everyPlot(bed);
  final plot = bed.plot('r3c2');
  final row = plot.foot.dy;

  late Litter litter;
  late Rake rake;
  late double now;

  setUp(() {
    litter = Litter(bed, plotsFor: every);
    rake = Rake(litter, () => const {});
    now = 0;
  });

  /// Pulls the rake from [from] to [to] at [speed] art pixels a second, a
  /// frame at a time; returns every step.
  List<RakeStep> pull(Offset from, Offset to, {double speed = 60}) {
    final steps = <RakeStep>[];
    final distance = (to - from).distance;
    final frames = (distance / speed * 60).ceil();
    for (var i = 1; i <= frames; i++) {
      now += 1 / 60;
      steps.add(rake.move(Offset.lerp(from, to, i / frames)!, now));
    }
    return steps;
  }

  /// Lets the rake go and lets everything slide to a stop.
  RakeStep letGo() {
    rake.release(launch: false);
    var swept = 0;
    final cleared = <String>[];
    for (var i = 0; i < 600 && rake.sliding; i++) {
      final s = rake.update(1 / 60);
      swept += s.swept;
      cleared.addAll(s.cleared);
    }
    expect(rake.sliding, isFalse);
    return RakeStep(swept: swept, cleared: cleared);
  }

  test('a pull along a plot\'s foot sweeps its litter off the side', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    final steps = pull(start, Offset(4, row));
    expect(rake.direction, Rake.left, reason: 'pulling left');
    expect(rake.head, Offset(4 + Rake.lift, row));
    expect(litter.on(plot), isEmpty);
    expect(steps.expand((s) => s.cleared), contains(plot.id));
    expect(
      steps.fold(0, (n, s) => n + s.swept),
      greaterThanOrEqualTo(Litter.perPlot),
    );
    expect(litter.clearing.isClear(plot.id), isTrue);
  });

  test('it only catches what\'s on its row', () {
    final y = row - Rake.reach - Litter.inset - 6;
    rake.start(Offset(300, y), now);
    pull(Offset(300, y), Offset(10, y));
    expect(litter.on(plot), hasLength(Litter.perPlot));
  });

  test('what it carries goes up or down with it, nudged', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(plot.patch.left - 4, row));
    expect(rake.held, isNotEmpty);
    // A slanting pull, still plainly its way: it keeps it.
    pull(
      Offset(plot.patch.left - 4, row),
      Offset(plot.patch.left - 34, row + 12),
    );
    expect(rake.direction, Rake.left);
    for (final id in rake.held) {
      final d = litter.piece(id)!;
      expect((d.at.dy - rake.head!.dy).abs(), lessThanOrEqualTo(Rake.reach));
    }
  });

  test('turned midway, it swings round to follow, its heap with it', () {
    final start = Offset(plot.patch.right + 20, row - 20);
    rake.start(start, now);
    // Corner to corner, then straight down.
    final corner = Offset(plot.patch.left + 10, row + 10);
    pull(start, corner);
    expect(rake.direction, Rake.downLeft);
    final held = rake.held.length;
    expect(held, greaterThan(0));
    final at = now;
    pull(corner, corner.translate(0, 30));
    expect(rake.direction, Rake.down);
    expect(rake.turnedAt, greaterThan(at), reason: 'it hops as it swings');
    final kept = rake.held.take(held).toList();
    expect(
      rake.held.length,
      greaterThanOrEqualTo(held),
      reason:
          'it keeps '
          'what it held',
    );
    // Its heap is in front of its head, along its new way, in its reach.
    final head = rake.head!;
    for (final id in rake.held) {
      final d = litter.piece(id)!;
      expect(d.at.dy - head.dy, greaterThanOrEqualTo(Rake.front - 1e-6));
      expect((d.at.dx - head.dx).abs(), lessThanOrEqualTo(Rake.reach));
    }
    // And back to the corner.
    pull(rake.finger!, rake.finger!.translate(-30, 30));
    expect(rake.direction, Rake.downLeft);
    expect(rake.held, containsAll(kept));
  });

  test('a wobble doesn\'t swing it', () {
    final start = Offset(300, row);
    rake.start(start, now);
    var at = start;
    for (var i = 0; i < 10; i++) {
      final next = at.translate(-12, i.isEven ? 4 : -4);
      pull(at, next);
      at = next;
      expect(rake.direction, Rake.left, reason: 'step $i');
    }
  });

  test('it turns round only once plainly going the other way', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(plot.patch.left - 4, row));
    final held = rake.held.length;
    expect(held, greaterThan(0));
    final at = rake.finger!;
    pull(at, at.translate(Rake.turnAfter - 2, 0));
    expect(rake.direction, Rake.left);
    expect(rake.held, hasLength(held));
    pull(rake.finger!, rake.finger!.translate(4, 0));
    expect(rake.direction, Rake.right);
    expect(rake.held, isEmpty, reason: 'what it held is behind it now');
  });

  test('let go gently, what it holds stays where it is', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(120, row), speed: 40);
    final held = [for (final id in rake.held) litter.piece(id)!.at];
    expect(held, isNotEmpty);
    expect(letGo().swept, 0);
    expect(
      litter.pieces.where((d) => held.contains(d.at)),
      hasLength(held.length),
    );
  });

  test('flicked, it slides on, and off the side if it gets there', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(110, row), speed: 300);
    expect(rake.held, isNotEmpty);
    expect(rake.speed, greaterThan(Rake.flickSpeed), reason: 'along its way');
    final held = rake.held.length;
    expect(letGo().swept, held);
    expect(litter.on(plot), isEmpty);
  });

  test('left by a side, it slides off', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    final edge = MossEdges.leftAt(row);
    // Pulling left, its head is right of the finger: it stops just short
    // of the side, and what it holds a little nearer.
    pull(start, Offset(edge - Rake.lift + 9, row), speed: 40);
    expect(rake.held, isNotEmpty);
    for (final id in rake.held) {
      expect(litter.piece(id)!.at.dx - edge, lessThan(Rake.edgeZone));
    }
    final held = rake.held.length;
    expect(held, greaterThan(0));
    expect(letGo().swept, held);
  });

  test('the finger ticks closer together the more it carries', () {
    expect(Rake.tickSpacing(0), greaterThan(Rake.tickSpacing(1)));
    expect(Rake.tickSpacing(1), greaterThan(Rake.tickSpacing(3)));
    rake.start(const Offset(300, 640), now);
    final steps = pull(const Offset(300, 640), const Offset(160, 640));
    expect(steps.where((s) => s.tick), isNotEmpty, reason: 'combing');
  });

  test('a hard flick launches what it holds off the side at once', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(110, row), speed: 400);
    final held = rake.held.length;
    expect(held, greaterThan(0));
    expect(rake.speed, greaterThan(Rake.launchSpeed));
    final r = rake.release();
    expect(r.launched, hasLength(held));
    expect(
      r.launched.every((l) => l.velocity.dx < 0 && l.velocity.dy == 0),
      isTrue,
      reason: 'leftward',
    );
    expect(rake.sliding, isFalse, reason: 'gone, not sliding');
    expect(litter.on(plot), isEmpty);
  });

  test('with Reduce Motion a hard flick only slides', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(110, row), speed: 400);
    final r = rake.release(launch: false);
    expect(r.launched, isEmpty);
    expect(rake.sliding, isTrue);
  });

  test('its tines comb furrows the way it pulls, that fluff back up', () {
    rake.start(const Offset(260, 600), now);
    pull(const Offset(260, 600), const Offset(200, 600));
    final f = rake.furrows;
    expect(f.length, greaterThan(30), reason: 'a point per pixel');
    for (var i = 1; i < f.length; i++) {
      expect(f[i].head.dx, lessThan(f[i - 1].head.dx), reason: 'leftward');
      expect(f[i].head.dx, f[i].head.dx.roundToDouble());
    }
    // A step straight down combs nothing (further, it would swing round).
    final n = f.length;
    pull(const Offset(200, 600), const Offset(200, 600 + Rake.steerOver - 2));
    expect(rake.furrows, hasLength(n));
    expect(Rake.furrowDepth(0), 1);
    expect(Rake.furrowDepth(Rake.furrowHold), 1);
    expect(Rake.furrowDepth(Rake.furrowLife), 0);
    var last = 1.0;
    for (var a = 0.0; a <= Rake.furrowLife; a += 0.1) {
      expect(Rake.furrowDepth(a), lessThanOrEqualTo(last));
      last = Rake.furrowDepth(a);
    }
    rake.fluff(now + Rake.furrowLife);
    expect(rake.furrows, isEmpty);
  });

  test('it combs only where it may', () {
    rake = Rake(litter, () => const {}, combs: (p) => p.dx > 230);
    rake.start(const Offset(260, 600), now);
    pull(const Offset(260, 600), const Offset(200, 600));
    expect(rake.furrows, isNotEmpty);
    expect(rake.furrows.every((f) => f.head.dx > 230), isTrue);
  });

  test('turning round, it notes when, for its hop', () {
    rake.start(const Offset(200, 600), now);
    pull(const Offset(200, 600), const Offset(230, 600));
    expect(rake.turnedAt, isNull);
    pull(const Offset(230, 600), const Offset(210, 600));
    expect(rake.turnedAt, isNotNull);
    expect(rake.direction, Rake.left);
  });

  group('up and down', () {
    final x = plot.foot.dx;

    test('a first move up or down sets it pulling that way', () {
      rake.start(Offset(x, 560), now);
      pull(Offset(x, 560), Offset(x, 600));
      expect(rake.direction, Rake.down);
      expect(rake.way, const Offset(0, 1));
      expect(rake.head, Offset(x, 600 - Rake.lift), reason: 'trails above');
      rake.start(Offset(x, 600), now);
      pull(Offset(x, 600), Offset(x, 560));
      expect(rake.direction, Rake.up);
      expect(rake.head, Offset(x, 560 + Rake.lift), reason: 'trails below');
    });

    test('pulls down a plot sweep its litter off the front', () {
      // Its litter spreads across the plot: a pull down each part of it.
      final steps = <RakeStep>[];
      for (var cx = plot.patch.left + 6; cx < plot.patch.right; cx += 12) {
        final start = Offset(cx, plot.patch.top - 20);
        rake.start(start, now);
        steps.addAll(pull(start, Offset(cx, MossEdges.front + Rake.lift + 4)));
        rake.release(launch: false);
      }
      expect(litter.on(plot), isEmpty);
      expect(
        steps.fold(0, (n, s) => n + s.swept),
        greaterThanOrEqualTo(Litter.perPlot),
      );
      expect(steps.expand((s) => s.cleared), contains(plot.id));
      expect(litter.clearing.isClear(plot.id), isTrue);
    });

    test('it only catches what\'s in its column', () {
      final cx = plot.patch.right + Rake.reach + Litter.inset + 6;
      rake.start(Offset(cx, plot.patch.top - 20), now);
      pull(Offset(cx, plot.patch.top - 20), Offset(cx, 700));
      expect(litter.on(plot), hasLength(Litter.perPlot));
    });

    test('what it carries goes sideways with it, then swings', () {
      final start = Offset(x, plot.patch.top - 20);
      rake.start(start, now);
      pull(start, Offset(x, plot.patch.bottom + 4 + Rake.lift));
      expect(rake.held, isNotEmpty);
      final at = rake.finger!;
      // A step aside keeps its way; then plainly sideways, it swings.
      pull(at, at.translate(Rake.steerOver - 2, 0));
      expect(rake.direction, Rake.down, reason: 'it keeps its way');
      pull(rake.finger!, rake.finger!.translate(30, 0));
      expect(rake.direction, Rake.right, reason: 'it swings round');
      for (final id in rake.held) {
        final d = litter.piece(id)!;
        expect((d.at.dy - rake.head!.dy).abs(), lessThanOrEqualTo(Rake.reach));
      }
    });

    test('a hard flick up launches what it holds up', () {
      final start = Offset(x, plot.patch.bottom + 20);
      rake.start(start, now);
      pull(start, Offset(x, MossEdges.back + 60), speed: 400);
      expect(rake.held, isNotEmpty);
      final held = rake.held.length;
      final r = rake.release();
      expect(r.launched, hasLength(held));
      expect(
        r.launched.every((l) => l.velocity.dy < 0 && l.velocity.dx == 0),
        isTrue,
      );
      expect(held, greaterThan(0));
      for (final l in r.launched) {
        expect(litter.piece(l.debris.id), isNull, reason: 'gone at once');
      }
    });

    test('its furrows run up and down, combed beside its head', () {
      rake.start(const Offset(200, 560), now);
      pull(const Offset(200, 560), const Offset(200, 620));
      final f = rake.furrows;
      expect(f.length, greaterThan(30));
      expect(f.every((p) => p.direction == Rake.down), isTrue);
      for (var i = 1; i < f.length; i++) {
        expect(f[i].head.dy, greaterThan(f[i - 1].head.dy));
      }
      expect(
        Rake.tineAt(const Offset(200, 600), 3, direction: Rake.down),
        const Offset(197, 600),
      );
      expect(
        Rake.tineAt(const Offset(200, 600), 3, direction: Rake.right),
        const Offset(200, 603),
      );
    });
  });

  group('corner to corner', () {
    test('a first move is snapped to the nearest of eight ways', () {
      expect(Rake.directionOf(const Offset(10, 0)), Rake.right);
      expect(Rake.directionOf(const Offset(10, 4)), Rake.right, reason: '22°');
      expect(Rake.directionOf(const Offset(10, 5)), Rake.downRight);
      expect(Rake.directionOf(const Offset(10, 10)), Rake.downRight);
      expect(Rake.directionOf(const Offset(4, 10)), Rake.down);
      expect(Rake.directionOf(const Offset(-10, 10)), Rake.downLeft);
      expect(Rake.directionOf(const Offset(-10, -1)), Rake.left);
      expect(Rake.directionOf(const Offset(-10, -10)), Rake.upLeft);
      expect(Rake.directionOf(const Offset(0, -10)), Rake.up);
      expect(Rake.directionOf(const Offset(10, -10)), Rake.upRight);
      for (var d = 0; d < 8; d++) {
        expect(Rake.wayOf(d).distance, closeTo(1, 1e-9));
        expect(Rake.directionOf(Rake.wayOf(d)), d);
        final a = Rake.acrossOf(d), w = Rake.wayOf(d);
        expect(a.dx * w.dx + a.dy * w.dy, closeTo(0, 1e-9));
      }
    });

    test('pulled down and left, its head trails up and right', () {
      const start = Offset(260, 500);
      rake.start(start, now);
      pull(start, const Offset(200, 560));
      expect(rake.direction, Rake.downLeft);
      final h = rake.head!;
      const lean = Rake.lift / math.sqrt2;
      expect(h.dx, closeTo(200 + lean, 1e-6));
      expect(h.dy, closeTo(560 - lean, 1e-6));
    });

    test('it catches what\'s on its line and sweeps it off a corner', () {
      // From the middle of the jar to past its front left corner, through
      // a plot's litter: what it meets on its way goes with it.
      litter = Litter(bed, plotsFor: (_) => {plot.id});
      rake = Rake(litter, () => const {});
      final p = litter.on(plot).first.at;
      final to = Offset(
        MossEdges.leftAt(MossEdges.front) - 30,
        MossEdges.front + 30,
      );
      final way = (to - p) / (to - p).distance;
      final from = p - way * 30;
      final near = [
        for (final d in litter.on(plot))
          if (_offLine(d.at, from, way) <= Rake.reach / 2) d.id,
      ];
      expect(near, isNotEmpty);
      rake.start(from, now);
      pull(from, to);
      expect(rake.direction, Rake.directionOf(to - from));
      expect(Rake.isDiagonal(rake.direction), isTrue);
      for (final id in near) {
        expect(litter.piece(id), isNull, reason: 'swept off');
      }
    });

    test('its furrows run corner to corner, a stair of whole pixels', () {
      rake.start(const Offset(160, 500), now);
      pull(const Offset(160, 500), const Offset(220, 560));
      final f = rake.furrows;
      expect(f.length, greaterThan(40));
      expect(f.every((p) => p.direction == Rake.downRight), isTrue);
      for (var i = 1; i < f.length; i++) {
        final step = f[i].head - f[i - 1].head;
        expect(step.dx, inInclusiveRange(0, 1));
        expect(step.dy, inInclusiveRange(0, 1));
      }
      final t = Rake.tineAt(const Offset(200, 600), 9, direction: 1);
      expect(t, Offset(t.dx.roundToDouble(), t.dy.roundToDouble()));
      expect((t - const Offset(200, 600)).distance, closeTo(9, 0.75));
    });

    test('turning round, it pulls the opposite corner', () {
      rake.start(const Offset(200, 560), now);
      pull(const Offset(200, 560), const Offset(230, 590));
      expect(rake.direction, Rake.downRight);
      pull(const Offset(230, 590), const Offset(215, 575));
      expect(rake.direction, Rake.upLeft);
      expect(rake.turnedAt, isNotNull);
    });

    test('a hard flick launches what it holds off its way', () {
      final p = plot.patch.center;
      const way = Offset(-math.sqrt1_2, math.sqrt1_2);
      final from = p - way * 30;
      rake.start(from, now);
      pull(from, p + way * 50, speed: 400);
      expect(rake.held, isNotEmpty);
      final r = rake.release();
      expect(r.launched, isNotEmpty);
      for (final l in r.launched) {
        final v = l.velocity / l.velocity.distance;
        expect((v - way).distance, lessThan(1e-6));
      }
    });
  });
}

/// How far [p] lies from the line through [from] going [way] (a unit step).
double _offLine(Offset p, Offset from, Offset way) {
  final d = p - from;
  return (d.dx * -way.dy + d.dy * way.dx).abs();
}
