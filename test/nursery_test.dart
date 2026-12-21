import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 5, 9);

CritterType? kindOf(String id) =>
    growingContent.critters.where((c) => c.id == id).firstOrNull;

void main() {
  final ladybug = growingContent.critter('ladybug');
  final growUp = ladybug.stages.first.growTime!;
  DateTime at(Duration d) => arrived.add(d);

  group('Nursling', () {
    test('a first jar is one hungry young ladybug', () {
      final c = Nursery.starting(arrived).critters.single;
      expect(c.kind, 'ladybug');
      expect(c.stage, 0);
      expect(ladybug.stages[c.stage].name, 'young');
      expect(c.hungry(arrived), isTrue);
      expect(c.fedFor, Duration.zero);
    });

    test('grows only while fed', () {
      var c = Nursling('ladybug', checkedAt: arrived);
      c = c.checked(at(const Duration(hours: 5)));
      expect(c.fedFor, Duration.zero, reason: 'never fed');

      c = c.fed(at(const Duration(hours: 5)));
      // Gone a whole day: only the belly's worth counts.
      c = c.checked(at(const Duration(hours: 29)));
      expect(c.fedFor, Nursling.bellyTime);
      expect(c.hungry(at(const Duration(hours: 29))), isTrue);
    });

    test('checking often counts the same as checking once', () {
      var often = Nursling('ladybug', checkedAt: arrived).fed(arrived);
      for (var h = 1; h <= 12; h++) {
        often = often.checked(at(Duration(hours: h)));
      }
      final once = Nursling(
        'ladybug',
        checkedAt: arrived,
      ).fed(arrived).checked(at(const Duration(hours: 12)));
      expect(often.fedFor, once.fedFor);
    });

    test('feeding fills the belly, which empties over its time; it takes '
        'no more till it\'s empty', () {
      final c = Nursling('ladybug', checkedAt: arrived).fed(arrived);
      expect(c.belly(arrived), 1);
      expect(c.full(arrived), isTrue);
      final half = at(Nursling.bellyTime ~/ 2);
      expect(c.belly(half), closeTo(0.5, 1e-9));
      expect(c.full(half), isTrue);
      expect(c.hungry(half), isFalse);
      expect(c.hungry(at(Nursling.bellyTime)), isTrue);
      expect(c.full(at(Nursling.bellyTime)), isFalse);
    });

    test('a sip fills it for as long as it\'s given, and saves it', () {
      const sip = Duration(minutes: 2);
      final c = Nursling(
        'ladybug',
        checkedAt: arrived,
      ).fed(arrived, lasts: sip);
      expect(c.belly(at(sip ~/ 2)), closeTo(0.5, 1e-9));
      expect(c.hungry(at(sip)), isTrue);
      final back = Nursery.fromJson(Nursery([c]).toJson())!.critters.single;
      expect(back.lasts, sip);
      expect(back.fedUntil, c.fedUntil);
    });

    test('a baby takes its stage\'s sips to grow up, hungry between', () {
      final type = testContent.critter('ladybug');
      final baby = type.stages[1];
      expect(baby.sips, 3);
      final sip = baby.sipTime!;
      expect(sip * baby.sips, baby.growTime);
      var c = Nursling(
        'ladybug',
        checkedAt: arrived,
        arrivedAt: arrived,
      ).hatched(arrived);
      var t = arrived;
      expect(c.sipsIn(type, t), (0, 0.0));
      for (var i = 0; i < baby.sips; i++) {
        expect(c.stageIn(type), 1, reason: 'still a baby before sip $i');
        expect(c.hungry(t), isTrue);
        c = c.fed(t, lasts: sip);
        final (done, current) = c.sipsIn(type, t.add(sip ~/ 2))!;
        expect(done, i);
        expect(current, closeTo(0.5, 1e-6));
        t = t.add(sip);
        // Waiting hungry a while changes nothing.
        t = t.add(const Duration(minutes: 5));
      }
      // Fed enough to grow up: what's left is its stats (`needs`).
      expect(c.checked(t).toGrowIn(type), Duration.zero);
      expect(c.sipsIn(type, t), (baby.sips, 0.0));
    });

    test('feeding again counts the time fed so far, then refills', () {
      final c = Nursling(
        'ladybug',
        checkedAt: arrived,
      ).fed(arrived).fed(at(const Duration(hours: 6)));
      expect(c.fedFor, const Duration(hours: 6));
      expect(c.belly(at(const Duration(hours: 6))), 1);
    });

    test('grows up once fed long enough, and never back', () {
      var c = Nursling('ladybug', checkedAt: arrived);
      var t = arrived;
      while (c.fedFor < growUp) {
        c = c.fed(t);
        t = t.add(Nursling.bellyTime);
        c = c.checked(t);
      }
      // It waits at its stage, ready, until it's tapped.
      expect(c.stageIn(ladybug), 0);
      expect(c.readyToGrow(ladybug), isTrue);
      final grown = c.grownUp(ladybug);
      expect(grown.stage, ladybug.stages.length - 1);
      expect(grown.readyToGrow(ladybug), isFalse);
      expect(grown.grownUp(ladybug).stage, grown.stage);

      // A grown one saved with less fed time stays grown.
      final odd = Nursling('ladybug', stage: 1, checkedAt: arrived);
      expect(odd.stageIn(ladybug), 1);
    });

    test('each stage earns its own growth: nothing carries over', () {
      // The real ladybug: egg, baby, adolescent, grown.
      final bug = testContent.critter('ladybug');
      final baby = bug.stages[1].growTime!;
      final teen = bug.stages[2].growTime!;
      // A baby fed far longer than it needed while it waited on Happy, its
      // last meal still in its belly (and Cozy enough for the adolescent).
      var c = Nursling(
        'ladybug',
        stage: 1,
        checkedAt: arrived,
        stats: const Stats(happy: 3, cozy: 2),
      ).fed(arrived, lasts: const Duration(hours: 30));
      final now = at(const Duration(hours: 25));
      c = c.checked(now);
      expect(c.fedFor, greaterThan(baby + teen));
      expect(c.readyToGrow(bug), isTrue);

      final up = c.grownUp(bug);
      expect(up.stageIn(bug), 2);
      expect(up.readyToGrow(bug), isFalse, reason: 'not ready at once');
      expect(up.fedFor, bug.startOf(2));
      expect(up.toGrowIn(bug), teen);
      expect(up.hungry(now), isTrue, reason: 'arrives hungry');
      expect(up.sipsIn(bug, now), (0, 0.0));
      // Its leftover meal doesn't count on.
      expect(up.checked(at(const Duration(hours: 27))).fedFor, up.fedFor);

      // It takes its own stage's meals to be ready.
      var t = now;
      var teenNow = up;
      for (var i = 0; i < bug.stages[2].sips; i++) {
        expect(teenNow.readyToGrow(bug), isFalse);
        teenNow = teenNow.fed(t, lasts: bug.stages[2].sipTime!);
        t = t.add(bug.stages[2].sipTime!);
        teenNow = teenNow.checked(t);
      }
      expect(teenNow.readyToGrow(bug), isTrue);
    });

    test('a clock set backwards never shrinks it', () {
      final c = Nursling(
        'ladybug',
        checkedAt: arrived,
      ).fed(arrived).checked(at(const Duration(hours: 4)));
      final back = c.checked(arrived.subtract(const Duration(hours: 3)));
      expect(back.fedFor, c.fedFor);
    });
  });

  group('Nursery', () {
    test('reads back what it wrote', () {
      final n = Nursery([
        Nursling(
          'ladybug',
          stage: 1,
          fedFor: const Duration(hours: 3, milliseconds: 250),
          fedUntil: at(const Duration(hours: 8)),
          checkedAt: at(const Duration(hours: 2)),
        ),
        Nursling('ladybug', checkedAt: arrived),
      ]);
      final back = Nursery.fromJson(n.toJson())!;
      expect(back.critters, hasLength(2));
      final a = back.critters[0];
      expect(a.kind, 'ladybug');
      expect(a.stage, 1);
      expect(a.fedFor, const Duration(hours: 3, milliseconds: 250));
      expect(a.fedUntil, at(const Duration(hours: 8)));
      expect(a.checkedAt, at(const Duration(hours: 2)));
      expect(back.critters[1].fedUntil, isNull);
    });

    test('a missing or broken nursery reads as none, never throws', () {
      for (final json in <Map<String, Object?>>[
        {},
        {'critters': 3},
        {
          'critters': [
            {'kind': 'ladybug'},
          ],
        },
        {
          'critters': [7, 'x'],
        },
      ]) {
        expect(Nursery.fromJson(json), isNull, reason: '$json');
      }
      expect(Nursery.fromJson({'critters': <Object?>[]})!.critters, isEmpty);
    });

    test('skips a critter it can\'t read, keeps the rest', () {
      final good = Nursling('ladybug', checkedAt: arrived).toJson();
      final n = Nursery.fromJson({
        'critters': [
          good,
          {...good, 'stage': -1},
          {...good, 'fedUntil': 'soon'},
          {...good, 'fedFor': 'lots'},
        ],
      })!;
      expect(n.critters, hasLength(1));
    });

    test('settling drops unknown kinds and keeps stages it has', () {
      final n = Nursery([
        Nursling('ladybug', stage: 9, checkedAt: arrived),
        Nursling('dragon', checkedAt: arrived),
      ]).settled(kindOf);
      expect(n.critters.single.kind, 'ladybug');
      expect(n.critters.single.stage, ladybug.stages.length - 1);
    });
  });
}
