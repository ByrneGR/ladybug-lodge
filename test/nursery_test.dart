import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/nursery.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 5, 9);

CritterType? kindOf(String id) =>
    testContent.critters.where((c) => c.id == id).firstOrNull;

void main() {
  final ladybug = testContent.critter('ladybug');
  final growUp = ladybug.stages.first.growTime!;
  DateTime at(Duration d) => arrived.add(d);

  group('Nursling', () {
    test('a first jar is one hungry adolescent ladybug', () {
      final c = Nursery.starting(arrived).critters.single;
      expect(c.kind, 'ladybug');
      expect(c.stage, 0);
      expect(ladybug.stages[c.stage].name, 'adolescent');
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

    test('feeding fills the belly, which empties over its time', () {
      final c = Nursling('ladybug', checkedAt: arrived).fed(arrived);
      expect(c.belly(arrived), 1);
      expect(c.full(arrived), isTrue);
      final half = at(Nursling.bellyTime ~/ 2);
      expect(c.belly(half), closeTo(0.5, 1e-9));
      expect(c.full(half), isFalse);
      expect(c.hungry(half), isFalse);
      expect(c.hungry(at(Nursling.bellyTime)), isTrue);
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
      expect(c.stageIn(ladybug), ladybug.stages.length - 1);
      final grown = c.grownIn(ladybug);
      expect(grown.stage, ladybug.stages.length - 1);

      // A grown one saved with less fed time stays grown.
      final odd = Nursling('ladybug', stage: 1, checkedAt: arrived);
      expect(odd.stageIn(ladybug), 1);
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
