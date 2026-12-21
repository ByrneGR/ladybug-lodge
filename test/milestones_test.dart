import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/milestone_card.dart';
import 'package:little_critters/scene/tap_hint.dart';
import 'package:little_critters/terrarium_screen.dart'
    show JarTool, spotToNudge, toolWanted;
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/terraces.dart';
import 'package:little_critters/world/wallet.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';

void main() {
  group('milestones', () {
    test('one shows at a time, in order, and is collected once done', () {
      var m = Milestones.fresh;
      expect(m.current, Milestone.letter);
      expect(m.ready, isFalse);
      expect(m.collect(), isNull, reason: 'not done yet');

      m = m.did(Milestone.letter);
      expect(m.ready, isTrue);
      final got = m.collect()!;
      expect(got.milestone, Milestone.letter);
      m = got.milestones;
      expect(m.exp, Milestone.letter.exp);
      expect(m.current, Milestone.warm);
      expect(m.collect(), isNull, reason: 'collected only once');
    });

    test('one done early comes up already crossed off', () {
      final m = Milestones.fresh.did(Milestone.paint);
      expect(m.current, Milestone.letter);
      var left = m;
      for (final step in Milestone.inPlay.takeWhile(
        (s) => s != Milestone.paint,
      )) {
        left = left.did(step).collect()!.milestones;
      }
      expect(left.current, Milestone.paint);
      expect(left.ready, isTrue);
    });

    test('collecting them all pays every reward and ends the list', () {
      var m = Milestones.fresh.didAll(Milestone.inPlay);
      var dew = 0;
      for (var got = m.collect(); got != null; got = m.collect()) {
        dew += got.milestone.dew;
        m = got.milestones;
      }
      expect(m.current, isNull);
      expect(dew, Milestone.inPlay.fold(0, (s, x) => s + x.dew));
      expect(m.exp, Milestone.inPlay.fold(0, (s, x) => s + x.exp));
      // The first steps reach caretaker level 5.
      expect(m.level, 5);
    });

    test('they save and load; a bad save starts fresh, never throws', () {
      final m = Milestones.fresh
          .didAll([Milestone.letter, Milestone.paint])
          .collect()!
          .milestones;
      expect(Milestones.fromJson(m.toJson()), m);
      expect(Milestones.fromJson({}), Milestones.fresh);
      expect(
        Milestones.fromJson({'done': 'x', 'claimed': 3, 'exp': -2}),
        Milestones.fresh,
      );
      final odd = Milestones.fromJson({
        'claimed': ['hatch', 'nope'],
        'exp': 10.7,
      });
      expect(odd.claimed, {Milestone.hatch});
      expect(odd.done, {Milestone.hatch}, reason: 'collected means done');
      expect(odd.exp, 10);
    });

    test('earnings cross off what they do', () {
      expect(Milestone.forEarning(Earning.hatch), Milestone.hatch);
      expect(Milestone.forEarning(Earning.water), Milestone.water);
      expect(Milestone.forEarning(Earning.raked), Milestone.rake);
      expect(Milestone.forEarning(Earning.critterGrew), Milestone.growUp);
      expect(Milestone.forEarning(Earning.stage), isNull);
      expect(Milestone.forEarning(Earning.milestone), isNull);
    });

    test('the whole order, act by act', () {
      expect(Milestone.inPlay, [
        // A home for the egg.
        Milestone.letter,
        Milestone.warm,
        Milestone.sow,
        Milestone.water,
        Milestone.rake,
        Milestone.hatch,
        // The baby's first days, its food still growing.
        Milestone.play,
        Milestone.power,
        Milestone.catchBall,
        Milestone.paint,
        Milestone.grow,
        Milestone.eat,
        Milestone.regrow,
        // Room to grow.
        Milestone.terrace,
        Milestone.variety,
        Milestone.move,
        // Growing up.
        Milestone.growUp,
        Milestone.mist,
        Milestone.trampoline,
        Milestone.flip,
        Milestone.nap,
        Milestone.terrain,
        // Grown.
        Milestone.fly,
        Milestone.header,
        Milestone.trim,
        Milestone.bullseye,
        Milestone.dance,
        Milestone.seek,
        Milestone.happy,
      ]);
      expect(Milestone.forEarning(Earning.sprout), Milestone.water);
    });

    test('the middle terrace is open by the time its quest shows', () {
      final before = Milestone.inPlay
          .takeWhile((m) => m != Milestone.terrace)
          .fold(0, (sum, m) => sum + m.exp);
      expect(
        Caretaker.levelOf(before),
        greaterThanOrEqualTo(Terraces.opensAt[1]),
      );
    });

    test('every step says how', () {
      for (final m in Milestone.inPlay) {
        expect(m.stepsFor('Dotty'), isNotEmpty, reason: m.name);
      }
      expect(Milestone.nap.titleFor('Dotty'), 'Tuck Dotty in');
    });

    test('feeding and nectar are shelved; misting is in play', () {
      expect(Milestone.inPlay.last, Milestone.happy);
      for (final m in [Milestone.feed, Milestone.nectar]) {
        expect(Milestone.inPlay, isNot(contains(m)));
      }
      final all = Milestones.fresh.didAll(Milestone.inPlay);
      var m = all;
      for (var got = m.collect(); got != null; got = m.collect()) {
        m = got.milestones;
      }
      expect(m.current, isNull, reason: 'never shown');
    });

    test('the first steps pay for the ball by the time it is wanted', () {
      final dearest = testContent.plants
          .where((p) => p.price != null && p.id != 'mushroom')
          .map((p) => p.price!)
          .reduce((a, b) => a > b ? a : b);
      final before = Milestone.inPlay
          .takeWhile((m) => m != Milestone.play)
          .fold(0, (sum, m) => sum + m.dew);
      expect(
        Wallet.startingDew - dearest + before,
        greaterThanOrEqualTo(Ball.price),
        reason: 'no waiting to afford it',
      );
    });

    test('the first steps pay for the trampoline, whichever seed', () {
      final trampoline = testContent.thing('trampoline')!;
      expect(trampoline.price, isNotNull, reason: 'bought, not given');
      // What's sold (the mushroom's shelved).
      final dearest = testContent.plants
          .where((p) => p.price != null && p.id != 'mushroom')
          .map((p) => p.price!)
          .reduce((a, b) => a > b ? a : b);
      expect(
        Wallet.startingDew - dearest - Ball.price + Milestone.trampolineBudget,
        greaterThanOrEqualTo(trampoline.price!),
        reason: 'no waiting to afford it',
      );
      expect(
        Milestone.beforeTrampoline,
        Milestone.inPlay.takeWhile((m) => m != Milestone.trampoline),
      );
    });

    test('titles name the bug once it has a name', () {
      expect(Milestone.feed.titleFor(null), 'Feed your bug nectar');
      expect(Milestone.feed.titleFor('Dotty'), 'Feed Dotty nectar');
      expect(Milestone.paint.titleFor(null), "Change a plant's color");
      expect(Milestone.play.titleFor('Dotty'), 'Play ball with Dotty');
      expect(Milestone.eat.titleFor('Dotty'), 'Watch Dotty eat');
      // Before it hatches, the egg's food, never its kind.
      expect(
        Milestone.sow.titleFor(null, food: 'Fittonia'),
        'Plant fittonia for your egg',
      );
    });
  });

  group('the tool bar', () {
    test('a milestone has come up once it shows or is done', () {
      final m = Milestones.fresh.did(Milestone.rake);
      expect(m.reached(Milestone.letter), isTrue, reason: 'on show');
      expect(m.reached(Milestone.warm), isFalse);
      expect(m.reached(Milestone.rake), isTrue, reason: 'done early');
      final all = Milestones(
        done: {...Milestone.values},
        claimed: {...Milestone.values},
        exp: 0,
      );
      expect(all.reached(Milestone.trim), isTrue);
    });

    bool wanted(
      JarTool tool,
      Milestones m, {
      bool toWater = false,
      int sprouted = 0,
      bool toRake = false,
      bool hatched = false,
      bool toMist = false,
      bool toTrim = false,
    }) => toolWanted(
      tool,
      reached: m.reached,
      toWater: toWater,
      sprouted: sprouted,
      toRake: toRake,
      hatched: hatched,
      toMist: toMist,
      toTrim: toTrim,
    );

    Milestones upTo(Milestone on) {
      final before = {...Milestone.values.takeWhile((m) => m != on)};
      return Milestones(done: before, claimed: before, exp: 0);
    }

    test('a new jar shows Shop alone', () {
      for (final t in JarTool.values) {
        expect(wanted(t, Milestones.fresh), t == JarTool.shop, reason: t.label);
      }
    });

    test('each tool comes up with its milestone', () {
      expect(wanted(JarTool.water, upTo(Milestone.water)), isTrue);
      expect(wanted(JarTool.rake, upTo(Milestone.water)), isFalse);
      expect(wanted(JarTool.rake, upTo(Milestone.rake)), isTrue);
      // Shelved with nectar: never.
      expect(wanted(JarTool.feed, upTo(Milestone.trim)), isFalse);
      expect(wanted(JarTool.mist, upTo(Milestone.growUp)), isFalse);
      expect(wanted(JarTool.mist, upTo(Milestone.mist)), isTrue);
      expect(wanted(JarTool.paint, upTo(Milestone.catchBall)), isFalse);
      expect(wanted(JarTool.paint, upTo(Milestone.paint)), isTrue);
      expect(wanted(JarTool.shears, upTo(Milestone.trim)), isTrue);
    });

    test('or once the jar gives it something to do', () {
      final m = Milestones.fresh;
      expect(wanted(JarTool.water, m, toWater: true), isTrue);
      expect(wanted(JarTool.rake, m, toRake: true), isTrue);
      expect(wanted(JarTool.feed, m, hatched: true), isFalse);
      expect(wanted(JarTool.mist, m, toMist: true), isTrue);
      expect(wanted(JarTool.shears, m, toTrim: true), isTrue);
      expect(wanted(JarTool.move, m, sprouted: 1), isFalse);
      expect(wanted(JarTool.move, m, sprouted: 2), isTrue);
      expect(
        wanted(JarTool.move, upTo(Milestone.move), sprouted: 1),
        isTrue,
        reason: 'its quest brings it up for one plant',
      );
      expect(wanted(JarTool.paint, m, sprouted: 3), isFalse, reason: 'quest');
    });
  });

  group('caretaker level', () {
    test('each level takes a little more exp than the last', () {
      expect(Caretaker.levelOf(0), 1);
      expect(Caretaker.levelOf(39), 1);
      expect(Caretaker.levelOf(40), 2);
      expect(Caretaker.expFor(3), 105);
      expect(Caretaker.expFor(4), 195);
      expect(Caretaker.shareOf(150), closeTo(0.5, 1e-9));
    });
  });

  group('what the jar already has', () {
    test('a first jar has nothing done', () {
      final content = testContent;
      final now = DateTime.utc(2026, 12, 14);
      expect(
        Milestone.trueIn(
          content: content,
          plants: Garden.starting.plants,
          nursery: Nursery.starting(now),
          built: false,
        ),
        isEmpty,
      );
    });

    test('a save from before them has what it shows crossed off', () {
      final content = testContent;
      final now = DateTime.utc(2026, 12, 14);
      final fern = content.plant('fern');
      final grown = Plant(
        'fern',
        plot: 'bed2',
        stage: fern.stages.length - 1,
        color: 1,
      );
      final sprout = Plant('fittonia', plot: 'bed1');
      final bug = Nursling('ladybug', stage: 2, checkedAt: now);
      expect(
        Milestone.trueIn(
          content: content,
          plants: [grown, sprout],
          nursery: Nursery([bug]),
          built: true,
        ),
        {
          Milestone.letter,
          Milestone.warm,
          Milestone.hatch,
          Milestone.sow,
          Milestone.water,
          Milestone.grow,
          Milestone.variety,
          Milestone.trampoline,
          Milestone.growUp,
          Milestone.paint,
        },
      );
    });

    test('one kind twice is no new kind; a nap is a nap', () {
      final now = DateTime.utc(2026, 12, 14);
      final ferns = [Plant('fern', plot: 'bed1'), Plant('fern', plot: 'bed2')];
      final napper = Nursling(
        'ladybug',
        stage: 2,
        checkedAt: now,
        nappedAt: now,
      );
      final done = Milestone.trueIn(
        content: testContent,
        plants: ferns,
        nursery: Nursery([napper]),
        built: false,
      );
      expect(done, isNot(contains(Milestone.variety)));
      expect(done, contains(Milestone.nap));
    });

    test('hide and seek is done by a game won', () {
      final now = DateTime.utc(2026, 12, 14);
      final seeker = Nursling('ladybug', stage: 3, checkedAt: now, seekAt: now);
      expect(
        Milestone.trueIn(
          content: testContent,
          plants: const [],
          nursery: Nursery([seeker]),
          built: false,
        ),
        contains(Milestone.seek),
      );
      expect(Milestone.seek.titleFor('Dotty'), 'Find Dotty three times');
    });
  });

  test('up the steps, in the sky and as happy as can be', () {
    final now = DateTime.utc(2026, 12, 14);
    final grown = Nursling(
      'ladybug',
      stage: 3,
      checkedAt: now,
      stats: const Stats(happy: 5),
    );
    final done = Milestone.trueIn(
      content: testContent,
      plants: [Plant('fern', plot: 'bed2')],
      nursery: Nursery([grown]),
      built: false,
      upperPlots: const {'bed2'},
    );
    expect(
      done,
      containsAll([Milestone.terrace, Milestone.fly, Milestone.happy]),
    );
    final baby = Nursling('ladybug', stage: 1, checkedAt: now);
    final front = Milestone.trueIn(
      content: testContent,
      plants: [Plant('fern', plot: 'bed2')],
      nursery: Nursery([baby]),
      built: false,
    );
    for (final m in [Milestone.terrace, Milestone.fly, Milestone.happy]) {
      expect(front, isNot(contains(m)), reason: m.name);
    }
  });

  test('the finger taps the ball for every ball quest', () {
    JarSpot? spot(Milestone quest) => spotToNudge(
      ball: true,
      quest: quest,
      cardSeen: true,
      wantsThing: false,
      readyBug: false,
      nectar: false,
      toolNudged: true,
    );
    for (final m in [
      Milestone.play,
      Milestone.power,
      Milestone.catchBall,
      Milestone.header,
    ]) {
      expect(spot(m), JarSpot.ball, reason: m.name);
    }
    expect(spot(Milestone.trim), isNull);
  });

  test('an egg warmed once has the warming crossed off', () {
    final now = DateTime.utc(2026, 12, 14);
    final egg = Nursery.starting(now).critters.single.warmedOnce(now);
    expect(
      Milestone.trueIn(
        content: testContent,
        plants: const [],
        nursery: Nursery([egg]),
        built: false,
      ),
      {Milestone.warm},
    );
  });

  group('the card', () {
    Future<void> show(
      WidgetTester tester,
      Milestones m,
      VoidCallback onCollect,
    ) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MilestoneCard(
            milestones: m,
            bug: 'Dotty',
            onCollect: (_) => onCollect(),
          ),
        ),
      ),
    );

    testWidgets('shows what to do and its rewards', (tester) async {
      await show(
        tester,
        const Milestones(
          done: {Milestone.letter, Milestone.warm, Milestone.sow},
          claimed: {Milestone.letter, Milestone.warm, Milestone.sow},
        ),
        () {},
      );
      await tester.pumpAndSettle();
      expect(find.text('Wake the seed'), findsOneWidget);
      expect(find.text(Milestone.water.hintFor('Dotty')), findsOneWidget);
      expect(find.text('+${Milestone.water.dew}'), findsOneWidget);
      expect(find.text('+${Milestone.water.exp} exp'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Wake the seed')), findsOneWidget);
    });

    testWidgets('done, it shows a moment, then collects itself', (
      tester,
    ) async {
      var collected = 0;
      await show(
        tester,
        Milestones.fresh.did(Milestone.letter),
        () => collected++,
      );
      await tester.pump();
      expect(find.text(MilestoneCard.doneHint), findsOneWidget);
      expect(collected, 0);
      await tester.pump(MilestoneCard.collectAfter);
      expect(collected, 1);
      // Once only, while it's still the one on show.
      await tester.pump(MilestoneCard.collectAfter * 2);
      expect(collected, 1);
    });

    testWidgets('done, nothing in it moves: same width, title in place', (
      tester,
    ) async {
      await show(tester, Milestones.fresh, () {});
      await tester.pumpAndSettle();
      final title = find.text(Milestone.letter.titleFor('Dotty'));
      final width = tester.getSize(find.byType(MilestoneCard)).width;
      final left = tester.getTopLeft(title).dx;
      await show(tester, Milestones.fresh.did(Milestone.letter), () {});
      await tester.pump(MilestoneCard.doneDelay + MilestoneCard.doneTime);
      expect(tester.getSize(find.byType(MilestoneCard)).width, width);
      expect(tester.getTopLeft(title).dx, left);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('done, a tap collects it at once', (tester) async {
      var collected = 0;
      await show(
        tester,
        Milestones.fresh.did(Milestone.letter),
        () => collected++,
      );
      await tester.pump();
      await tester.tap(find.byType(MilestoneCard));
      expect(collected, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('hidden, it waits to be seen', (tester) async {
      var collected = 0;
      await show(
        tester,
        Milestones.fresh.did(Milestone.letter),
        () => collected++,
      );
      await tester.pump(MilestoneCard.collectAfter ~/ 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(MilestoneCard.collectAfter * 2);
      expect(collected, 0);
      await show(
        tester,
        Milestones.fresh.did(Milestone.letter),
        () => collected++,
      );
      await tester.pump(MilestoneCard.collectAfter);
      expect(collected, 1);
    });

    testWidgets('not done, a tap opens how to do it', (tester) async {
      var collected = 0;
      final m = Milestones.fresh.didAll([
        Milestone.letter,
        Milestone.warm,
        Milestone.sow,
        Milestone.water,
      ]);
      await show(
        tester,
        m
            .collect()!
            .milestones
            .collect()!
            .milestones
            .collect()!
            .milestones
            .collect()!
            .milestones,
        () => collected++,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(MilestoneCard));
      await tester.pumpAndSettle();
      expect(collected, 0);
      expect(find.byType(MilestoneHelp), findsOneWidget);
      for (final step in Milestone.rake.stepsFor('Dotty')) {
        expect(find.text(step), findsOneWidget);
      }
      await tester.tap(find.text(MilestoneHelp.gotIt));
      await tester.pumpAndSettle();
      expect(find.byType(MilestoneHelp), findsNothing);
    });

    testWidgets('with none left, says the jar keeps going while away', (
      tester,
    ) async {
      final all = Milestone.inPlay.toSet();
      await show(tester, Milestones(done: all, claimed: all), () {});
      await tester.pumpAndSettle();
      expect(find.text(CaughtUpHelp.title), findsOneWidget);
      expect(find.text(CaughtUpHelp.hint), findsOneWidget);
      await tester.tap(find.byType(MilestoneCard));
      await tester.pumpAndSettle();
      for (final line in CaughtUpHelp.lines) {
        expect(find.text(line), findsOneWidget);
      }
      await tester.tap(find.text(MilestoneHelp.gotIt));
      await tester.pumpAndSettle();
      expect(find.byType(CaughtUpHelp), findsNothing);
    });

    testWidgets('not done, the view shows through it; done, it\'s solid', (
      tester,
    ) async {
      double alpha() => tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byType(MilestoneCard),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color!
          .a;
      await show(tester, Milestones.fresh, () {});
      await tester.pumpAndSettle();
      expect(alpha(), lessThan(1));
      expect(alpha(), greaterThanOrEqualTo(0.75), reason: 'still readable');
      await show(tester, Milestones.fresh.did(Milestone.letter), () {});
      await tester.pumpAndSettle();
      expect(alpha(), 1);
    });

    test('every milestone says how to do it', () {
      for (final m in Milestone.values) {
        final steps = m.stepsFor(null);
        expect(steps, isNotEmpty, reason: m.name);
        expect(steps.every((s) => s.trim().isNotEmpty), isTrue);
        expect(steps.join().contains('null'), isFalse, reason: m.name);
      }
    });
  });

  group('the nudge taps a spot paired with the quest on show', () {
    JarSpot? spot({
      Milestone? quest,
      bool cardSeen = false,
      bool wantsThing = false,
      bool readyBug = false,
      bool nectar = false,
      bool toolNudged = true,
    }) => spotToNudge(
      quest: quest,
      cardSeen: cardSeen,
      wantsThing: wantsThing,
      readyBug: readyBug,
      nectar: nectar,
      toolNudged: toolNudged,
    );

    test('a bug that wants a thing, till its card has been opened', () {
      expect(
        spot(quest: Milestone.trampoline, wantsThing: true),
        JarSpot.wantsBug,
      );
      expect(
        spot(quest: Milestone.trampoline, wantsThing: true, cardSeen: true),
        isNull,
        reason: 'then the Shop button takes over',
      );
      expect(spot(quest: Milestone.grow, wantsThing: true), isNull);
    });

    test('an egg\'s unread letter, first of all', () {
      expect(
        spotToNudge(
          letter: true,
          quest: Milestone.letter,
          cardSeen: false,
          wantsThing: false,
          readyBug: true,
          nectar: false,
          toolNudged: true,
        ),
        JarSpot.letter,
      );
    });

    test('a bug ready to grow up, first of all', () {
      expect(
        spot(quest: Milestone.trampoline, wantsThing: true, readyBug: true),
        JarSpot.readyBug,
      );
    });

    test('nectar on its quest, or once no tool has work waiting', () {
      expect(spot(quest: Milestone.nectar, nectar: true), JarSpot.nectar);
      expect(spot(quest: Milestone.paint, nectar: true), isNull);
      expect(
        spot(quest: Milestone.paint, nectar: true, toolNudged: false),
        JarSpot.nectar,
      );
      expect(spot(quest: Milestone.nectar), isNull);
    });

    test('the finger taps down once a cycle, rippling as it lands', () {
      expect(TapHint.pressAt(0), 0);
      const landed = TapHint.downAt + TapHint.downFor;
      expect(TapHint.pressAt(landed + 0.01), 1);
      expect(TapHint.rippleAt(landed + 0.01), isNotNull);
      expect(TapHint.rippleAt(0.1), isNull);
      expect(TapHint.pressAt(0, calm: true), 1);
    });
  });

  test('exp from play adds to the level and keeps what was done', () {
    final m = Milestones(
      done: {Milestone.letter},
      claimed: {Milestone.letter},
      exp: 38,
    );
    final got = m.gained(2);
    expect(got.exp, 40);
    expect(got.level, greaterThan(m.level), reason: 'level 2 at 40');
    expect(got.done, m.done);
    expect(got.claimed, m.claimed);
  });
}
