import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/welcome_back_card.dart';
import 'package:little_critters/world/away_report.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted;

PlantType get mushroom => testContent.plant('mushroom');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the report', () {
    AwayReport report(Duration away, List<AwayLine> lines) => AwayReport(
      away: away,
      happened: lines,
      waiting: const [],
      quote: AwayReport.quotes.first,
    );

    test('is worth showing after a while away with something to tell', () {
      final grew = AwayReport.grew('fern', 'Fern', 1);
      expect(report(const Duration(hours: 2), [grew]).worthShowing, isTrue);
      expect(
        report(const Duration(minutes: 2), [grew]).worthShowing,
        isFalse,
        reason: 'too short',
      );
      expect(
        report(const Duration(hours: 2), const []).worthShowing,
        isFalse,
        reason: 'nothing to tell',
      );
    });

    test('says things plainly', () {
      expect(AwayReport.awayLabel(const Duration(minutes: 7)), 'a few minutes');
      expect(AwayReport.awayLabel(const Duration(minutes: 42)), '40 minutes');
      expect(AwayReport.awayLabel(const Duration(minutes: 70)), 'an hour');
      expect(AwayReport.awayLabel(const Duration(hours: 5)), '5 hours');
      expect(AwayReport.awayLabel(const Duration(hours: 30)), 'a day');
      expect(AwayReport.awayLabel(const Duration(days: 4)), '4 days');
      expect(
        AwayReport.grownUp('fern', 'Fern', 2).text,
        '2 ferns grew all the way up!',
      );
      expect(
        AwayReport.ate(['Dotty', 'Pip'], 3).text,
        'Dotty and Pip had 3 nibbles',
      );
      expect(AwayReport.ate(['Dotty'], 1).text, 'Dotty had a nibble');
      expect(
        AwayReport.water([(id: 'fern', name: 'Fern')]).text,
        'Fern wants water',
      );
    });

    test('its sayings are short, and each different', () {
      expect(AwayReport.quotes.length, greaterThan(10));
      for (final q in AwayReport.quotes) {
        expect(q.text.length, lessThan(90), reason: q.text);
        expect(q.by, isNotEmpty);
      }
      expect(
        AwayReport.quotes.map((q) => q.text).toSet(),
        hasLength(AwayReport.quotes.length),
      );
      expect(AwayReport.quoteFor(math.Random(1)), isA<Quote>());
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    final opens = <DateTime>[];

    // Grown past the button while the jar was closed: the player last saw
    // it a nub.
    Plant grownWhileAway() => Plant(
      'mushroom',
      plot: Garden.startingPlot,
      plantedAt: planted,
      growth: mushroom.growthTo(1) + const Duration(hours: 3),
      seen: Duration.zero,
    );

    TerrariumGame jar({Duration? away = const Duration(hours: 3)}) {
      clock = FakeClock(planted.add(const Duration(hours: 4)));
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [grownWhileAway()],
        now: clock.call,
        wallet: Wallet(5),
        lastOpen: away == null ? null : clock.time.subtract(away),
      )..holdsWelcome = true;
    }

    testWithGame<TerrariumGame>(
      'opens with what grew while away, and holds the reveal for it',
      jar,
      (game) async {
        await game.ready();
        final report = game.welcomeBack!;
        expect(report.away, const Duration(hours: 3));
        expect(report.happened.map((l) => l.text), [
          'Mushroom grew to stage 2 of 4',
        ]);
        // The plant waits as the player left it till the card closes.
        game.update(5);
        expect(game.plantSprites.single.shown, 0);
        expect(game.revealing, isFalse);
        game.endWelcomeBack();
        expect(game.welcomeBack, isNull);
        expect(game.revealing, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'a short absence has no summary',
      () => jar(away: const Duration(minutes: 2)),
      (game) async {
        await game.ready();
        expect(game.welcomeBack, isNull);
        expect(game.revealing, isTrue, reason: 'it plays at once');
      },
    );

    testWithGame<TerrariumGame>(
      'nor does a jar that has never been open',
      () => jar(away: null),
      (game) async {
        await game.ready();
        expect(game.welcomeBack, isNull);
      },
    );

    testWithGame<TerrariumGame>(
      'the open jar says when it was open, as it opens and every 20 s',
      () {
        clock = FakeClock(planted);
        return TerrariumGame(
          critters: const [],
          content: testContent,
          plants: const [],
          now: clock.call,
          onOpen: opens.add,
        );
      },
      (game) async {
        await game.ready();
        expect(opens, [planted.toUtc()]);
        for (var t = 0.0; t < 41; t += 0.5) {
          game.update(0.5);
        }
        expect(opens, hasLength(3));
        // A long frame (the app in the background) counts a second.
        game.update(600);
        expect(opens, hasLength(3));
      },
    );
  });

  testWidgets('the card shows the lines and a saying, and closes', (
    tester,
  ) async {
    final report = AwayReport(
      away: const Duration(hours: 3),
      happened: [AwayReport.grownUp('fern', 'Fern', 1)],
      waiting: [AwayReport.readyToGrow('Dotty')],
      quote: AwayReport.quotes.first,
    );
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              await WelcomeBackCard.show(
                context,
                report: report,
                content: testContent,
              );
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(WelcomeBackCard.title), findsOneWidget);
    expect(find.text('You were away 3 hours'), findsOneWidget);
    expect(find.text('Fern grew all the way up!'), findsOneWidget);
    expect(find.text('Dotty is ready to grow up!'), findsOneWidget);
    expect(find.textContaining(AwayReport.quotes.first.text), findsOneWidget);
    await tester.tap(find.text(WelcomeBackCard.letsGo));
    await tester.pumpAndSettle();
    expect(find.text(WelcomeBackCard.title), findsNothing);
    expect(closed, isTrue);
  });
}
