import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/long_wait.dart';
import 'package:little_critters/world/milestones.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/quest_queue.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 13, 9);

/// Getting a thing queues its quests, which come up while the next in
/// order waits on time.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const waiting = JarWaits(untilGrowUp: Duration(hours: 3));
  final before = {...Milestone.inPlay.takeWhile((m) => m != Milestone.growUp)};
  final growing = Milestones(done: before, claimed: before);
  final trampoline = testContent.thing('trampoline')!;
  final bed = testContent.thing('bed')!;
  ItemQuests has(ThingKind kind, {bool usable = true}) =>
      (quests: kind.quests, usable: usable);

  test('a trampoline got while the bug grows up: its quests come up, one '
      'after the other, then the wait', () {
    final items = [has(trampoline)];
    var m = growing.did(Milestone.trampoline);
    m = m.withAside(QuestQueue.aside(m, waiting, items));
    expect(m.current, Milestone.trampoline);
    expect(m.ready, isTrue);
    m = m.collect()!.milestones;
    expect(m.claimed, contains(Milestone.trampoline));
    m = m.withAside(QuestQueue.aside(m, waiting, items));
    expect(m.current, Milestone.flip);
    m = m.did(Milestone.flip).collect()!.milestones;
    expect(QuestQueue.aside(m, waiting, items), isNull);
    expect(m.current, Milestone.growUp, reason: 'the next in order again');
  });

  test('things queue their quests in the order they were got, any done '
      'first', () {
    final items = [has(bed), has(trampoline)];
    expect(QuestQueue.of(growing, items), [
      Milestone.nap,
      Milestone.trampoline,
      Milestone.flip,
    ]);
    expect(
      QuestQueue.of(growing.did(Milestone.trampoline), items).first,
      Milestone.trampoline,
    );
  });

  test('only when it makes sense', () {
    final m = growing.did(Milestone.trampoline);
    final items = [has(trampoline)];
    expect(QuestQueue.aside(m, waiting, const []), isNull);
    expect(
      QuestQueue.aside(
        m,
        const JarWaits(busy: true, untilGrowUp: Duration(hours: 3)),
        items,
      ),
      Milestone.trampoline,
      reason: "growing isn't something to do, chores or not",
    );
    for (final w in const [
      JarWaits(busy: true, readyToGrowUp: (bug: 'Dotty')),
      JarWaits(short: (bug: 'Dotty', stat: Stat.happy)),
    ]) {
      expect(
        QuestQueue.aside(m, w, items),
        isNull,
        reason: 'the next in order is something to do',
      );
    }
    expect(
      QuestQueue.aside(growing.did(Milestone.growUp), waiting, items),
      isNull,
      reason: 'the next in order is done, to collect',
    );
    final got = m.withAside(Milestone.trampoline).collect()!.milestones;
    expect(
      QuestQueue.aside(got, waiting, [has(trampoline, usable: false)]),
      isNull,
      reason: 'no bug would have a go now',
    );
  });

  test('growing up shows only once a bug is ready, or short of a stat', () {
    QuestShowing now(Milestone m, JarWaits w) => QuestQueue.showing(m, w);
    const ready = JarWaits(busy: true, readyToGrowUp: (bug: 'Dotty'));
    expect(now(Milestone.growUp, ready).rests, isFalse);
    expect(now(Milestone.growUp, ready).bug, 'Dotty');
    expect(now(Milestone.fly, ready).rests, isTrue, reason: 'only a baby');
    expect(now(Milestone.growUp, waiting).wait, const Duration(hours: 3));
    for (final w in const [
      JarWaits(busy: true, untilGrowUp: Duration(hours: 3)),
      JarWaits(untilGrowUp: Duration(minutes: 2)),
    ]) {
      expect(now(Milestone.growUp, w).wait, isNull);
      expect(now(Milestone.growUp, w).rests, isTrue);
    }
    expect(
      now(Milestone.grow, const JarWaits(busy: true)),
      QuestQueue.asItIs,
      reason: 'the player waters it',
    );
  });

  test('the trim shows only once a plant has a piece to trim', () {
    QuestShowing now(JarWaits w) => QuestQueue.showing(Milestone.trim, w);
    expect(now(const JarWaits(busy: true, toTrim: true)), QuestQueue.asItIs);
    for (final w in const [
      JarWaits(),
      JarWaits(busy: true, untilTrim: Duration(hours: 3)),
      JarWaits(untilTrim: Duration(minutes: 2)),
    ]) {
      expect(now(w).wait, isNull);
      expect(now(w).rests, isTrue);
    }
    const later = JarWaits(untilTrim: Duration(hours: 3));
    expect(now(later).wait, const Duration(hours: 3));
    expect(now(later).rests, isFalse);
    // Meanwhile one that can be done now comes up in its place.
    final m = Milestones(
      claimed: Milestone.inPlay.takeWhile((q) => q != Milestone.trim).toSet(),
    );
    expect(m.next, Milestone.trim);
    expect(
      QuestQueue.aside(
        m,
        const JarWaits(busy: true),
        const [],
        open: const [Milestone.terrain, Milestone.dance],
      ),
      Milestone.dance,
    );
    expect(
      QuestQueue.aside(
        m,
        const JarWaits(busy: true, toTrim: true),
        const [],
        open: const [Milestone.dance],
      ),
      isNull,
    );
  });

  test('while a bug grows, a quest that can be done now comes up', () {
    const open = [Milestone.mist, Milestone.terrain];
    var m = growing;
    expect(QuestQueue.aside(m, waiting, const [], open: open), Milestone.mist);
    m = m.withAside(Milestone.mist).did(Milestone.mist).collect()!.milestones;
    expect(
      QuestQueue.aside(m, waiting, const [], open: open),
      Milestone.terrain,
    );
  });

  test('one up and done stays till it is collected', () {
    final m = growing.withAside(Milestone.flip).did(Milestone.flip);
    expect(
      QuestQueue.aside(m, const JarWaits(busy: true), const []),
      Milestone.flip,
    );
  });

  test('one up ahead of its turn brings up no later tools', () {
    final m = growing.withAside(Milestone.dance);
    expect(m.reached(Milestone.dance), isTrue);
    expect(m.reached(Milestone.trim), isFalse);
  });

  test('every quest done with a thing is queued by it', () {
    final queued = {
      ...Ball.quests,
      for (final k in testContent.things) ...k.quests,
    };
    expect(queued, {
      Milestone.play,
      Milestone.power,
      Milestone.catchBall,
      Milestone.header,
      Milestone.trampoline,
      Milestone.flip,
      Milestone.nap,
      Milestone.dance,
    });
  });

  group('in the jar', () {
    TerrariumGame jar({DateTime? jumpedAt}) => TerrariumGame(
      content: testContent,
      plants: const [],
      things: [Thing('trampoline', plot: Garden.startingPlot)],
      nursery: Nursery([
        Nursling(
          'ladybug',
          stage: 1,
          name: 'Dotty',
          fedUntil: arrived.add(const Duration(hours: 2)),
          lasts: const Duration(hours: 2),
          checkedAt: arrived,
          arrivedAt: arrived.subtract(const Duration(hours: 2)),
          stats: const Stats(happy: 2),
          jumpedAt: jumpedAt,
        ),
      ]),
      now: () => arrived,
    );

    testWithGame<TerrariumGame>(
      'a built trampoline and a rested bug: a flip can be done',
      jar,
      (game) async {
        await game.ready();
        final item = game.itemQuests.single;
        expect(item.quests, [Milestone.trampoline, Milestone.flip]);
        expect(item.usable, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'a bug resting from its last go: still, as it can be called over',
      () => jar(jumpedAt: arrived.subtract(const Duration(minutes: 1))),
      (game) async {
        await game.ready();
        expect(game.itemQuests.single.usable, isTrue);
      },
    );
  });
}
