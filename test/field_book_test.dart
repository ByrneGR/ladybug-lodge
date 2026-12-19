import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/field_book_view.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/field_book.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, soak;

final opened = DateTime.utc(2026, 12, 13, 9);

/// The field book: each kind crossed off the first time one is grown all
/// the way up.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fern = testContent.plant('fern');
  final grownFern = fern.stages.length - 1;

  group('the book', () {
    test('crosses a page off once, and saves and reads it back', () {
      final at = DateTime.utc(2026, 12, 13, 10);
      final book = FieldBook.empty.crossOff('plant:fern', at);
      expect(book.has('plant:fern'), isTrue);
      expect(
        book.crossOff('plant:fern', at.add(const Duration(days: 1))),
        same(book),
        reason: 'the first time stands',
      );
      final back = FieldBook.fromJson(book.toJson());
      expect(back.crossedAt('plant:fern'), at);
    });

    test('reads what it can, and never throws', () {
      expect(FieldBook.fromJson({}).crossed, isEmpty);
      expect(FieldBook.fromJson({'crossed': 3}).crossed, isEmpty);
      final book = FieldBook.fromJson({
        'crossed': {'plant:fern': 'soon', 'bug:ladybug': '2026-12-13T09:00Z'},
      });
      expect(book.crossed.keys, ['bug:ladybug']);
    });

    test('has a page for every plant and bug there is', () {
      final pages = BookPage.all(testContent.plants, testContent.critters);
      expect(pages.map((p) => p.id).toSet(), hasLength(pages.length));
      expect(pages.map((p) => p.id), contains('plant:fern'));
      expect(pages.map((p) => p.id), contains('bug:ladybug'));
    });

    test("has a page for each of a bug's stages out of its egg", () {
      final ladybug = testContent.critter('ladybug');
      final pages = BookPage.stagesOf(ladybug);
      expect(pages.map((p) => p.id), [
        'bug:ladybug:baby',
        'bug:ladybug:adolescent',
        'bug:ladybug',
      ]);
      expect(pages.map((p) => p.name), [
        'Baby Ladybug',
        'Adolescent Ladybug',
        'Ladybug',
      ]);
      expect(pages.map((p) => p.headline), [
        'Hatched!',
        'Grew up!',
        'Grown all the way up!',
      ]);
    });

    test('every page has a fun fact', () {
      for (final p in BookPage.all(testContent.plants, testContent.critters)) {
        expect(p.fact, isNotEmpty, reason: p.id);
      }
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<FieldBook> saved;
    late List<String> moments;

    TerrariumGame jar({
      List<Plant>? plants,
      Nursery? nursery,
      FieldBook book = FieldBook.empty,
      bool growing = false,
    }) {
      clock = FakeClock(opened);
      saved = [];
      moments = [];
      return TerrariumGame(
        critters: const [],
        content: growing ? growingContent : testContent,
        plants: plants ?? const [],
        nursery: nursery,
        now: clock.call,
        random: math.Random(3),
        book: book,
        onBookChanged: saved.add,
      )..onCrossedOff = (page) => moments.add(page.id);
    }

    testWithGame<TerrariumGame>(
      'a plant drawn reaching its last stage crosses its kind off, out loud',
      () => jar(
        plants: [
          Plant(
            'fern',
            plot: Garden.startingPlot,
            plantedAt: opened.subtract(const Duration(hours: 1)),
            stage: grownFern - 1,
            growth: fern.growthTo(grownFern - 1),
          ),
        ],
      ),
      (game) async {
        await game.ready();
        expect(game.book!.has('plant:fern'), isFalse);
        await soak(game, clock);
        expect(game.plantSprites.single.stage, grownFern);
        expect(game.book!.has('plant:fern'), isTrue);
        expect(saved.last.crossedAt('plant:fern'), clock.time);
        expect(moments, ['plant:fern']);
      },
    );

    testWithGame<TerrariumGame>(
      'a plant already seen grown is crossed off quietly at load',
      () => jar(
        plants: [Plant('fern', plot: Garden.startingPlot, stage: grownFern)],
      ),
      (game) async {
        await game.ready();
        expect(game.book!.has('plant:fern'), isTrue);
        expect(moments, isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'a bug growing up crosses its kind off, once',
      () => jar(
        growing: true,
        nursery: Nursery([
          Nursling(
            'ladybug',
            fedFor:
                growingContent.critter('ladybug').stages.first.growTime! -
                const Duration(minutes: 1),
            fedUntil: opened.add(const Duration(hours: 4)),
            checkedAt: opened,
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(game.book!.has('bug:ladybug'), isFalse);
        clock.wind(const Duration(minutes: 2));
        // It glows, ready, and waits for a tap; tapped once it's on the
        // ground and not busy, it grows up.
        for (var i = 0; i < 200 && !game.growUp(c); i++) {
          game.update(TerrariumGame.growCheckEvery);
          await game.growing;
        }
        await game.grewUp;
        expect(c.stage.name, 'grown');
        expect(moments, ['bug:ladybug']);
        expect(saved, hasLength(2), reason: 'its young page quietly at load');
      },
    );

    testWithGame<TerrariumGame>(
      'a bug ready to grow up while the jar was closed waits for a tap; '
      'one already grown is crossed off quietly',
      () => jar(
        growing: true,
        nursery: Nursery([
          Nursling(
            'ladybug',
            fedFor: const Duration(days: 2),
            fedUntil: opened,
            checkedAt: opened,
          ),
          Nursling(
            'ladybug',
            stage: 1,
            fedFor: const Duration(days: 2),
            fedUntil: opened,
            checkedAt: opened,
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        expect(game.book!.has('bug:ladybug'), isTrue);
        expect(moments, isEmpty);
        expect(game.critterSprites.first.stage.name, 'young');
        expect(game.critterSprites.first.ready, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      "a bug's stages reached already are crossed off quietly at load",
      () => jar(
        nursery: Nursery([
          Nursling(
            'ladybug',
            stage: 2,
            arrivedAt: opened,
            fedFor: Duration.zero,
            fedUntil: opened,
            checkedAt: opened,
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        final book = game.book!;
        expect(book.has('bug:ladybug:baby'), isTrue);
        expect(book.has('bug:ladybug:adolescent'), isTrue);
        expect(book.has('bug:ladybug'), isFalse);
        expect(moments, isEmpty);
      },
    );

    testWithGame<TerrariumGame>(
      'a jar with no book crosses nothing off',
      () => TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [Plant('fern', plot: Garden.startingPlot, stage: grownFern)],
      ),
      (game) async {
        await game.ready();
        expect(game.book, isNull);
      },
    );
  });

  testWidgets('the open book crosses off what has been grown', (tester) async {
    final pages = BookPage.all(testContent.plants, testContent.critters);
    final book = FieldBook.empty.crossOff('plant:fern', opened);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: FieldBookSheet(book: book, pages: pages, onClose: () {}),
          ),
        ),
      ),
    );
    expect(find.text('1 of ${pages.length} crossed off'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('^Fern, crossed off ${crossedOnLabel(opened)}\\. Fun fact'),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Ladybug, not raised yet'), findsOneWidget);
    expect(find.text(testContent.plant('fern').fact!), findsOneWidget);
    expect(find.text(BookLine.factHidden), findsWidgets);
  });

  testWidgets('it opens on what was just crossed off, marked new', (
    tester,
  ) async {
    final pages = BookPage.all(testContent.plants, testContent.critters);
    final book = FieldBook.empty
        .crossOff('plant:fern', opened)
        .crossOff('bug:ladybug:baby', opened);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: 400,
              child: FieldBookSheet(
                book: book,
                pages: pages,
                fresh: const {'bug:ladybug:baby'},
                onClose: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New!'), findsOneWidget);
    expect(find.text('Hatched ${crossedOnLabel(opened)}'), findsOneWidget);
    final fact = find.text(testContent.critter('ladybug').stages[1].fact!);
    expect(fact, findsOneWidget);
    expect(
      tester.getRect(fact).bottom,
      lessThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio,
      ),
      reason: 'scrolled to',
    );
  });

  testWidgets('tapping an entry closes the book', (tester) async {
    final pages = BookPage.all(testContent.plants, testContent.critters);
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: FieldBookSheet(
              book: FieldBook.empty.crossOff('plant:fern', opened),
              pages: pages,
              onClose: () => closed++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text(testContent.plant('fern').fact!));
    expect(closed, 1);
    await tester.tap(find.text(FieldBookSheet.keepsakesTab));
    await tester.pump();
    expect(closed, 1, reason: 'the tabs still switch');
  });
}
