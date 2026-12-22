import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/bed_covers.dart';
import 'package:little_critters/scene/bed_pulse.dart';
import 'package:little_critters/scene/thing_sprite.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/nap_effects.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';
import 'package:little_critters/world/tuck_in.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 19, 9);

/// Tucking a bug in (`docs/tuck-in-plan.md`): sleepy, it waits by its bed;
/// the covers come back, it climbs in, they come up, it sleeps and fills a
/// block of Cozy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bed = testContent.thing('bed')!;

  TuckIn tuck({bool gentle = false}) => TuckIn(
    from: const Offset(100, 200),
    bedFoot: const Offset(140, 210),
    climbOn: const Offset(140, 198),
    climbTo: const Offset(140, 188),
    lying: const Offset(140, 214),
    napTime: const Duration(minutes: 1),
    sleepyTime: const Duration(minutes: 5),
    gentle: gentle,
  );

  /// Runs [t] for [seconds] in frames.
  void run(TuckIn t, double seconds) {
    for (var s = 0.0; s < seconds; s += 1 / 30) {
      t.update(1 / 30);
    }
  }

  List<TuckEvent> events(TuckIn t) => [
    for (var e = t.takeEvent(); e != null; e = t.takeEvent()) e,
  ];

  /// Pulls the covers [rows] art pixels and lets go.
  void pull(TuckIn t, double rows) {
    expect(t.grab(), isTrue);
    t
      ..drag(rows)
      ..release();
  }

  group('a tuck-in', () {
    test('waits sleepy by the bed, its covers up', () {
      final t = tuck();
      expect(events(t), [TuckEvent.sleepy]);
      expect(t.phase, TuckPhase.sleepy);
      expect(t.cover, 0);
      expect(t.feet, const Offset(100, 200));
      expect(t.lift, 0);
      expect(t.grabbable, isTrue);
    });

    test('covers let go short slide back; past halfway they open', () {
      final t = tuck()..takeEvent();
      pull(t, TuckIn.swipe * 0.3);
      run(t, 1);
      expect(t.cover, 0);
      expect(t.phase, TuckPhase.sleepy);
      pull(t, TuckIn.swipe * 0.6);
      run(t, 0.3);
      expect(events(t), [TuckEvent.opened]);
      expect(t.phase, TuckPhase.climbing);
      expect(t.cover, 1);
    });

    test('they never go up past where they are, pulling back', () {
      final t = tuck();
      expect(t.grab(), isTrue);
      t.drag(-50);
      expect(t.cover, 0);
    });

    test('it climbs in, then waits for the covers to come up', () {
      final t = tuck()..takeEvent();
      pull(t, TuckIn.swipe);
      run(t, 0.2);
      // Hopping on: drawn over the mattress, sorting in front of the bed.
      run(t, TuckIn.climbDelay + TuckIn.hopTime + 0.1);
      expect(t.onBed, isTrue);
      expect(t.at.dy, 211);
      expect(t.lift, greaterThan(0));
      run(t, 2);
      expect(events(t), [TuckEvent.opened, TuckEvent.inBed]);
      expect(t.phase, TuckPhase.inBed);
      expect(t.lyingDown, isTrue);
      expect(t.feet, const Offset(140, 214));
      expect(t.pose, CritterPose.front);
      // Pulled up a little and let go, they slide back down.
      pull(t, -TuckIn.swipe * 0.3);
      run(t, 1);
      expect(t.cover, 1);
      expect(t.phase, TuckPhase.inBed);
    });

    test('tucked in, it falls asleep, naps and gets up', () {
      final t = tuck()..takeEvent();
      pull(t, TuckIn.swipe);
      run(t, 3);
      events(t);
      pull(t, -TuckIn.swipe);
      run(t, 0.3);
      expect(events(t), [TuckEvent.tucked]);
      expect(t.cover, 0);
      run(t, TuckIn.tuckTime);
      expect(events(t), [TuckEvent.asleep]);
      expect(t.pose, CritterPose.blink);
      // The nap runs at the garden's pace.
      t.rate = 6;
      run(t, 9);
      expect(t.phase, TuckPhase.asleep);
      run(t, 1.5);
      expect(events(t), [TuckEvent.woke]);
      run(t, TuckIn.wakeTime + 0.1);
      expect(t.done, isTrue);
      expect(t.feet, const Offset(100, 200));
      expect(t.cover, 0);
    });

    test('left sleepy long enough, it dozes off by the bed', () {
      final t = tuck()..takeEvent();
      t.rate = 60;
      run(t, 5.1);
      expect(events(t), [TuckEvent.dozed]);
      expect(t.phase, TuckPhase.dozing);
      expect(t.onBed, isFalse);
      expect(t.grabbable, isFalse);
      run(t, 1.1);
      expect(events(t), [TuckEvent.woke]);
      run(t, TuckIn.wakeTime + 0.1);
      expect(t.done, isTrue);
      expect(t.feet, const Offset(100, 200));
    });

    test('with Reduce Motion, the covers snap and it doesn\'t hop', () {
      final t = tuck(gentle: true)..takeEvent();
      pull(t, TuckIn.swipe);
      t.update(1 / 30);
      t.update(1 / 30);
      expect(t.phase, TuckPhase.inBed);
      expect(t.lyingDown, isTrue);
    });
  });

  test('the bed\'s glow fades in, breathes and ripples', () {
    expect(BedGlow.outlineAt(0), 0);
    expect(BedGlow.ringAt(0), isNull);
    final half = BedGlow.every / 2;
    expect(BedGlow.outlineAt(half), closeTo(BedGlow.outline.high, 1e-9));
    expect(BedGlow.poolAt(half), closeTo(BedGlow.pool.high, 1e-9));
    expect(BedGlow.ringAt(half + 0.3), isNotNull);
    expect(
      BedGlow.outlineAt(BedGlow.every),
      closeTo(BedGlow.outline.low, 1e-9),
    );
  });

  group('tucked in', () {
    test('the covers bounce a row past its chin, then settle', () {
      final t = tuck()
        ..grab()
        ..drag(TuckIn.swipe)
        ..release();
      while (t.phase != TuckPhase.inBed) {
        t.update(1 / 30);
      }
      t
        ..grab()
        ..drag(-TuckIn.swipe)
        ..release();
      while (t.phase != TuckPhase.tucked) {
        t.update(1 / 60);
      }
      final seen = <int>{};
      while (t.phase == TuckPhase.tucked) {
        seen.add(t.settle);
        t.update(1 / 60);
      }
      expect(seen, {0, 1});
      expect(t.settle, 0);
    });

    test('a flash, rings, hearts and stars, then over', () {
      expect(TuckMoment.flashAt(0.05), greaterThan(0.5));
      expect(TuckMoment.ringsAt(0.3), hasLength(2));
      expect(TuckMoment.heartsAt(0.5), isNotEmpty);
      expect(TuckMoment.starsAt(0.5), isNotEmpty);
      final end = TuckMoment.length;
      expect(end, lessThan(2.5));
      expect(TuckMoment.flashAt(end), 0);
      expect(TuckMoment.ringsAt(end), isEmpty);
      expect(TuckMoment.heartsAt(end), isEmpty);
      expect(TuckMoment.starsAt(end), isEmpty);
      // Hearts rise as they go.
      final early = TuckMoment.heartsAt(0.2).first.dy;
      final later = TuckMoment.heartsAt(0.6).first.dy;
      expect(later, lessThan(early));
    });

    test('the bed throbs a few beats, buzzing, softer each, then holds', () {
      final first = BedPulse.at(BedPulse.beatFor / 2)!;
      final last = BedPulse.at(
        BedPulse.beats.last.start + BedPulse.beatFor / 2,
      )!;
      expect(first.grow, greaterThan(last.grow));
      expect(first.grow, greaterThan(0));
      expect(BedPulse.at(0.01)!.dx, isNot(BedPulse.at(0.05)!.dx));
      expect(BedPulse.at(BedPulse.length), isNull);
      expect(BedPulse.length, lessThan(TuckIn.tuckTime));
    });

    test('asleep, zs keep drifting up; with Reduce Motion one holds still', () {
      for (var t = 2.0; t < 20; t += 0.7) {
        final zs = SleepZs.at(t);
        expect(zs, isNotEmpty, reason: 'at $t');
        expect(zs.length, lessThanOrEqualTo(3));
      }
      expect(SleepZs.at(0), isEmpty);
      expect(SleepZs.at(5, still: true), hasLength(1));
      expect(
        SleepZs.at(9, still: true).single,
        SleepZs.at(1, still: true).single,
      );
    });

    /// [t] tucked in and fallen asleep.
    TuckIn asleep({bool gentle = false}) {
      final t = tuck(gentle: gentle);
      pull(t, TuckIn.swipe);
      run(t, 3);
      pull(t, -TuckIn.swipe);
      while (t.phase != TuckPhase.asleep) {
        t.update(1 / 30);
      }
      return t;
    }

    test('asleep, it lies still with its eyes shut', () {
      for (final gentle in [false, true]) {
        final t = asleep(gentle: gentle);
        for (var s = 0.0; s < 15; s += 1 / 30) {
          expect(t.settle, 0);
          expect(t.pose, CritterPose.blink);
          t.update(1 / 30);
        }
        expect(t.phase, TuckPhase.asleep);
      }
    });
  });

  group('a nap', () {
    final n = Nursling(
      'ladybug',
      stage: 1,
      checkedAt: arrived,
      arrivedAt: arrived,
    );

    test('fills Cozy, then it rests before the next, and is saved', () {
      final napped = n.napped(arrived, Stat.cozy);
      expect(napped.stats.blocks(Stat.cozy), 2);
      expect(napped.napRested(arrived, bed.rest), isFalse);
      expect(
        napped.napRestLeft(arrived.add(const Duration(minutes: 1)), bed.rest),
        bed.rest - const Duration(minutes: 1),
      );
      expect(napped.napRested(arrived.add(bed.rest), bed.rest), isTrue);
      final read = Nursery.fromJson(Nursery([napped]).toJson())!
          .critters
          .single;
      expect(read.nappedAt, arrived);
      expect(read.stats.blocks(Stat.cozy), 2);
    });

    test('dozing by the bed fills half a block', () {
      final dozed = n.napped(arrived, Stat.cozy, amount: Nursling.dozeShare);
      expect(dozed.stats.blocks(Stat.cozy), 1);
      expect(
        dozed.napped(arrived, Stat.cozy, amount: 0.5).stats.blocks(Stat.cozy),
        2,
      );
    });

    test('the card says where its nap is', () {
      String note({TuckPhase? phase, Nursling? of}) => statNote(
        Stat.cozy,
        of ?? n,
        null,
        testContent.things,
        arrived,
        have: [bed],
        bed: bed,
        napping: phase,
      );
      expect(note(phase: TuckPhase.sleepy), 'Sleepy · Tuck it in');
      expect(note(phase: TuckPhase.inBed), 'In bed · Pull the covers up');
      expect(note(phase: TuckPhase.asleep), 'Fast asleep');
      expect(note(), 'Ready for a nap');
      expect(note(of: n.napped(arrived, Stat.cozy)), 'Naps again in 2h');
    });
  });

  group('in the jar', () {
    late FakeClock clock;

    TerrariumGame jar() {
      clock = FakeClock(arrived);
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        things: [Thing('bed', plot: 'r3c1')],
        nursery: Nursery([
          Nursling(
            'ladybug',
            stage: 1,
            fedUntil: arrived.add(const Duration(hours: 4)),
            checkedAt: arrived,
            arrivedAt: arrived.subtract(const Duration(hours: 1)),
          ),
        ]),
        now: clock.call,
        random: math.Random(3),
      );
    }

    /// Steps the game until [done], at most [seconds].
    void until(
      TerrariumGame game,
      bool Function() done, {
      double seconds = 30,
    }) {
      for (var s = 0.0; s < seconds && !done(); s += 1 / 30) {
        game.update(1 / 30);
      }
    }

    testWithGame<TerrariumGame>(
      'the covers are swiped on the bed itself, with the view left as it is',
      jar,
      (game) async {
        await game.ready();
        final fit = game.fit!;
        await game.grow();
        until(game, () => game.tuckIn != null);
        final t = game.tuckIn!;
        until(game, () => t.phase == TuckPhase.sleepy);
        final bed = game.bed!.topLeft & game.bed!.kind.size;
        // Far from the bed, a drag doesn't take them.
        expect(
          game.tuckStart(fit.toScreen(bed.center + const Offset(0, 200))),
          isFalse,
        );
        final at = fit.toScreen(bed.center);
        expect(game.bedAtScreen(at), isTrue);
        expect(game.tuckStart(at), isTrue);
        game.tuckMove(at + Offset(0, TuckIn.swipe * fit.zoom));
        expect(t.cover, closeTo(1, 1e-6));
        game.tuckEnd();
        expect(identical(game.fit, fit), isTrue, reason: 'no zoom');
      },
    );

    testWithGame<TerrariumGame>(
      'a sleepy bug goes to the bed, is tucked in and fills a block of Cozy',
      jar,
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final events = <TuckEvent>[];
        game.onTuck = (_, e) => events.add(e);
        Stat? filled;
        game.onStatFilled = (_, s) => filled = s;
        expect(game.bed, isNull, reason: 'no one napping yet');
        expect(game.bedOf(c)!.kind, bed);
        expect(game.bedOf(c)!.thing.owner, 0, reason: 'given to the bug');
        await game.grow();
        expect(game.sleeper, c);
        expect(game.bed, game.bedOf(c));
        until(game, () => game.tuckIn != null);
        final t = game.tuckIn!;
        game.update(1 / 30);
        expect(events, [TuckEvent.sleepy]);
        // The bed's covers come off, and the quilt is drawn over it.
        expect(game.bed!.covered, isTrue);
        expect(game.world.children.whereType<BedCovers>(), hasLength(1));
        expect(game.world.children.whereType<NapEffects>(), hasLength(1));
        // It glows to be swiped, but not while a finger's on it.
        expect(game.bed!.beckoning, isTrue);
        // Pulled back, it climbs in; pulled up, it sleeps.
        expect(t.grab(), isTrue);
        game.update(1 / 30);
        expect(game.bed!.beckoning, isFalse);
        t
          ..drag(TuckIn.swipe)
          ..release();
        until(game, () => t.phase == TuckPhase.inBed);
        expect(c.wander.tuck!.lyingDown, isTrue);
        // Lying, its body (its lying frame, lit beside its face) runs from
        // its chin down the mattress, and its feet poke out past the
        // mattress's front, a row from it at most (under the folded quilt).
        final front = t.climbOn.dy - c.y;
        expect(c.lyingSlot, isNotNull);
        expect(
          c.lyingSlot!.cell,
          c.stage.cellOf(Facing.right, CritterPose.lying),
        );
        expect(c.lyingBody.top, c.headPart.bottom);
        expect(c.lyingBody.height, CritterSprite.lyingRows);
        expect(c.lyingFeet.top, front + CritterSprite.feetPast);
        expect(c.lyingFeet.top, lessThanOrEqualTo(c.lyingBody.bottom + 1));
        expect(c.feetPart.bottom, c.stage.footFacing(Facing.right).dy);
        final bedLeft = game.bed!.topLeft.dx - c.x;
        expect(c.lyingFeet.left, greaterThanOrEqualTo(bedLeft));
        expect(
          c.lyingFeet.right,
          lessThanOrEqualTo(bedLeft + game.bed!.kind.size.width),
        );
        expect(game.bed!.beckoning, isTrue, reason: 'calls for the swipe up');
        expect(t.grab(), isTrue);
        t
          ..drag(-TuckIn.swipe)
          ..release();
        // Tucked in, the bed and the bug in it pulse together, then hold.
        until(game, () => t.phase == TuckPhase.tucked);
        game.update(1 / 30);
        expect(game.bed!.shake, isNotNull);
        expect(c.bedShake, same(game.bed!.shake));
        until(game, () => t.phaseTime > BedPulse.length);
        game.update(1 / 30);
        expect(game.bed!.shake, isNull);
        expect(c.bedShake, isNull);
        until(game, () => t.phase == TuckPhase.asleep);
        game.update(1 / 30);
        expect(filled, Stat.cozy);
        final n = game.nurslingOf(c)!;
        expect(n.stats.blocks(Stat.cozy), 2);
        expect(n.nappedAt, isNotNull);
        // Asleep, nobody can take it off to play.
        expect(c.canGrow, isFalse);
        // It wakes, gets out, and the bed's made up again.
        t.wake();
        until(game, () => game.sleeper == null);
        game.update(1 / 30);
        expect(game.bed, isNull);
        expect(game.bedOf(c)!.covered, isFalse);
        expect(game.bedOf(c)!.beckoning, isFalse);
        expect(game.world.children.whereType<BedCovers>(), isEmpty);
        expect(game.world.children.whereType<NapEffects>(), isEmpty);
        expect(c.lyingSlot, isNull, reason: 'up, it shows one frame');
        // Rested, it won't come back for a while.
        await game.grow();
        expect(game.sleeper, isNull);
      },
    );
  });
}
