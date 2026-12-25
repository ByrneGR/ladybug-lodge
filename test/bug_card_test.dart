import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/bug_closeups.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/bug_card.dart';
import 'package:little_critters/bug_portrait.dart';
import 'package:little_critters/pixel_sprite.dart';
import 'package:little_critters/portrait_view.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:material_ui/material_ui.dart';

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

  test('how old it is, in the biggest unit that fits', () {
    String after(Duration d) => ageLabel(arrived, arrived.add(d));
    expect(after(const Duration(seconds: 20)), 'Brand new');
    expect(after(const Duration(seconds: -20)), 'Brand new');
    expect(after(const Duration(minutes: 1)), '1 minute old');
    expect(after(const Duration(hours: 5)), '5 hours old');
    expect(after(const Duration(days: 13)), '13 days old');
    expect(after(const Duration(days: 15)), '2 weeks old');
  });

  test('up close, every stage out of its egg moves in one smooth piece', () {
    double seconds(Duration d) => d.inMilliseconds / 1000;
    for (final stage in ladybug.stages.skip(1)) {
      final sheet = stage.look.sprite.split('/').last.split('.').first;
      final closeup = BugCloseup.of[sheet]!;
      for (final move in [closeup.idle, closeup.cheer, closeup.nap]) {
        expect(move, everyElement(inInclusiveRange(0, closeup.frames - 1)));
      }
      // Its moves fill their time, so none loops early or stops short.
      const fps = BugCloseup.fps;
      expect(closeup.idle.length / fps, seconds(BugPortrait.loop));
      expect(closeup.cheer.length / fps, seconds(BugPortrait.cheer));
      expect(closeup.idle.length % closeup.nap.length, 0);
      // A hop starts and ends standing, as the idle begins.
      expect(closeup.cheer.first, closeup.idle.first);
      expect(closeup.cheer.last, closeup.idle.first);
      // Its breath isn't drawn (the card swells the picture), so till its
      // first blink the art holds still: no pixels shimmer or step.
      expect(closeup.idle.take(72).toSet(), hasLength(1), reason: sheet);
    }
    // A breath: in, held, out and a rest, round and round.
    expect(BugPortrait.breathAt(0), 0);
    expect(BugPortrait.breathAt(0.2), inExclusiveRange(0, 1));
    expect(BugPortrait.breathAt(0.45), 1);
    expect(BugPortrait.breathAt(0.98), 0);
    expect(BugPortrait.breathAt(1.45), 1);
    expect(BugPortrait.liftAt(0), 0);
    expect(BugPortrait.liftAt(seconds(BugPortrait.cheer)), 0);
    expect(
      BugPortrait.liftAt((BugCloseup.airFrom + BugCloseup.airTo) / 2),
      closeTo(BugPortrait.hop, 0.01),
    );
  });

  group('the view behind it', () {
    test('clouds drift round their strip, glints come and go, a boat '
        'sails now and then', () {
      final period = TerrariumArt.cloudBands.first.period;
      expect(PortraitView.cloudShift(0, 3), 0);
      expect(PortraitView.cloudShift(10, 3), closeTo(14, 0.2));
      // To the nearest physical pixel, and round again.
      expect(PortraitView.cloudShift(0.1, 3) * 3 % 1, 0);
      final speed = TerrariumArt.cloudBands.first.speed;
      expect(PortraitView.cloudShift(period / speed + 10, 3), closeTo(14, 0.5));

      final water = [
        for (var x = 0; x < 20; x++) (at: Offset(200.0 + 2 * x, 70), shore: 9),
      ];
      final seen = <Offset>{};
      var most = 0;
      for (var s = 0.0; s < 30; s += 0.05) {
        final glints = PortraitView.glintsAt(s, water);
        most = math.max(most, glints.length);
        seen.addAll(glints.map((g) => g.at));
        expect(glints.every((g) => !g.done), isTrue);
      }
      expect(most, inInclusiveRange(1, PortraitView.glintSlots));
      expect(seen.length, greaterThan(5));
      expect(PortraitView.glintsAt(3, const []), isEmpty);

      final early = PortraitView.boatAt(5)!, later = PortraitView.boatAt(15)!;
      expect(later.at.dx, greaterThan(early.at.dx));
      expect(PortraitView.boatAt(PortraitView.boatEvery - 1), isNull);
    });

    testWidgets('moves over the painted view; still, only the clouds show', (
      tester,
    ) async {
      final art = (await tester.runAsync(ViewArt.load))!;
      addTearDown(art.dispose);
      const size = Size(300, 150);
      Future<Uint8List> shot(double s, {bool still = false}) async {
        final recorder = ui.PictureRecorder();
        PortraitView(
          art: art,
          seconds: () => s,
          origin: const Offset(190, 38),
          pixel: 3,
          ratio: 1,
          rows: 48,
          still: still,
        ).paint(Canvas(recorder), size);
        final image = recorder.endRecording().toImageSync(300, 150);
        final bytes = await tester.runAsync(image.toByteData);
        image.dispose();
        return bytes!.buffer.asUint8List();
      }

      int drawn(Uint8List rgba, {required bool sky}) {
        // The horizon's row 64 of the art, 26 rows down at three each.
        final rows = sky ? (0, 78) : (78, 150);
        var n = 0;
        for (var i = rows.$1 * 300; i < rows.$2 * 300; i++) {
          if (rgba[i * 4 + 3] > 0) n++;
        }
        return n;
      }

      // A wave's up the island's rocks at ten seconds.
      final a = await shot(10), b = await shot(12.2);
      expect(drawn(a, sky: true), greaterThan(500));
      expect(drawn(a, sky: false), greaterThan(0));
      expect(a, isNot(b));
      final held = await shot(2, still: true);
      expect(held, await shot(40, still: true));
      expect(drawn(held, sky: true), greaterThan(500));
      expect(drawn(held, sky: false), 0);
    });
  });

  group('the card', () {
    Future<void> show(
      WidgetTester tester, {
      required CritterStage stage,
      Stats stats = const Stats(),
      Duration fedFor = Duration.zero,
      bool still = false,
      Size size = const Size(390, 844),
      VoidCallback? onPlay,
      VoidCallback? onRename,
      VoidCallback? onGetThing,
      VoidCallback? onGrow,
      VoidCallback? onClose,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, disableAnimations: still),
            child: Scaffold(
              body: BugCard(
                type: ladybug,
                stage: stage,
                name: 'Lady Penelope Spots',
                onRename: onRename,
                nursling: Nursling(
                  'ladybug',
                  stage: ladybug.stages.indexOf(stage),
                  checkedAt: arrived,
                  arrivedAt: arrived,
                  fedFor: fedFor,
                  stats: stats,
                ),
                food: [
                  for (final p in testContent.plants)
                    if (ladybug.eats.contains(p.id)) p,
                ],
                now: arrived.add(const Duration(days: 3)),
                things: testContent.things,
                onPlay: onPlay,
                onGetThing: onGetThing,
                canGrow: onGrow != null,
                onGrow: onGrow,
                onClose: onClose ?? () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('its name, stage, age, stats and food', (tester) async {
      final did = <String>[];
      await show(
        tester,
        stage: baby,
        stats: const Stats(friends: 3),
        onPlay: () => did.add('play'),
        onRename: () => did.add('rename'),
        onGetThing: () => did.add('get'),
        onClose: () => did.add('close'),
      );
      expect(find.text('Lady Penelope Spots'), findsOneWidget);
      expect(find.bySemanticsLabel('Baby Ladybug, stage 1 of 3'), findsOne);
      expect(find.text('3 days old'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Friends: 3 of 5')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Happy: 1 of 5, needs 2 to grow')),
        findsOneWidget,
      );
      expect(find.text('Fittonia'), findsOneWidget);
      expect(find.text('Fern'), findsOneWidget);
      // Only the stat it needs, with nothing to fill it, offers a thing.
      await tester.tap(find.text(BugCard.getOneLabel));
      await tester.tap(find.byTooltip('Rename'));
      await tester.ensureVisible(find.text('Play hide and seek'));
      await tester.tap(find.text('Play hide and seek'));
      await tester.tap(find.byTooltip('Close'));
      expect(did, ['get', 'rename', 'play', 'close']);
    });

    testWidgets('its meals stay in a row, one part done', (tester) async {
      await show(tester, stage: baby, fedFor: baby.sipTime! * 1.5);
      final slots = [
        for (var i = 0; i < baby.sips; i++)
          tester.getRect(find.byKey(ValueKey('sip-slot-$i'))),
      ];
      expect({for (final r in slots) r.top}, hasLength(1));
      expect({for (final r in slots) r.width}, hasLength(1));
    });

    testWidgets('fits a small phone, ready to grow', (tester) async {
      var grew = false;
      await show(
        tester,
        stage: baby,
        size: const Size(320, 568),
        onPlay: () {},
        onGetThing: () {},
        onGrow: () => grew = true,
      );
      expect(tester.takeException(), isNull);
      final button = find.text('Grow Lady Penelope Spots');
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      expect(grew, isTrue);
    });

    testWidgets('tapped up close, it gives a hop; still, with Reduce '
        'Motion, nothing moves', (tester) async {
      // How much taller its breath has it, as a share.
      double swell() {
        final sprite = find.descendant(
          of: find.byType(BugPortrait),
          matching: find.byType(PixelSprite),
        );
        final around = find.ancestor(
          of: sprite,
          matching: find.byType(Transform),
        );
        return tester.widget<Transform>(around.first).transform.storage[5];
      }

      await show(tester, stage: grown);
      expect(tester.hasRunningAnimations, isTrue);
      // Its hop over, it's breathing in.
      await tester.pump(const Duration(milliseconds: 600));
      expect(swell(), greaterThan(1.01));
      await tester.tap(find.byType(BugPortrait));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await show(tester, stage: grown, still: true);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(swell(), 1);
    });
  });
}
