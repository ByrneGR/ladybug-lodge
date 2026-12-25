import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/away_report.dart';
import 'package:little_critters/world/deliveries.dart';
import 'package:little_critters/world/egg_warmth.dart';
import 'package:little_critters/world/field_book.dart';
import 'package:little_critters/world/letters.dart';
import 'package:little_critters/world/nursery.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

/// A morning, well clear of midnight wherever the tests run.
final morning = DateTime(2026, 12, 13, 10);

/// Scout's later eggs: her note once the bugs are grown, and the egg the
/// next day the player plays.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ladybug = testContent.critter('ladybug');
  final grown = ladybug.stages.length - 1;

  group('the rules', () {
    test('a play day is a calendar day the jar was opened on', () {
      var d = const Deliveries().opened(morning);
      expect(d.days, 1);
      d = d.opened(morning.add(const Duration(hours: 6)));
      expect(d.days, 1, reason: 'twice in a day is one play day');
      d = d.opened(morning.add(const Duration(days: 5)));
      expect(d.days, 2, reason: 'days away are not play days');
    });

    test('the note comes once every bug is grown and there is room', () {
      final d = const Deliveries().opened(morning);
      expect(d.noteDue(bugs: 1, room: true, allGrown: true), isTrue);
      expect(d.noteDue(bugs: 1, room: true, allGrown: false), isFalse);
      expect(d.noteDue(bugs: 4, room: false, allGrown: true), isFalse);
      expect(d.noteDue(bugs: 0, room: true, allGrown: true), isFalse);
      expect(
        d.noteCame().noteDue(bugs: 1, room: true, allGrown: true),
        isFalse,
        reason: 'one note at a time',
      );
    });

    test('the egg comes the play day after the note is read, not before', () {
      var d = const Deliveries().opened(morning).noteCame();
      expect(d.eggDue(room: true), isFalse, reason: 'unread');
      d = d.noteRead();
      expect(d.note, isFalse);
      expect(d.eggDue(room: true), isFalse, reason: 'the same day');
      d = d.opened(morning.add(const Duration(hours: 5)));
      expect(d.eggDue(room: true), isFalse, reason: 'still the same day');
      d = d.opened(morning.add(const Duration(days: 3)));
      expect(d.eggDue(room: true), isTrue);
      expect(d.eggDue(room: false), isFalse, reason: 'it waits for room');
      d = d.eggCame();
      expect(d.brought, 1);
      expect(d.eggDue(room: true), isFalse);
    });

    test('later eggs wait more play days after the last bug grows up', () {
      var d = const Deliveries(days: 6, brought: 1).grewUp();
      bool due() => d.noteDue(bugs: 2, room: true, allGrown: true);
      expect(due(), isFalse);
      d = Deliveries(days: 7, brought: 1, grownOn: d.grownOn);
      expect(due(), isFalse);
      d = Deliveries(days: 6 + Deliveries.gaps[1], brought: 1, grownOn: 6);
      expect(due(), isTrue);
    });

    test('is saved, and reads what it can without throwing', () {
      const d = Deliveries(
        days: 4,
        day: '2026-12-13',
        brought: 1,
        grownOn: 3,
        note: true,
        promisedOn: 4,
      );
      final back = Deliveries.fromJson(d.toJson());
      expect(back.toJson(), d.toJson());
      for (final bad in [
        <String, Object?>{},
        {'days': 'many', 'note': 3, 'promisedOn': -1},
      ]) {
        final read = Deliveries.fromJson(bad);
        expect(read.days, 0);
        expect(read.note, isFalse);
        expect(read.promisedOn, isNull);
      }
    });

    test('the second egg is always the Roly Poly; later ones hold a kind '
        'that hatches', () {
      for (var seed = 0; seed < 8; seed++) {
        final second = const Deliveries().pick(
          testContent.critters,
          raised: {'ladybug'},
          random: math.Random(seed),
        );
        expect(second!.id, 'roly_poly');
        final later = const Deliveries(brought: 1).pick(
          testContent.critters,
          raised: {'ladybug', 'roly_poly'},
          random: math.Random(seed),
        );
        expect(later!.hatches, isTrue);
      }
    });

    test('every letter has something to say', () {
      for (final l in [Letters.scout, Letters.coming, Letters.found]) {
        expect(Letters.body(l, food: 'Fern'), isNotEmpty, reason: l);
      }
      expect(Letters.namesFood(Letters.coming), isFalse);
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Deliveries> saved;
    late FieldBook book;
    var notes = 0;
    var eggs = 0;
    var visits = 0;

    TerrariumGame jar({
      int stage = 0,
      Deliveries deliveries = const Deliveries(),
      DateTime? lastOpen,
      bool flies = false,
      Nursling? also,
    }) {
      clock = FakeClock(morning);
      saved = [];
      book = FieldBook.empty;
      notes = 0;
      eggs = 0;
      visits = 0;
      return TerrariumGame(
          content: testContent,
          nursery: Nursery([
            Nursling(
              'ladybug',
              stage: stage,
              checkedAt: morning,
              arrivedAt: morning.subtract(const Duration(days: 3)),
              name: 'Dotty',
            ),
            ?also,
          ]),
          now: clock.call,
          random: math.Random(4),
          lastOpen: lastOpen,
          book: book,
          onBookChanged: (b) => book = b,
          deliveries: deliveries,
          onDeliveriesChanged: saved.add,
        )
        ..scoutFlies = flies
        ..onScoutNote = (() => notes++)
        ..onScoutVisit = (() => visits++)
        ..onScoutLeft = (() => visits += 10)
        ..onScoutEgg = ((_) => eggs++);
    }

    /// A few grow checks' worth of frames.
    Future<void> tick(TerrariumGame game, [int seconds = 3]) async {
      for (var i = 0; i < seconds * 2; i++) {
        game.update(0.6);
        await game.growing;
      }
    }

    testWithGame<TerrariumGame>(
      'a grown bug: her note lies waiting, and its egg comes the next day',
      () => jar(stage: grown),
      (game) async {
        await game.ready();
        expect(game.deliveries!.days, 1);
        expect(game.noteWaiting, isTrue);
        expect(game.critterSprites, hasLength(1));

        game.readNote();
        expect(game.noteWaiting, isFalse);
        expect(book.keepsakes.single.letter, Letters.coming);
        expect(saved.last.promisedOn, 1);

        // Later the same day: nothing yet.
        clock.wind(const Duration(hours: 4));
        await tick(game);
        expect(game.critterSprites, hasLength(1));

        // The next day it's played, however far off: the egg, with her
        // letter tied on.
        clock.wind(const Duration(days: 2));
        await tick(game);
        await game.ready();
        expect(game.critterSprites, hasLength(2));
        final egg = game.critterSprites.last;
        expect(egg.egg, isNotNull);
        expect(egg.type.id, 'roly_poly', reason: 'the second bug she brings');
        expect(game.letterOf(egg), Letters.found);
        expect(eggs, 1);
        expect(saved.last.brought, 1);

        // And no second note while there's one to raise.
        clock.wind(const Duration(days: 1));
        await tick(game);
        expect(game.noteWaiting, isFalse);
        expect(game.critterSprites, hasLength(2));
      },
    );

    testWithGame<TerrariumGame>(
      'the Roly Poly hatches all grown, named, and counts as grown up for '
      'her next note',
      () => jar(
        stage: grown,
        deliveries: Deliveries(
          days: 2,
          day: Deliveries.dayOf(morning),
          brought: 1,
        ),
        also: Nursling(
          'roly_poly',
          checkedAt: morning,
          arrivedAt: morning.subtract(const Duration(hours: 1)),
          warmed: EggWarmth.warmingsToHatch,
        ),
      ),
      (game) async {
        await game.ready();
        final roly = game.critterSprites.last;
        expect(roly.egg, isNotNull);
        expect(game.noteWaiting, isFalse, reason: 'one to raise at a time');
        expect(game.tapEgg(roly), isTrue);
        for (var t = 0.0; roly.egg != null && t < 5; t += 1 / 60) {
          game.update(1 / 60);
          await game.hatched;
        }
        expect(roly.egg, isNull);
        expect(roly.stage, same(roly.type.grown));
        expect(roly.type.names, contains(game.nameOf(roly)));
        expect(book.crossed, contains(BookPage.bug(roly.type).id));
        expect(BookPage.bug(roly.type).headline, 'Hatched!');
        expect(saved.last.grownOn, 2);
      },
    );

    testWithGame<TerrariumGame>(
      'an egg promised is there as the jar opens, and the card says so',
      () => jar(
        stage: grown,
        deliveries: Deliveries(
          days: 3,
          day: Deliveries.dayOf(morning.subtract(const Duration(days: 1))),
          promisedOn: 3,
        ),
        lastOpen: morning.subtract(const Duration(days: 1)).toUtc(),
      ),
      (game) async {
        await game.ready();
        expect(game.critterSprites, hasLength(2));
        expect(game.nursery!.critters.last.letter, Letters.found);
        expect(eggs, 0, reason: 'it was simply there');
        expect(game.welcomeBack!.waiting, contains(AwayReport.scoutCame));
      },
    );

    testWithGame<TerrariumGame>(
      'she brings a promised egg herself: in at the window, down to the '
      'moss, the egg set down, and off',
      () => jar(
        stage: grown,
        deliveries: Deliveries(
          days: 3,
          day: Deliveries.dayOf(morning.subtract(const Duration(days: 1))),
          promisedOn: 3,
        ),
        lastOpen: morning.subtract(const Duration(days: 1)).toUtc(),
        flies: true,
      ),
      (game) async {
        await game.ready();
        expect(game.critterSprites, hasLength(1), reason: 'not just there');
        expect(
          game.welcomeBack?.waiting ?? [],
          isNot(contains(AwayReport.scoutCame)),
        );
        for (var i = 0; i < 10 && game.scoutVisit == null; i++) {
          game.update(0.1);
          await game.growing;
        }
        final visit = game.scoutVisit!;
        expect(visits, 1);
        final track = visit.track;
        Future<void> until(String event, [double after = 0]) async {
          for (
            var i = 0;
            i < 400 && visit.time < track.events[event]! + after;
            i++
          ) {
            game.update(0.1);
          }
          await game.ready();
        }

        // Far off she's out past the glass, behind the window's frame.
        game.update(0.5);
        expect(visit.inRoom, isFalse);
        expect(visit.priority, Depth.outside);
        expect(visit.at.dy, lessThan(TerrariumArt.windowPanes.first.bottom));

        final bug = game.critterSprites.single;
        final far = (bug.at - visit.restAt).distance;

        await until('sill', 0.5);
        expect(saved.where((d) => d.brought > 0), isEmpty, reason: 'not yet');

        // The egg comes to rest on a free spot, and is the real one then.
        await until('rest', 0.3);
        expect(game.critterSprites, hasLength(2));
        final egg = game.critterSprites.last;
        expect(egg.egg, isNotNull);
        expect((egg.at - visit.restAt).distance, lessThan(1));
        expect(game.letterOf(egg), Letters.found);
        expect(eggs, 1);
        expect(saved.last.brought, 1);
        expect(visit.eggArrived, isTrue);

        // The bug comes over to see, and stands by the egg, not on it.
        await until('lift');
        final near = (bug.at - visit.restAt).distance;
        expect(near, lessThan(far));
        // From far off it may still be on its last steps as she lifts off.
        for (var i = 0; i < 40 && bug.wander.walking; i++) {
          game.update(0.1);
        }
        expect((bug.at - visit.restAt).distance, inInclusiveRange(16, 60));

        await until('gone');
        game.update(0.1);
        expect(game.scoutVisit, isNull);
        expect(visits, 11, reason: 'the screen is told she left');
        expect(visit.isMounted, isFalse);
        // And she doesn't come again for it.
        clock.wind(const Duration(days: 1));
        await tick(game);
        expect(game.scoutVisit, isNull);
        expect(game.critterSprites, hasLength(2));
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion her egg is simply there',
      () => jar(
        stage: grown,
        deliveries: Deliveries(
          days: 3,
          day: Deliveries.dayOf(morning.subtract(const Duration(days: 1))),
          promisedOn: 3,
        ),
        lastOpen: morning.subtract(const Duration(days: 1)).toUtc(),
        flies: true,
      )..reduceMotion = true,
      (game) async {
        await game.ready();
        expect(game.critterSprites, hasLength(2));
        expect(game.scoutVisit, isNull);
      },
    );

    testWithGame<TerrariumGame>(
      'come while the jar is open, her note blows in like a leaf and lands',
      () => jar(
        stage: grown,
        deliveries: Deliveries(
          days: 1,
          day: Deliveries.dayOf(morning),
          brought: 1,
          grownOn: 1,
        ),
      ),
      (game) async {
        await game.ready();
        expect(game.scoutNote, isNull, reason: 'not due yet');
        for (var day = 0; day < Deliveries.gaps[1]; day++) {
          clock.wind(const Duration(days: 1));
          await tick(game, 2);
        }
        await game.ready();
        final note = game.scoutNote!;
        expect(notes, 1);
        expect(note.landed, isFalse);
        game.update(0.1);
        expect(note.box.bottom, lessThan(note.at.dy - 100), reason: 'up high');
        for (var t = 0.0; t < note.blowTime + 1; t += 0.1) {
          game.update(0.1);
        }
        expect(note.landed, isTrue);
        expect(note.box.bottom, closeTo(note.at.dy, 2));
        expect(note.box.center.dx, closeTo(note.at.dx, 2));
        expect(game.noteAt(note.box.center), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'no note while a bug is still growing up',
      () => jar(stage: 1),
      (game) async {
        await game.ready();
        await tick(game);
        expect(game.noteWaiting, isFalse);
        expect(notes, 0);
      },
    );
  });
}
