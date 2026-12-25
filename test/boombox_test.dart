import 'dart:io';
import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/bug_note.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/cds.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/dance.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/move_in.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 13, 9);

/// The boombox, its CDs, and the bugs dancing to them
/// (`docs/boombox-plan.md`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final boombox = testContent.thing('boombox')!;
  final cds = testContent.cds.toList();
  final bundled = cds.firstWhere((c) => c.bundled);
  final bought = cds.firstWhere((c) => !c.bundled);

  group('the content', () {
    test('the boombox is a thing that plays music and fills Friends', () {
      expect(boombox.isBoombox, isTrue);
      expect(boombox.fills, Stat.friends);
      expect(boombox.frames.take(2), ['rest', 'beat']);
      expect(boombox.price, isNotNull);
      expect(boombox.bounces, isFalse);
      expect(boombox.isBed, isFalse);
    });

    test('every CD has its song and disc; one comes with the boombox', () {
      expect(cds.length, greaterThanOrEqualTo(3));
      expect(cds.where((c) => c.bundled), hasLength(1));
      for (final cd in cds) {
        expect(File('assets/${cd.song}').existsSync(), isTrue, reason: cd.id);
        expect(
          File('assets/images/${cd.picture}').existsSync(),
          isTrue,
          reason: cd.id,
        );
        expect(cd.dance, isNotEmpty);
        // The song lasts as long as its beats say (its loop played over).
        expect(cd.length, closeTo(cd.beats * 60 / cd.bpm, 1e-9));
        if (!cd.bundled) expect(cd.price, greaterThan(0));
      }
      // Each dances its own dance.
      final dances = {for (final cd in cds) cd.dance.toString()};
      expect(dances, hasLength(cds.length));
    });
  });

  group('a dance', () {
    Dance dance({
      double start = 0,
      double lag = 0,
      bool gentle = false,
      List<DanceStep> steps = const [
        (move: DanceMove.hop, beats: 2),
        (move: DanceMove.spin, beats: 2),
        (move: DanceMove.sway, beats: 2),
      ],
    }) => Dance(
      from: const Offset(100, 200),
      facing: Facing.right,
      steps: steps,
      beat: 0.5,
      length: 10,
      start: start,
      lag: lag,
      gentle: gentle,
    );

    test('hops on the beat, spins round and sways from side to side', () {
      final d = dance();
      // Halfway through a hop's beat it's up in the air, beaming.
      d.update(0.25);
      expect(d.now!.move, DanceMove.hop);
      expect(d.lift, greaterThan(Dance.hopHeight * 0.9));
      expect(d.pose, CritterPose.happy);
      // A spin turns it the other way each beat.
      d.update(1.0);
      expect(d.now!.move, DanceMove.spin);
      expect(d.facingNow, Facing.left);
      expect(d.pose, CritterPose.front);
      // Swaying, it steps aside of where it stands.
      d.update(1.5);
      expect(d.now!.move, DanceMove.sway);
      expect(d.at.dx, isNot(100));
      expect(d.at.dy, 200);
    });

    test('a canon\'s later dancer waits its lag, then dances behind', () {
      final d = dance(lag: 1);
      d.update(0.5);
      expect(d.waiting, isTrue);
      expect(d.now, isNull);
      expect(d.pose, CritterPose.rest);
      d.update(0.75);
      expect(d.waiting, isFalse);
      expect(d.now!.move, DanceMove.hop);
    });

    test('it ends with the song, or when stopped', () {
      final d = dance(start: 9.9);
      expect(d.done, isFalse);
      d.update(0.2);
      expect(d.done, isTrue);
      final e = dance()..stop();
      expect(e.done, isTrue);
    });

    test('with Reduce Motion it makes the faces but stays put', () {
      final d = dance(gentle: true);
      for (var t = 0.0; t < 3; t += 0.05) {
        d.update(0.05);
        expect(d.lift, 0);
        expect(d.at, const Offset(100, 200));
        expect(d.facingNow, Facing.right);
      }
    });

    test('the boombox pumps on each beat', () {
      expect(Dance.onBeat(0.01, 0.5), isTrue);
      expect(Dance.onBeat(0.25, 0.5), isFalse);
      expect(Dance.onBeat(1.02, 0.5), isTrue);
    });
  });

  test('the CDs bought and the one in the boombox are saved', () {
    final g = Garden(
      const [],
      things: [Thing('boombox', plot: 'r3c1')],
      cds: [bought.id],
      cd: bought.id,
    );
    final back = Garden.fromJson(g.toJson())!;
    expect(back.cds, [bought.id]);
    expect(back.cd, bought.id);
    expect(Garden.fromJson({'plants': [], 'cds': 'junk'})!.cds, isEmpty);
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> nurseries;
    late List<Garden> gardens;

    Nursling baby({DateTime? jumpedAt}) => Nursling(
      'ladybug',
      stage: 1,
      fedUntil: arrived.add(const Duration(hours: 4)),
      checkedAt: arrived,
      arrivedAt: arrived.subtract(const Duration(hours: 1)),
      jumpedAt: jumpedAt,
    );

    TerrariumGame jar({
      List<Thing> things = const [],
      Wallet wallet = const Wallet(100),
      Nursling? bug,
    }) {
      clock = FakeClock(arrived);
      nurseries = [];
      gardens = [];
      return TerrariumGame(
        content: testContent,
        plants: const [],
        things: things,
        nursery: Nursery([bug ?? baby()]),
        now: clock.call,
        random: math.Random(3),
        wallet: wallet,
        onNurseryChanged: nurseries.add,
        onGardenChanged: gardens.add,
      );
    }

    testWithGame<TerrariumGame>(
      'without a boombox there are no CDs to play, and none to buy',
      jar,
      (game) async {
        await game.ready();
        expect(game.ownedCds, isEmpty);
        expect(game.whyNoCd(bought), 'Needs the boombox');
        expect(game.buyCd(bought), 'Needs the boombox');
      },
    );

    testWithGame<TerrariumGame>(
      'the boombox comes with a CD; more are bought with dew and saved',
      () => jar(things: [Thing('boombox', plot: 'r3c1')]),
      (game) async {
        await game.ready();
        expect(game.ownedCds.map((c) => c.id), [bundled.id]);
        expect(game.cdIn!.id, bundled.id);
        expect(game.whyNoCd(bundled), 'Yours');
        expect(game.buyCd(bought), isNull);
        expect(game.wallet!.dew, 100 - bought.price!);
        expect(game.ownsCd(bought), isTrue);
        expect(gardens.last.cds, [bought.id]);
        expect(game.whyNoCd(bought), 'Yours');
      },
    );

    testWithGame<TerrariumGame>(
      'a CD the bank can\'t pay for says how much more',
      () => jar(
        things: [Thing('boombox', plot: 'r3c1')],
        wallet: const Wallet(1),
      ),
      (game) async {
        await game.ready();
        expect(game.whyNoCd(bought), Wallet.needMore(bought.price! - 1));
      },
    );

    testWithGame<TerrariumGame>(
      'played, the bugs come over and dance, and dancing a song through '
      'makes them friendlier',
      () => jar(things: [Thing('boombox', plot: 'r3c1')]),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        CdKind? playing;
        game.onMusic = (cd) => playing = cd;
        expect(game.playCd(bundled), isTrue);
        expect(playing, bundled);
        expect(game.party, isNotNull);
        var danced = false, pumped = false;
        for (var t = 0.0; t < bundled.length + 20; t += 1 / 30) {
          game.update(1 / 30);
          danced |= !(c.wander.dancing?.waiting ?? true);
          pumped |= game.boombox!.pumping;
          if (game.party == null && !c.wander.dancer) break;
        }
        expect(danced, isTrue);
        expect(pumped, isTrue);
        expect(game.party, isNull, reason: 'the song ended');
        expect(playing, isNull);
        expect(game.nurslingOf(c)!.stats.blocks(Stat.friends), 2);
        expect(nurseries.last.critters.single.stats.blocks(Stat.friends), 2);
        expect(gardens.last.cd, bundled.id);
        expect(
          statNote(
            Stat.friends,
            game.nurslingOf(c)!,
            null,
            testContent.things,
            game.gardenTime,
            have: [boombox],
          ),
          startsWith('Dances again in'),
        );
      },
    );

    testWithGame<TerrariumGame>(
      'played, a bug out on a walk turns off it and dashes over',
      () => jar(things: [Thing('boombox', plot: 'r3c1')]),
      (game) async {
        await game.ready();
        final w = game.critterSprites.single.wander;
        // Off on a walk to the node farthest from the boombox.
        final foot = game.boombox!.foot;
        final far = game.map.nodes
            .where((n) => game.map.route(w.node, n.id) != null)
            .reduce(
              (a, b) => (a.at - foot).distance > (b.at - foot).distance ? a : b,
            );
        w.walkTo(far.id, pauses: false);
        for (var i = 0; i < 30; i++) {
          game.update(1 / 30);
        }
        expect(w.walking, isTrue);
        final strolling = w.arrivesIn;
        game.playCd(bundled);
        for (var i = 0; i < 12 && !w.dancer; i++) {
          game.update(1 / 30);
        }
        expect(w.dancer, isTrue, reason: 'it comes at once');
        expect(w.goal, isNot(far.id));
        var took = 0.0;
        while (w.dancing == null && took < 30) {
          game.update(1 / 30);
          took += 1 / 30;
        }
        expect(w.dancing, isNotNull);
        // Quicker back than the stroll out would have taken.
        expect(took, lessThan(strolling));
      },
    );

    testWithGame<TerrariumGame>(
      'stopped, the dancers stop where they are, and fill nothing',
      () => jar(things: [Thing('boombox', plot: 'r3c1')]),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        game.playCd(bundled);
        for (
          var t = 0.0;
          t < bundled.length && !(c.wander.dancing != null);
          t += 1 / 30
        ) {
          game.update(1 / 30);
        }
        expect(c.wander.dancing, isNotNull);
        game.stopMusic();
        game.update(1 / 30);
        expect(c.wander.dancer, isFalse);
        expect(game.party, isNull);
        expect(game.nurslingOf(c)!.stats.blocks(Stat.friends), 1);
      },
    );

    testWithGame<TerrariumGame>(
      'placed, the ants carry it in like movers, set it down and scamper off',
      jar,
      (game) async {
        await game.ready();
        final built = <String>[];
        game.onThingBuilt = (k) => built.add(k.id);
        final plot = game.openSpotsFor(boombox).first;
        expect(await game.placeOn(boombox, plot), isNull);
        // Not built: it's ready-made.
        expect(game.beingBuilt, isNull);
        expect(game.carpenterAnts, isEmpty);
        expect(game.ladder, isNull);
        final thing = game.beingDelivered!;
        expect(game.movers, hasLength(2));
        // On its way in it can't be played, picked or moved.
        expect(game.boombox, isNull);
        expect(game.playCd(bundled), isFalse);
        expect(game.thingAt(thing.foot.translate(0, -10)), isNull);
        final move = game.moveIns.single.move;
        var carried = false;
        for (var i = 0; i < 60 * 50 && !move.gone; i++) {
          game.update(1 / 60);
          if (move.phase == MovePhase.carry) {
            carried = true;
            // Carried between them, Randy in front facing it.
            final (randy, chip) = (move.pose(0), move.pose(1));
            final mid = (randy.at + chip.at) / 2;
            // (Easing onto its plot round the last corner, a little off it.)
            expect((thing.carried!.at - mid).distance, lessThan(20));
            expect((randy.at - chip.at).distance, lessThanOrEqualTo(79));
            expect(randy.frame, startsWith('lug'));
          }
          if (!move.delivered) expect(game.boombox, isNull);
        }
        expect(carried, isTrue);
        expect(move.gone, isTrue);
        expect(game.movers, isEmpty);
        expect(game.moveIns, isEmpty);
        expect(built, ['boombox']);
        expect(game.boombox, same(thing));
        expect(thing.carried, isNull);
        expect(game.playCd(bundled), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'at load a boombox is just there',
      () => jar(
        things: [Thing('boombox', plot: 'r3c1', placedAt: arrived)],
      ),
      (game) async {
        await game.ready();
        expect(game.movers, isEmpty);
        expect(game.boombox, isNotNull);
      },
    );
  });
}
