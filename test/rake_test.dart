import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/rake.dart';
import 'package:little_critters/world/terrarium_map.dart';

void main() {
  final bed = TerrariumMap.lodge.bed;
  final plot = bed.plot('r3c2');
  final row = plot.foot.dy;

  late Litter litter;
  late Rake rake;
  late double now;

  setUp(() {
    litter = Litter(bed);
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
    final steps = pull(start, Offset(10, row));
    expect(rake.facing, -1, reason: 'pulling left');
    expect(rake.head, Offset(10 + Rake.lift, row));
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

  test('what it carries goes up or down with it', () {
    final start = Offset(plot.patch.right + 20, row);
    rake.start(start, now);
    pull(start, Offset(plot.patch.left - 4, row));
    expect(rake.held, isNotEmpty);
    pull(
      Offset(plot.patch.left - 4, row),
      Offset(plot.patch.left - 4, row + 30),
    );
    for (final id in rake.held) {
      final d = litter.piece(id)!;
      expect((d.at.dy - rake.head!.dy).abs(), lessThanOrEqualTo(Rake.reach));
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
    expect(rake.facing, -1);
    expect(rake.held, hasLength(held));
    pull(rake.finger!, rake.finger!.translate(4, 0));
    expect(rake.facing, 1);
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
    // Moving straight down combs nothing.
    final n = f.length;
    pull(const Offset(200, 600), const Offset(200, 620));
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
    expect(rake.facing, -1);
  });

  group('up and down', () {
    final x = plot.foot.dx;

    test('a first move up or down sets it pulling that way', () {
      rake.start(Offset(x, 560), now);
      pull(Offset(x, 560), Offset(x, 600));
      expect(rake.vertical, isTrue);
      expect(rake.facing, 1, reason: 'pulling down');
      expect(rake.way, const Offset(0, 1));
      expect(rake.head, Offset(x, 600 - Rake.lift), reason: 'trails above');
      rake.start(Offset(x, 600), now);
      pull(Offset(x, 600), Offset(x, 560));
      expect(rake.vertical, isTrue);
      expect(rake.facing, -1, reason: 'pulling up');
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

    test('what it carries goes sideways with it', () {
      final start = Offset(x, plot.patch.top - 20);
      rake.start(start, now);
      pull(start, Offset(x, plot.patch.bottom + 4 + Rake.lift));
      expect(rake.held, isNotEmpty);
      final at = rake.finger!;
      pull(at, at.translate(30, 0));
      expect(rake.vertical, isTrue, reason: 'it keeps its way');
      for (final id in rake.held) {
        final d = litter.piece(id)!;
        expect((d.at.dx - rake.head!.dx).abs(), lessThanOrEqualTo(Rake.reach));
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
      expect(f.every((p) => p.vertical), isTrue);
      for (var i = 1; i < f.length; i++) {
        expect(f[i].head.dy, greaterThan(f[i - 1].head.dy));
      }
      expect(
        Rake.tineAt(const Offset(200, 600), 3, vertical: true),
        const Offset(203, 600),
      );
      expect(
        Rake.tineAt(const Offset(200, 600), 3, vertical: false),
        const Offset(200, 603),
      );
    });
  });
}
