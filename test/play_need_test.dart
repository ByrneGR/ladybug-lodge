import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/bounce_combo.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/tap_hint.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/bounce.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/things.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, kindOf;

final arrived = DateTime.utc(2026, 12, 13, 9);

/// A bug's stats, and the trampoline that fills its Happy
/// (`docs/play-need-plan.md`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ladybug = testContent.critter('ladybug');
  final trampoline = testContent.thing('trampoline')!;

  Nursling baby({
    Duration fedFor = Duration.zero,
    Stats stats = const Stats(),
    DateTime? jumpedAt,
  }) => Nursling(
    'ladybug',
    stage: 1,
    fedFor: fedFor,
    fedUntil: arrived.add(const Duration(hours: 4)),
    checkedAt: arrived,
    arrivedAt: arrived.subtract(const Duration(hours: 1)),
    stats: stats,
    jumpedAt: jumpedAt,
  );

  group('stats', () {
    test('a new kid starts low, and they only fill, up to the most', () {
      const s = Stats();
      for (final stat in Stat.values) {
        expect(s.blocks(stat), 1);
      }
      expect(s.adding(Stat.happy, 1).blocks(Stat.happy), 2);
      expect(s.adding(Stat.happy, -3).of(Stat.happy), Stats.start);
      expect(s.adding(Stat.happy, 99).full(Stat.happy), isTrue);
      expect(s.adding(Stat.happy, 0.5).blocks(Stat.happy), 1);
    });

    test('read back as saved; what can\'t be read starts over', () {
      const s = Stats(happy: 2.5, cozy: 3);
      final back = Stats.fromJson(s.toJson());
      expect(back.of(Stat.happy), 2.5);
      expect(back.of(Stat.cozy), 3);
      expect(Stats.fromJson('junk').of(Stat.happy), Stats.start);
      expect(() => Stats.needsFromJson({'grumpy': 2}), throwsFormatException);
    });

    test('the baby needs Happy 2 to grow up', () {
      // One game of ball in the first session is enough, so the return is
      // the payoff, not a chore (`docs/pacing-plan.md`).
      expect(ladybug.stages[1].needs, {Stat.happy: 2});
      // Fed long enough but not happy enough: it waits.
      final fed = baby(fedFor: const Duration(hours: 5));
      expect(fed.stageIn(ladybug), 1);
      expect(fed.readyToGrow(ladybug), isFalse);
      // A block short.
      expect(fed.needsIn(ladybug), {Stat.happy: 1});
      expect(bugNote(ladybug, fed, arrived), 'Fed · Needs to be happier');
      final happy = baby(
        fedFor: const Duration(hours: 5),
        stats: const Stats(happy: 2),
      );
      // Happy enough: it's ready, and grows up when it's tapped.
      expect(happy.stageIn(ladybug), 1);
      expect(happy.readyToGrow(ladybug), isTrue);
      expect(bugNote(ladybug, happy, arrived), 'Ready to grow!');
      expect(happy.grownUp(ladybug).stageIn(ladybug), 2);
    });
  });

  group('a nursling\'s goes', () {
    test('it rests between goes, and its stats and last go are saved', () {
      final n = baby().jumped(arrived, Stat.happy);
      expect(n.stats.blocks(Stat.happy), 2);
      expect(n.rested(arrived, trampoline.rest), isFalse);
      expect(n.restLeft(arrived, trampoline.rest), trampoline.rest);
      expect(n.rested(arrived.add(trampoline.rest), trampoline.rest), isTrue);
      final back = Nursery.fromJson(Nursery([n]).toJson())!.critters.single;
      expect(back.stats.of(Stat.happy), 2);
      expect(back.jumpedAt, arrived);
    });

    test('away, half its goes count, at most a block a day', () {
      final rest = trampoline.rest;
      final n = baby();
      // Two goes' time away: one counts, half a block.
      final short = n.playedAway(
        arrived,
        arrived.add(rest * 2),
        Stat.happy,
        rest,
      );
      expect(
        short.stats.of(Stat.happy),
        closeTo(1 + 2 * Nursling.awayShare, 1e-9),
      );
      expect(short.jumpedAt, arrived.add(rest * 2));
      // A day away is a block, however many goes it had (a day's worth of
      // half goes is far more).
      final day = n.playedAway(
        arrived,
        arrived.add(const Duration(days: 1)),
        Stat.happy,
        rest,
      );
      expect(day.stats.of(Stat.happy), closeTo(2, 1e-9));
      // Nothing counts twice.
      final again = day.playedAway(
        arrived,
        arrived.add(const Duration(days: 1)),
        Stat.happy,
        rest,
      );
      expect(again.stats.of(Stat.happy), day.stats.of(Stat.happy));
    });
  });

  group('the trampoline', () {
    test('is a thing that fills Happy, bought with dew', () {
      expect(trampoline.fills, Stat.happy);
      expect(trampoline.frames.take(2), ['rest', 'sag']);
      expect(trampoline.price, 30, reason: 'the first steps pay for it');
      expect(trampoline.bounceHeight, greaterThan(0));
      // A go fills Happy about once a visit (`docs/pacing-plan.md`).
      expect(trampoline.rest, const Duration(hours: 1));
    });

    test('is saved with the garden, and settled off a taken plot', () {
      final g = Garden(
        const [],
        things: const [Thing('trampoline', plot: 'r3c1')],
      );
      final back = Garden.fromJson(g.toJson())!;
      expect(back.things.single.plot, 'r3c1');
      final bed = TerrariumMap.planter.bed;
      expect(
        back.settled(bed, kindOf, thingOf: testContent.thing).things,
        hasLength(1),
      );
      expect(
        Garden(
          const [],
          things: const [
            Thing('trampoline', plot: 'r3c1'),
            Thing('trampoline', plot: 'r3c1'),
            Thing('pogo', plot: 'r3c3'),
          ],
        ).settled(bed, kindOf, thingOf: testContent.thing).things,
        hasLength(1),
      );
    });
  });

  group('a bounce', () {
    const dt = 1 / 60;
    Bounce go({bool gentle = false}) => Bounce(
      from: const Offset(0, 100),
      onto: const Offset(20, 100),
      surface: 10,
      gentle: gentle,
    );

    test('hops on, bounces, sags the leaf and hops back off', () {
      final b = go();
      var sagged = false, top = 0.0;
      for (var t = 0.0; !b.done && t < 60; t += dt) {
        b.update(dt);
        sagged |= b.sag;
        if (b.onIt) top = math.max(top, b.lift);
      }
      expect(b.done, isTrue);
      expect(b.landed, Bounce.defaultBounces);
      expect(sagged, isTrue);
      expect(top, closeTo(10 - Bounce.inFront.dy + Bounce.height, 0.5));
      expect(b.at, const Offset(0, 100));
    });

    test('taps coming down send it higher, three in a row flip it', () {
      final b = go();
      var spun = false;
      var good = 0;
      var was = 0.0;
      for (var t = 0.0; !b.done && t < 60; t += dt) {
        b.update(dt);
        spun |= b.spinning;
        // Tap as it comes down, low over the leaf.
        if (b.onIt && b.lift < was && b.lift < 14) {
          if (b.tap()) {
            good++;
            if (good == Bounce.streakForFlip) {
              expect(b.flipsNext, isTrue, reason: 'the streak flips it');
            }
          }
        }
        was = b.lift;
      }
      expect(good, greaterThanOrEqualTo(Bounce.streakForFlip));
      expect(spun, isTrue);
    });

    /// Runs [b] through, tapping [late] seconds after each landing ends
    /// (just off the leaf), or on the leaf if null. Returns its events.
    List<BounceEvent> tapEach(Bounce b, {double? late}) {
      final events = <BounceEvent>[];
      var wasSag = false;
      double? offAt;
      var t = 0.0;
      for (; !b.done && t < 60; t += dt) {
        b.update(dt);
        if (late == null && b.sag && !wasSag) b.tap();
        if (late != null) {
          if (wasSag && !b.sag) offAt = t;
          if (offAt != null && t - offAt >= late) {
            b.tap();
            offAt = null;
          }
        }
        wasSag = b.sag;
        events.addAll(b.takeEvents());
      }
      return events;
    }

    test('a tap a moment late still counts, and three flip it', () {
      final b = go();
      var spun = false;
      var top = 0.0, was = 0.0, jump = 0.0;
      var wasSag = false;
      double? offAt;
      final events = <BounceEvent>[];
      for (var t = 0.0; !b.done && t < 12; t += dt) {
        b.update(dt);
        spun |= b.spinning;
        top = math.max(top, b.lift);
        if (b.onIt && !b.sag && !wasSag) {
          jump = math.max(jump, (b.lift - was).abs());
        }
        if (wasSag && !b.sag) offAt = t;
        if (offAt != null && t - offAt >= 0.08) {
          // (Not once it's hopping off after its last landing.)
          if (b.onIt) {
            expect(b.tap(), isTrue, reason: 'late, but within its grace');
          }
          offAt = null;
        }
        wasSag = b.sag;
        was = b.lift;
        events.addAll(b.takeEvents());
      }
      expect(spun, isTrue);
      expect(top, greaterThan(10 + Bounce.superHeight));
      expect(events.where((e) => e.kind == BounceEventKind.lost), isEmpty);
      // Raised mid-air, it eases up: no jump between frames.
      expect(jump, lessThan(3.5));
    });

    test('a miss once it has warmed up ends the run: a flip off the leaf to '
        'stick the landing beside it', () {
      final b = go();
      var wasSag = false, flipped = false, stuck = false;
      var top = 0.0;
      Offset? was;
      var step = 0.0;
      for (var t = 0.0; !b.done && t < 60; t += dt) {
        b.update(dt);
        // A hit each landing through the warm-up, then none.
        if (b.sag && !wasSag && b.warmingUp) b.tap();
        if (b.ending) expect(b.tap(), isFalse, reason: 'its run is over');
        wasSag = b.sag;
        if (b.spinning) {
          flipped = true;
          top = math.max(top, b.lift);
        }
        if (was != null) step = math.max(step, (b.at - was).distance);
        was = b.at;
        if (b.landing) {
          stuck = true;
          expect(b.lift, 0, reason: 'on the moss');
          expect(b.at, const Offset(0, 100), reason: 'beside the trampoline');
          expect(b.onIt, isFalse, reason: 'taps do nothing now');
        }
      }
      expect(flipped && stuck, isTrue);
      expect(b.done, isTrue);
      expect(b.best, Bounce.warmUp - 1, reason: 'its score: hits in a row');
      expect(top, greaterThan(10 + Bounce.superHeight));
      expect(step, lessThan(2), reason: 'it flies over, never jumps');
    });

    test('a miss while it warms up only costs the streak', () {
      final b = go();
      var wasSag = false;
      final events = <BounceEvent>[];
      for (var t = 0.0; !b.done && t < 60; t += dt) {
        b.update(dt);
        // Four hits (a flip and one more), one let go by, then two more.
        if (b.sag && !wasSag && b.landed != 5 && b.landed < 8) b.tap();
        wasSag = b.sag;
        if (b.landed == 6) expect(b.ending, isFalse, reason: 'it bounces on');
        events.addAll(b.takeEvents());
      }
      expect(
        events.where((e) => e.kind == BounceEventKind.lost).map((e) => e.level),
        [4, 2],
      );
      expect(b.best, 4);
      expect(b.done, isTrue, reason: 'left alone, it comes off');
    });

    test('it goes on as long as the hits do, quicker and quicker', () {
      final b = Bounce(
        from: const Offset(0, 100),
        onto: const Offset(20, 100),
        surface: 10,
        bounces: 3,
      );
      var wasSag = false;
      final landedAt = <double>[];
      for (var t = 0.0; t < 60; t += dt) {
        b.update(dt);
        if (b.sag && !wasSag) {
          landedAt.add(t);
          expect(b.tap(), isTrue);
        }
        wasSag = b.sag;
      }
      expect(b.done || b.ending, isFalse);
      expect(b.landed, greaterThan(Bounce.defaultBounces * 2));
      expect(b.streak, b.landed);
      expect(b.best, b.streak);
      // The first landings keep the beat; by the end they come faster.
      expect(landedAt[1] - landedAt[0], closeTo(Bounce.beat, 0.02));
      expect(b.tempo, greaterThan(1.4));
      expect(b.tempo, lessThanOrEqualTo(Bounce.topTempo));
      expect(Bounce.tempoAt(1000), Bounce.topTempo);
      final n = landedAt.length;
      expect(landedAt[n - 1] - landedAt[n - 2], lessThan(Bounce.beat * 0.75));
    });

    test('every three in a row is a bigger trick, up to the fourth', () {
      final b = go();
      var wasSag = false;
      final events = <BounceEvent>[];
      // The top of each trick, and whether it came back down on the leaf.
      final tops = <int, double>{};
      final onLeaf = <int>{};
      var turns = 0;
      for (var t = 0.0; b.streak < 18 && t < 60; t += dt) {
        b.update(dt);
        if (b.sag && !wasSag) {
          if (b.tricks > 0) onLeaf.add(b.tricks);
          b.tap();
        }
        wasSag = b.sag;
        if (b.spinning) {
          tops[b.tier] = math.max(tops[b.tier] ?? 0, b.lift);
          if (b.tier == 2) turns = math.max(turns, b.spun);
        }
        events.addAll(b.takeEvents());
      }
      final tricks = [
        for (final e in events)
          if (e.kind == BounceEventKind.good && e.level == 3) e.tier,
      ];
      expect(tricks, [1, 2, 3, 4, 4, 4], reason: 'as big from the fourth');
      expect(
        [
          for (final e in events)
            if (e.kind == BounceEventKind.good) e.streak,
        ],
        [for (var i = 1; i <= 18; i++) i],
        reason: 'each hit says how many in a row',
      );
      expect(onLeaf, {1, 2, 3, 4}, reason: 'it lands them and bounces on');
      expect(tops[2]!, greaterThan(tops[1]! + 3));
      expect(tops[3]!, greaterThan(tops[2]! + 3));
      expect(tops[4]!, greaterThan(tops[3]! + 3));
      expect(tops[4]!, lessThanOrEqualTo(10 + Bounce.topHeight));
      // Its second trick is on its last half turn as it comes down.
      expect(turns, Bounce.spinHalves + Bounce.spinMore - 1);
      expect(events.where((e) => e.kind == BounceEventKind.landed), isEmpty);
      expect(events.where((e) => e.kind == BounceEventKind.lost), isEmpty);
    });

    test('it drifts side to side on a steady beat, and the button that '
        'steers it back is the hit', () {
      final b = Bounce(
        from: const Offset(0, 100),
        onto: const Offset(20, 100),
        surface: 10,
        random: math.Random(4),
      );
      var wasSag = false;
      final lanes = <int>[];
      final landedAt = <double>[];
      final events = <BounceEvent>[];
      var pressed = 0;
      for (var t = 0.0; !b.done && t < 60; t += dt) {
        b.update(dt);
        if (b.sag && !wasSag) {
          lanes.add(b.lane);
          landedAt.add(t);
          expect(b.at.dx, closeTo(20 + b.lane * Bounce.laneGap, 0.01));
          expect(b.want, b.lane, reason: 'the button on its side');
          // The right button twice, then a wrong one, then none.
          if (pressed < 2) {
            expect(b.hit(b.want), isTrue);
          } else if (pressed == 2) {
            expect(b.hit(b.want == 0 ? 1 : 0), isFalse);
          }
          pressed++;
        }
        wasSag = b.sag;
        events.addAll(b.takeEvents());
      }
      expect(lanes.toSet(), {-1, 0, 1}, reason: 'it gets about');
      expect(
        events.where((e) => e.kind == BounceEventKind.beat),
        hasLength(lanes.length + 1),
        reason: 'a beat a landing, the hop on too',
      );
      for (var i = 2; i < lanes.length; i++) {
        expect(
          lanes[i] == lanes[i - 1] && lanes[i] == lanes[i - 2],
          isFalse,
          reason: 'never three landings running on one side',
        );
      }
      for (var i = 1; i < landedAt.length; i++) {
        expect(landedAt[i] - landedAt[i - 1], closeTo(Bounce.beat, 0.02));
      }
      expect(
        events.map((e) => e.kind).where((k) => k != BounceEventKind.beat),
        [
          BounceEventKind.good,
          BounceEventKind.good,
          BounceEventKind.miss,
          BounceEventKind.lost,
        ],
      );
    });

    test('a tap right as it lands is perfect and goes a little higher', () {
      // Taps each landing [early] seconds before it touches down, or as
      // it does; returns the first tap's event and the next bounce's top.
      (BounceEvent, double) first({required bool early}) {
        final b = go();
        var wasSag = false, tapped = false;
        var was = 0.0, top = 0.0;
        BounceEvent? event;
        for (var t = 0.0; !b.done && t < 60; t += dt) {
          b.update(dt);
          final falling = b.onIt && !b.sag && b.lift < was;
          if (!tapped && b.landed > 0) {
            if (early ? falling && b.airShare > 0.6 : b.sag && !wasSag) {
              b.tap();
              tapped = true;
              event = b.takeEvents().last;
            }
          } else if (tapped && b.level == 1) {
            top = math.max(top, b.lift);
          }
          wasSag = b.sag;
          was = b.lift;
        }
        return (event!, top);
      }

      final (good, goodTop) = first(early: true);
      final (perfect, perfectTop) = first(early: false);
      expect(good.perfect, isFalse);
      expect(perfect.perfect, isTrue);
      expect(perfectTop, closeTo(goodTop + Bounce.perfectLift, 0.3));
    });

    test('too late is too early: going up ends the streak', () {
      final events = tapEach(go(), late: Bounce.lateGrace + 0.1);
      expect(events.where((e) => e.kind == BounceEventKind.good), isEmpty);
    });

    test('a tap just after one on the leaf is one tap, not a miss', () {
      final b = go();
      var wasSag = false;
      double? tappedAt;
      final events = <BounceEvent>[];
      for (var t = 0.0; !b.done && t < 12; t += dt) {
        b.update(dt);
        if (b.sag && !wasSag) {
          b.tap();
          tappedAt = t;
        }
        if (tappedAt != null && !b.sag && t - tappedAt > 0.2) {
          b.tap();
          tappedAt = null;
        }
        wasSag = b.sag;
        events.addAll(b.takeEvents());
      }
      expect(events.where((e) => e.kind == BounceEventKind.lost), isEmpty);
      expect(b.streak, greaterThan(8));
    });

    test('the combo counts up and flips, and a missed bounce loses it', () {
      final b = go();
      final events = tapEach(b);
      final goods = [
        for (final e in events)
          if (e.kind == BounceEventKind.good) e.level,
      ];
      expect(goods.take(3), [1, 2, 3]);

      // Two in a row, then a bounce let go by: the streak's lost.
      final c = go();
      var taps = 0;
      var wasSag = false;
      final seen = <BounceEvent>[];
      for (var t = 0.0; !c.done && t < 60; t += dt) {
        c.update(dt);
        if (c.sag && !wasSag && taps < 2 && c.landed > 0) {
          c.tap();
          taps++;
        }
        wasSag = c.sag;
        seen.addAll(c.takeEvents());
      }
      expect(
        seen.where((e) => e.kind == BounceEventKind.lost).map((e) => e.level),
        [2],
      );
    });

    test('the combo effects light a pip a good tap and put them out', () {
      final combo = BounceCombo(math.Random(1));
      combo.good(1);
      expect(combo.lit, 1);
      combo.good(2);
      expect(combo.lit, 2);
      expect(combo.busy, isTrue);
      combo.lose();
      expect(combo.lit, 0);
      combo.good(1);
      combo.good(2);
      combo.good(3, tier: 1);
      expect(combo.stars, 1);
      // The pips start over for the next trick, a perfect one gold.
      combo.good(1, tier: 1, perfect: true);
      expect((combo.lit, combo.perfects, combo.stars), (1, 1, 1));
      combo.landed(tier: 1);
      expect((combo.lit, combo.stars), (0, 0));
      for (var i = 0; i < 200; i++) {
        combo.update(1 / 60);
      }
      expect(combo.busy, isFalse, reason: 'it all fades away');
    });

    test('a tap going up is too early and ends the streak', () {
      final b = go();
      while (!b.onIt) {
        b.update(dt);
      }
      // Into the air, just off the leaf.
      while (b.sag || b.lift < 11) {
        b.update(dt);
      }
      expect(b.tap(), isFalse);
      expect(b.streak, 0);
    });

    test('with Reduce Motion it bounces low and taps do nothing', () {
      final b = go(gentle: true);
      var top = 0.0;
      for (var t = 0.0; !b.done && t < 60; t += dt) {
        b.update(dt);
        if (b.onIt) top = math.max(top, b.lift);
        expect(b.tap(), isFalse);
        expect(b.spinning, isFalse);
      }
      expect(top, lessThan(10 + Bounce.gentleHeight + 0.5));
    });
  });

  test('the nudge points at the shop when a bug wants a thing', () {
    expect(
      toolToNudge(
        hungry: false,
        toWater: false,
        toRake: false,
        plants: 3,
        painted: true,
        wantsThing: true,
      ),
      JarTool.shop,
    );
    expect(
      toolToNudge(
        hungry: true,
        toWater: false,
        toRake: false,
        plants: 3,
        painted: true,
        wantsThing: true,
      ),
      JarTool.feed,
    );
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> nurseries;
    late List<Garden> gardens;

    TerrariumGame jar(Nursling n, {List<Thing> things = const []}) {
      clock = FakeClock(arrived);
      nurseries = [];
      gardens = [];
      return TerrariumGame(
        content: testContent,
        plants: grownMushroom,
        things: things,
        nursery: Nursery([n]),
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: nurseries.add,
        onGardenChanged: gardens.add,
      );
    }

    testWithGame<TerrariumGame>(
      'a baby wants the trampoline; placed, it goes and jumps, and its '
      'Happy goes up a block',
      () => jar(baby()),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(game.wantsAThing, isTrue);
        expect(game.bugWantingAThing, c);
        expect(
          (c.topLeft & c.stage.size).contains(
            game.tapHintAt(JarSpot.wantsBug)!,
          ),
          isTrue,
          reason: 'the nudge taps on the bug',
        );
        final plot = game.openSpotsFor(trampoline).first;
        expect(await game.placeOn(trampoline, plot), isNull);
        expect(game.takenPlots, contains(plot));
        expect(game.wantsAThing, isFalse);
        expect(game.tapHintAt(JarSpot.wantsBug), isNull);
        expect(gardens.last.things.single.plot, plot);
        // Nobody jumps on it till the carpenter ants have built it.
        expect(game.trampoline, isNull);
        clock.wind(trampoline.buildTime);
        game.update(1 / 30);
        expect(game.trampoline!.thing.plot, plot);

        var bounced = false, sagged = false;
        for (var t = 0.0; t < 120; t += 1 / 30) {
          game.update(1 / 30);
          await game.growing;
          bounced |= c.wander.bouncing?.onIt ?? false;
          sagged |= game.trampoline!.sag;
          if (bounced && !c.wander.jumping) break;
        }
        expect(bounced, isTrue);
        expect(sagged, isTrue);
        expect(game.nurslingOf(c)!.stats.blocks(Stat.happy), 2);
        expect(nurseries.last.critters.single.stats.blocks(Stat.happy), 2);
        // Rested only after a while: it doesn't go again at once.
        await game.grow();
        expect(c.wander.jumping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'a hungry bug doesn\'t jump, nor one with Happy full',
      () => jar(
        Nursling('ladybug', stage: 1, checkedAt: arrived, arrivedAt: arrived),
        things: [Thing('trampoline', plot: 'r3c1')],
      ),
      (game) async {
        await game.ready();
        expect(game.trampoline, isNotNull);
        for (var i = 0; i < 20; i++) {
          await game.grow();
        }
        expect(game.critterSprites.single.wander.jumping, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'opened after a day away with the trampoline, a bug is a block happier',
      () {
        final game = jar(baby(), things: [Thing('trampoline', plot: 'r3c1')]);
        clock.wind(const Duration(days: 1));
        return game;
      },
      (game) async {
        await game.ready();
        final n = game.nurslingOf(game.critterSprites.single)!;
        expect(n.stats.blocks(Stat.happy), 2);
      },
    );
  });
}
