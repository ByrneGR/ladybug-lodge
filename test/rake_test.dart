import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/moss_bed.dart';
import 'package:little_critters/world/rake.dart';
import 'package:little_critters/world/terrarium_map.dart';

/// How many pieces lie on each littered plot, and how far in from its
/// patch's sides.
const perPlot = 2, inset = 4.0;

/// A litter with [perPlot] pieces on the foot row of each of [plots] (every
/// plot, if none), inside its patch.
Litter littered([Iterable<Plot>? plots]) {
  final litter = Litter(random: math.Random(1));
  const kinds = ['leaf', 'twig'];
  for (final p in plots ?? TerrariumMap.planter.bed.plots) {
    final left = p.patch.left + inset, right = p.patch.right - inset;
    for (var i = 0; i < perPlot; i++) {
      final x = left + (right - left) * (i + 1) / (perPlot + 1);
      litter.add((
        kind: kinds[i % kinds.length],
        at: Offset(x.roundToDouble(), p.foot.dy),
        look: i % 2,
        flip: false,
      ));
    }
  }
  return litter;
}

void main() {
  final bed = TerrariumMap.planter.bed;
  final plot = bed.plot('r3c2');
  final row = plot.foot.dy;

  late Litter litter;

  /// The pieces lying on [plot]'s patch.
  List<Debris> on(Plot plot) => [
    for (final d in litter.pieces)
      if (plot.patch.contains(d.at)) d,
  ];
  late Rake rake;
  late double now;

  setUp(() {
    litter = littered();
    rake = Rake(litter);
    now = 0;
  });

  /// Holds the finger still a while, so the head catches up ([Rake.drag]).
  void settle() {
    for (var i = 0; i < 60; i++) {
      rake.update(1 / 60);
    }
  }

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
  void letGo() {
    rake.release();
    for (var i = 0; i < 600 && rake.sliding; i++) {
      rake.update(1 / 60);
    }
    expect(rake.sliding, isFalse);
  }

  /// Whether [p] lies within a few pixels of the moss's left side.
  bool byLeftSide(Offset p) =>
      p.dx - MossEdges.leftAt(p.dy) <= Litter.edgeKeep + 1;

  test('a pull along a plot\'s foot pulls its litter to the side, never '
      'off', () {
    final count = litter.pieces.length;
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    final caught = <int>{};
    for (final s in pull(start, Offset(-8, row))) {
      expect(s.swept, isEmpty);
      caught.addAll(rake.held);
    }
    expect(rake.direction, Rake.left, reason: 'pulling left');
    settle();
    expect(rake.head, Offset(-8 + Rake.lift, row));
    expect(on(plot), isEmpty);
    expect(caught.length, greaterThanOrEqualTo(perPlot));
    expect(litter.pieces, hasLength(count), reason: 'nothing leaves');
    for (final id in caught) {
      final p = litter.piece(id)!.at;
      expect(MossEdges.contains(p), isTrue);
      expect(byLeftSide(p), isTrue, reason: '$p');
    }
  });

  test('it only catches what\'s on its row', () {
    final y = row - Rake.reach - inset - 6;
    rake.start(Offset(300, y), now);
    pull(Offset(300, y), Offset(10, y));
    expect(on(plot), hasLength(perPlot));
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
    pull(start, Offset(plot.patch.left - 4, row), speed: 40);
    final held = [for (final id in rake.held) litter.piece(id)!.at];
    expect(held, isNotEmpty);
    letGo();
    expect(
      litter.pieces.where((d) => held.contains(d.at)),
      hasLength(held.length),
    );
  });

  test('flicked, it slides on, stopping at the side', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(plot.patch.left - Rake.lift, row), speed: 300);
    expect(rake.held, isNotEmpty);
    expect(rake.speed, greaterThan(Rake.flickSpeed), reason: 'along its way');
    final held = rake.held.toList();
    letGo();
    expect(on(plot), isEmpty);
    for (final id in held) {
      expect(byLeftSide(litter.piece(id)!.at), isTrue);
    }
  });

  test('the finger ticks closer together the more it carries', () {
    expect(Rake.tickSpacing(0), greaterThan(Rake.tickSpacing(1)));
    expect(Rake.tickSpacing(1), greaterThan(Rake.tickSpacing(3)));
    rake.start(const Offset(300, 500), now);
    final steps = pull(const Offset(300, 500), const Offset(160, 500));
    expect(steps.where((s) => s.tick), isNotEmpty, reason: 'combing');
  });

  test('its tines comb furrows the way it pulls, that fluff back up', () {
    rake.start(const Offset(260, 356), now);
    pull(const Offset(260, 356), const Offset(200, 356));
    final f = rake.furrows;
    expect(f.length, greaterThan(30), reason: 'a point per pixel');
    for (var i = 1; i < f.length; i++) {
      expect(f[i].head.dx, lessThan(f[i - 1].head.dx), reason: 'leftward');
      expect(f[i].head.dx, f[i].head.dx.roundToDouble());
    }
    // A step straight down combs nothing (further, it would swing round).
    final n = f.length;
    pull(const Offset(200, 356), const Offset(200, 356 + Rake.steerOver - 2));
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

  test('on sand its furrows are grooves that keep far longer', () {
    rake = Rake(litter, sandAt: (p) => p.dx < 230);
    rake.start(const Offset(260, 356), now);
    pull(const Offset(260, 356), const Offset(200, 356));
    final f = rake.furrows;
    expect(f.where((p) => p.sand), isNotEmpty);
    expect(f.where((p) => !p.sand), isNotEmpty);
    for (final p in f) {
      expect(p.marks, hasLength(Rake.tines.length));
      expect(p.sand, p.marks.any((m) => m.sand));
    }
    expect(Rake.sandHold, greaterThan(Rake.furrowLife));
    expect(Rake.furrowDepth(Rake.furrowLife, sand: true), 1);
    expect(Rake.furrowDepth(Rake.sandLife, sand: true), 0);
    // Pulling sideways, a groove's shaded wall is the row above it.
    expect(Rake.wallOf(Rake.left), const Offset(0, -1));
    expect(Rake.wallOf(Rake.right), const Offset(0, -1));
    expect(Rake.wallOf(Rake.down), const Offset(-1, 0));
    rake.fluff(now + Rake.furrowLife);
    expect(rake.furrows, isNotEmpty);
    expect(rake.furrows.every((p) => p.sand), isTrue);
    rake.fluff(now + Rake.sandLife);
    expect(rake.furrows, isEmpty);
  });

  test('it combs only where it may', () {
    rake = Rake(litter, combs: (p) => p.dx > 230);
    rake.start(const Offset(260, 356), now);
    pull(const Offset(260, 356), const Offset(200, 356));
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
      settle();
      expect(rake.head, Offset(x, 600 - Rake.lift), reason: 'trails above');
      rake.start(Offset(x, 600), now);
      pull(Offset(x, 600), Offset(x, 560));
      expect(rake.direction, Rake.up);
      settle();
      expect(rake.head, Offset(x, 560 + Rake.lift), reason: 'trails below');
    });

    test('pulls down a plot pull its litter to the front', () {
      // Its litter spreads across the plot: a pull down each part of it.
      for (var cx = plot.patch.left + 6; cx < plot.patch.right; cx += 12) {
        final start = Offset(cx, plot.patch.top - 20);
        rake.start(start, now);
        pull(start, Offset(cx, MossEdges.front + Rake.lift + 4));
        rake.release();
      }
      expect(on(plot), isEmpty);
      final front = [
        for (final d in litter.pieces)
          if (MossEdges.front - d.at.dy <= Litter.edgeKeep + 1) d,
      ];
      expect(front.length, greaterThanOrEqualTo(perPlot));
    });

    test('it only catches what\'s in its column', () {
      final cx = plot.patch.right + Rake.reach + inset + 6;
      rake.start(Offset(cx, plot.patch.top - 20), now);
      pull(Offset(cx, plot.patch.top - 20), Offset(cx, 700));
      expect(on(plot), hasLength(perPlot));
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

    test('its furrows run up and down, combed beside its head', () {
      rake.start(const Offset(200, 460), now);
      pull(const Offset(200, 460), const Offset(200, 520));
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
      const start = Offset(260, 486);
      rake.start(start, now);
      pull(start, const Offset(200, 560));
      expect(rake.direction, Rake.downLeft);
      settle();
      final h = rake.head!;
      const lean = Rake.lift / math.sqrt2;
      expect(h.dx, closeTo(200 + lean, 1e-6));
      expect(h.dy, closeTo(560 - lean, 1e-6));
    });

    test('it catches what\'s on its line and pulls it into a corner', () {
      // From the middle of the jar to past its front left corner, through
      // a plot's litter: what it meets on its way goes with it. Litter on
      // a far plot too, so this plot's isn't the whole pile (which a
      // stroke would sweep off rather than pull).
      final far = bed.plots.reduce(
        (a, b) => (b.foot - plot.foot).distance > (a.foot - plot.foot).distance
            ? b
            : a,
      );
      litter = littered([plot, far]);
      rake = Rake(litter);
      final p = on(plot).first.at;
      final to = Offset(
        MossEdges.leftAt(MossEdges.front) - 30,
        MossEdges.front + 30,
      );
      final way = (to - p) / (to - p).distance;
      final from = p - way * 30;
      final near = [
        for (final d in on(plot))
          if (_offLine(d.at, from, way) <= Rake.reach / 2) d.id,
      ];
      expect(near, isNotEmpty);
      rake.start(from, now);
      pull(from, to);
      expect(rake.direction, Rake.directionOf(to - from));
      expect(Rake.isDiagonal(rake.direction), isTrue);
      for (final id in near) {
        final p = litter.piece(id)!.at;
        expect(MossEdges.front - p.dy, lessThanOrEqualTo(Litter.edgeKeep + 1));
        expect(byLeftSide(p), isTrue, reason: 'in the corner');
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
  });

  group('drag', () {
    test('a heap pulled fast drags the head behind, and it catches up '
        'when the finger stops', () {
      final start = Offset(plot.patch.right + 20, row);
      rake.start(start, now);
      pull(start, Offset(plot.patch.left, row), speed: 200);
      expect(rake.held, isNotEmpty);
      expect(rake.drag, greaterThan(0.5));
      expect(rake.drag, lessThanOrEqualTo(Rake.dragMost));
      final before = rake.head!;
      settle();
      expect(rake.drag, 0);
      expect(rake.head!.dx, lessThan(before.dx), reason: 'caught up, left');
    });

    test('combing bare moss, it doesn\'t drag', () {
      const start = Offset(200, 470);
      rake.start(start, now);
      pull(start, start - const Offset(30, 0), speed: 200);
      if (rake.held.isEmpty) expect(rake.drag, 0);
    });
  });

  group('piling', () {
    /// Three pieces scattered a little up and down, on the open moss.
    Litter scattered() {
      final l = Litter(random: math.Random(1));
      for (final (x, y) in const [
        (150.0, 444.0),
        (175.0, 456.0),
        (200.0, 450.0),
      ]) {
        l.add((kind: 'leaf', at: Offset(x, y), look: 0, flip: false));
      }
      return l;
    }

    test('pulled together, they draw in to the middle and make a pile', () {
      litter = scattered();
      rake = Rake(litter);
      expect(litter.pile, isNull, reason: 'scattered');
      rake.start(const Offset(230, 450), now);
      final steps = pull(const Offset(230, 450), const Offset(120, 450));
      expect(steps.every((s) => s.swept.isEmpty), isTrue);
      expect(rake.held, hasLength(3));
      expect(litter.pile, hasLength(3));
      final mid = Litter.pileMiddle(litter.pieces);
      for (final d in litter.pieces) {
        expect((d.at.dy - 450).abs(), lessThan(2), reason: 'drawn in');
        expect((d.at - mid).distance, lessThanOrEqualTo(Litter.pileReach));
      }
    });

    test('the stroke that piles them doesn\'t sweep; the next one sweeps the '
        'whole pile its way', () {
      litter = scattered();
      rake = Rake(litter);
      rake.start(const Offset(230, 450), now);
      pull(const Offset(230, 450), const Offset(120, 450));
      settle();
      rake.release();
      expect(litter.pile, isNotNull);
      final mid = Litter.pileMiddle(litter.pieces);
      // A fresh stroke down through it.
      // Its head trails [Rake.lift] behind the finger: it starts 30 above.
      final from = mid - const Offset(0, 30 - Rake.lift);
      rake.start(from, now);
      final steps = pull(from, from + const Offset(0, 40));
      final swept = steps.where((s) => s.swept.isNotEmpty).toList();
      expect(swept, hasLength(1));
      expect(swept.single.swept, hasLength(3));
      expect(swept.single.way!.dx, closeTo(0, 1e-9));
      expect(swept.single.way!.dy, closeTo(1, 1e-9));
      expect(litter.pieces, isEmpty);
      expect(rake.held, isEmpty);
    });

    test('the pile is flung the way the finger goes, at any angle', () {
      litter = scattered();
      rake = Rake(litter);
      rake.start(const Offset(230, 450), now);
      pull(const Offset(230, 450), const Offset(120, 450));
      settle();
      rake.release();
      final mid = Litter.pileMiddle(litter.pieces);
      // Down toward the front and a little left, between the rake's ways.
      final way = const Offset(-1, 3) / const Offset(-1, 3).distance;
      final from = mid - way * 24;
      rake.start(from, now);
      final steps = pull(from, from + way * 50);
      final swept = steps.firstWhere((s) => s.swept.isNotEmpty);
      expect(swept.way!.dx, closeTo(way.dx, 0.01));
      expect(swept.way!.dy, closeTo(way.dy, 0.01));
    });

    test('a wobbly flick corner to corner still reads true, and a turn '
        'is followed', () {
      // Up and to the right, between the rake's ways, each touch report
      // a pixel and a half off to one side then the other.
      final way = const Offset(1, 3) / const Offset(1, 3).distance;
      final across = Offset(-way.dy, way.dx);
      const from = Offset(150, 500);
      rake.start(from, now);
      for (var i = 1; i <= 12; i++) {
        now += 1 / 60;
        rake.move(
          from - way * (i * 4.0) + across * (i.isEven ? 0.75 : -0.75),
          now,
        );
        if (i < 8) continue;
        final off = rake.flingWay.dx * across.dx + rake.flingWay.dy * across.dy;
        expect(off.abs(), lessThan(0.06), reason: 'within a few degrees');
      }
      // Swinging round to straight up, it's read as up once the finger
      // has gone [Rake.flingOver] that way.
      final turn = from - way * 48;
      for (var d = 4.0; d <= Rake.flingOver + 4; d += 4) {
        now += 1 / 60;
        rake.move(turn - Offset(0, d), now);
      }
      expect(rake.flingWay.dx, closeTo(0, 0.01));
      expect(rake.flingWay.dy, closeTo(-1, 0.01));
    });

    test('a few pieces apart are no pile', () {
      litter = scattered();
      expect(litter.pile, isNull);
      expect(litter.sweep(), isEmpty, reason: 'only a pile goes');
      expect(Litter(random: math.Random(1)).pile, isNull, reason: 'none');
    });

    test('one or two clippings are a pile, and sweep off', () {
      final one = Litter(random: math.Random(1))
        ..add((kind: 'leaf', at: const Offset(150, 450), look: 0, flip: false));
      expect(one.pile, hasLength(1));
      expect(one.sweep(), hasLength(1));
      expect(one.pieces, isEmpty);

      final apart = Litter(random: math.Random(1))
        ..add((kind: 'leaf', at: const Offset(120, 450), look: 0, flip: false))
        ..add((kind: 'twig', at: const Offset(180, 450), look: 0, flip: false));
      expect(apart.pile, isNull, reason: 'two apart: bring them together');
      final two = Litter(random: math.Random(1))
        ..add((kind: 'leaf', at: const Offset(150, 450), look: 0, flip: false))
        ..add((kind: 'twig', at: const Offset(152, 450), look: 0, flip: false));
      expect(two.pile, hasLength(2));
      expect(two.sweep(), hasLength(2));
      expect(two.pieces, isEmpty);
    });
  });
}

/// How far [p] lies from the line through [from] going [way] (a unit step).
double _offLine(Offset p, Offset from, Offset way) {
  final d = p - from;
  return (d.dx * -way.dy + d.dy * way.dx).abs();
}
