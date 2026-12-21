import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/world/nursery.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 13, 9);

/// A bug's card: what it says about the bug, and what it likes to eat.
void main() {
  final ladybug = testContent.critter('ladybug');
  final baby = ladybug.stages[1], grown = ladybug.grown;

  test('every bug likes to eat a plant there is; the ladybug, the '
      'fittonia and the fern', () {
    expect(ladybug.eats, ['fittonia', 'fern']);
    final plants = {for (final p in testContent.plants) p.id};
    for (final c in testContent.critters) {
      expect(c.eats, isNotEmpty, reason: '${c.id} needs a plant to buy');
      for (final id in c.eats) {
        expect(plants, contains(id), reason: '${c.id} eats $id');
      }
    }
  });

  test('its stage, eggs left out', () {
    expect(stageLabel(baby), 'Baby');
    expect(stageLabel(ladybug.stages[2]), 'Adolescent');
    expect(stageCount(ladybug, baby), (1, 3));
    expect(stageCount(ladybug, grown), (3, 3));
  });

  group('how it\'s doing', () {
    final hatched = Nursling(
      'ladybug',
      stage: 1,
      checkedAt: arrived,
      arrivedAt: arrived,
    );

    test('a hungry baby goes for a nibble, or wants its food grown', () {
      expect(bugNote(ladybug, hatched, arrived), 'Hungry · Off for a nibble');
      expect(
        bugNote(ladybug, hatched, arrived, food: 'Fittonia', foodReady: false),
        'Hungry · Wants a grown fittonia',
      );
    });

    test('a fed baby is hungry again once its meal runs out', () {
      final fed = hatched.ate(arrived, lasts: baby.mealTime);
      final later = arrived.add(baby.sipTime! - const Duration(seconds: 40));
      expect(
        fed.checked(later).toGrowIn(ladybug),
        baby.growTime! - baby.sipTime! + const Duration(seconds: 40),
      );
      expect(bugNote(ladybug, fed, later), 'Fed · Hungry again in 40s');
      expect(
        bugNote(ladybug, fed, arrived.add(baby.sipTime!)),
        'Hungry · Off for a nibble',
      );
    });

    test('a grown one finds its own food: a bite of a plant fills it', () {
      final up = Nursling(
        'ladybug',
        stage: 3,
        checkedAt: arrived,
        arrivedAt: arrived,
      );
      expect(up.toGrowIn(ladybug), isNull);
      expect(bugNote(ladybug, up, arrived), 'Hungry · Off for a nibble');
      expect(
        bugNote(ladybug, up, arrived, food: 'Fittonia', foodReady: false),
        'Hungry · Wants a grown fittonia',
      );
      final ate = up.ate(arrived);
      expect(
        bugNote(ladybug, ate, arrived.add(const Duration(minutes: 20))),
        'Full · Hungry again in 40m',
      );
      expect(
        bugNote(ladybug, ate, arrived.add(Nursling.biteFill)),
        'Hungry · Off for a nibble',
      );
      expect(bugNote(ladybug, null, arrived), 'All grown up');
    });

    test('an egg has no growing left to show', () {
      final egg = Nursery.starting(arrived).critters.single;
      expect(egg.toGrowIn(ladybug), isNull);
    });
  });
}
