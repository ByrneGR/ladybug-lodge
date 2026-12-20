import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/move_in.dart';

/// The carpenter ants moving a light thing in, like movers.
void main() {
  MoveIn move({bool fromLeft = true}) {
    final (floor, rim) = fromLeft
        ? (const Offset(-13, 640), const Offset(13, 552))
        : (const Offset(365, 640), const Offset(339, 552));
    return MoveIn(
      way: [rim, Offset(fromLeft ? 60 : 292, 540), const Offset(176, 500)],
      floor: floor,
      rim: rim,
      offRow: 1000,
      fromLeft: fromLeft,
    );
  }

  test('they run in, hop up, carry it over, set it down and scamper off', () {
    for (final fromLeft in [true, false]) {
      final m = move(fromLeft: fromLeft);
      final seen = <MovePhase>[];
      double? lastLift;
      while (!m.gone) {
        if (seen.isEmpty || seen.last != m.phase) seen.add(m.phase);
        final load = m.load;
        expect(load == null, m.delivered);
        if (m.phase == MovePhase.setDown) {
          // Lowered, never raised again.
          expect(load!.lift, lessThanOrEqualTo(lastLift ?? double.infinity));
          lastLift = load.lift;
        }
        m.update(1 / 30);
      }
      seen.add(m.phase);
      expect(seen, MovePhase.values);
      // Set down with its foot on its plot.
      final down = move(fromLeft: fromLeft);
      while (down.phase != MovePhase.cheer) {
        down.update(1 / 60);
      }
      expect(down.delivered, isTrue);
      // Off the screen's bottom when they set off and when they're gone.
      expect(move(fromLeft: fromLeft).pose(1).at.dy, 1000);
      expect(m.pose(0).at.dy, 1000);
      expect(m.pose(1).at.dy, 1000);
    }
  });

  test('it reaches its plot, between them', () {
    final m = move();
    while (m.phase != MovePhase.setDown) {
      m.update(1 / 60);
    }
    final load = m.load!;
    expect((load.at - const Offset(176, 500)).distance, lessThan(1.5));
    final (randy, chip) = (m.pose(0), m.pose(1));
    expect(randy.at.dx, greaterThan(load.at.dx));
    expect(chip.at.dx, lessThan(load.at.dx));
    // It sorts behind them both, so their hands hold its bottom.
    expect(load.sortY, lessThan(randy.sortY));
    expect(load.sortY, lessThan(chip.sortY));
  });

  test('scampering off is quicker than carrying it in', () {
    final m = move();
    while (m.phase != MovePhase.cheer) {
      m.update(1 / 60);
    }
    final setDown = m.deliveredIn;
    var after = 0.0;
    while (!m.gone) {
      m.update(1 / 60);
      after += 1 / 60;
    }
    expect(after, lessThan(setDown * 0.6));
  });

  test('they come in slowly, the load sagging each step, and dash off', () {
    final m = move();
    expect(m.carryPace, lessThan(m.scamperPace / 3));
    expect(m.runPace, lessThan(m.dashPace / 2));
    // It bobs on their hands, carried in.
    for (final phase in [MovePhase.runIn, MovePhase.carry]) {
      final m = move();
      while (m.phase != phase) {
        m.update(1 / 60);
      }
      final lifts = <double>{};
      while (m.phase == phase) {
        lifts.add(m.load!.lift.roundToDouble());
        m.update(1 / 60);
      }
      expect(lifts.length, greaterThan(1), reason: '$phase');
    }
    // Chip wipes his brow once it's down.
    final c = move();
    while (c.phase != MovePhase.cheer) {
      c.update(1 / 60);
    }
    expect(c.pose(1).frame, 'phew');
    expect(c.pose(0).frame, 'happy');
  });

  test('their legs keep up scampering off, not blurring', () {
    for (final i in [0, 1]) {
      final s = move();
      while (s.phase != MovePhase.scamper) {
        s.update(1 / 120);
      }
      var changes = 0;
      var time = 0.0;
      var last = s.pose(i).frame;
      while (s.phase == MovePhase.scamper) {
        s.update(1 / 120);
        time += 1 / 120;
        final frame = s.pose(i).frame;
        if (frame != last) changes++;
        last = frame;
      }
      expect(changes / time, lessThan(28));
    }
  });

  test('scampering off, Chip goes first, they get going and never jump', () {
    final m = move();
    while (m.phase != MovePhase.scamper) {
      m.update(1 / 120);
    }
    final setOff = [m.pose(0).at, m.pose(1).at];
    m.update(MoveIn.followAfter * 0.8);
    // Chip's off; Randy's still waiting his turn.
    expect(m.pose(1).at, isNot(setOff[1]));
    expect(m.pose(0).at, setOff[0]);
    // Slow at first, getting going.
    final early = (m.pose(1).at - setOff[1]).distance;
    expect(early, lessThan(m.scamperPace * MoveIn.followAfter * 0.5));
    final last = [m.pose(0), m.pose(1)];
    var dashed = false;
    while (m.phase == MovePhase.scamper) {
      m.update(1 / 120);
      for (final i in [0, 1]) {
        final p = m.pose(i);
        // Never further than a sprint's step (and a hop's fall) a frame.
        final drawn = p.at.translate(0, -p.lift);
        final was = last[i].at.translate(0, -last[i].lift);
        expect((drawn - was).distance, lessThan(5), reason: p.frame);
        if (p.frame.startsWith('dash')) dashed = true;
        last[i] = p;
      }
    }
    // Off down the floor toward us, arms pumping.
    expect(dashed, isTrue);
  });
}
