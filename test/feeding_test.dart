import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/hunger_bubble.dart';
import 'package:little_critters/scene/nectar_treat.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/cheer.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/wallet.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock;

final arrived = DateTime.utc(2026, 12, 5, 9);

/// Feeding the jar's critters nectar, and their growing up while fed.
void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();
  const dt = 1 / 60;
  final ladybug = growingContent.critter('ladybug');
  final growUp = ladybug.stages.first.growTime!;

  group('a critter fed nectar', () {
    Wander resting({bool reduceMotion = false}) => Wander(
      map: TerrariumMap.planter,
      node: 'middleWest',
      random: math.Random(1),
      reduceMotion: reduceMotion,
    );

    test('looks out, opens wide for the drop, chews, then hops for joy '
        'licking its lips, with hearts', () {
      final w = resting();
      final at = w.at;
      expect(w.eat(), isTrue);
      final poses = <CritterPose>[];
      var top = 0.0, sawDrop = false, sawHearts = false;
      double? lastDrop;
      for (var t = 0.0; t < Cheer.sipFor + dt; t += dt) {
        final c = w.cheering;
        if (c != null && (poses.isEmpty || poses.last != w.pose)) {
          poses.add(w.pose);
        }
        if (c?.drop case final k?) {
          sawDrop = true;
          expect(w.pose, CritterPose.gulp, reason: 'its mouth is open');
          if (lastDrop != null) expect(k, greaterThanOrEqualTo(lastDrop));
          lastDrop = k;
        }
        if (c?.hearts != null) sawHearts = true;
        w.update(dt);
        if (w.lift > top) top = w.lift;
        expect(w.at, at, reason: 'it eats on its spot');
      }
      expect(sawDrop, isTrue);
      expect(sawHearts, isTrue);
      expect(top, closeTo(Cheer.hopHeight, 0.1), reason: 'a hop for joy');
      expect(poses.first, CritterPose.front);
      expect(poses[1], CritterPose.gulp);
      // It chews, bobbing, a few times.
      final chews = poses.where((p) => p == CritterPose.munchDown).length;
      expect(chews, greaterThanOrEqualTo(2));
      final yum = poses.indexOf(CritterPose.yum);
      expect(yum, greaterThan(poses.lastIndexOf(CritterPose.munch)));
      // Licking its lips at the top of its hop, stretched either side.
      expect(poses.sublist(yum - 2, yum + 2), [
        CritterPose.crouch,
        CritterPose.stretch,
        CritterPose.yum,
        CritterPose.stretch,
      ]);
      expect(poses.last, CritterPose.blinkHalf);
      expect(w.cheering, isNull);
    });

    test('with Reduce Motion, just the faces: no hop, drop or hearts', () {
      final w = resting(reduceMotion: true)..eat();
      final poses = <CritterPose>{};
      for (var t = 0.0; t < Cheer.sipFor + dt; t += dt) {
        final c = w.cheering;
        if (c != null) {
          poses.add(w.pose);
          expect(c.drop, isNull);
          expect(c.hearts, isNull);
        }
        w.update(dt);
        expect(w.lift, 0);
      }
      expect(poses, containsAll(CritterPose.eating));
    });

    test('not while it\'s already beaming', () {
      final w = resting()..cheer(toward: Facing.right);
      expect(w.eat(), isFalse);
    });

    test('holding for nectar, it stops on its way and looks up hopefully, '
        'then carries on', () {
      final w = resting()..walkTo('front', pauses: false);
      for (var t = 0.0; t < 1; t += dt) {
        w.update(dt);
      }
      expect(w.walking, isTrue);
      w.hold = true;
      w.update(dt);
      final at = w.at;
      for (var t = 0.0; t < 3; t += dt) {
        w.update(dt);
        expect(w.at, at, reason: 'it holds still');
        expect(
          w.pose,
          anyOf(CritterPose.curious, CritterPose.blink, CritterPose.blinkHalf),
        );
      }
      w.hold = false;
      for (var t = 0.0; w.walking && t < 30; t += dt) {
        w.update(dt);
      }
      expect(w.node, 'front');
    });

    test('resting, it doesn\'t set off while holding', () {
      final w = resting()..hold = true;
      for (var t = 0.0; t < 60; t += dt) {
        w.update(dt);
        expect(w.travelling, isFalse);
      }
    });
  });

  group('in the jar', () {
    late FakeClock clock;
    late List<Nursery> saved;
    late List<Wallet> wallets;

    TerrariumGame jar(Nursery? nursery) {
      clock = FakeClock(arrived);
      saved = [];
      return TerrariumGame(
        content: growingContent,
        plants: grownMushroom,
        nursery: nursery,
        now: clock.call,
        random: math.Random(3),
        onNurseryChanged: saved.add,
      );
    }

    ui.Offset middleOf(TerrariumGame game, CritterSprite c) =>
        c.hitBox(zoom: game.fit?.zoom ?? 1).center;

    testWithGame<TerrariumGame>(
      'a first jar has one hungry young ladybug, saved at load',
      () => jar(Nursery.starting(arrived)),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.stage.name, 'young');
        expect(c.wander.canFly, isFalse);
        expect(game.isHungry(c), isTrue);
        expect(game.canEat(c), isTrue);
        expect(game.hungerBubbles.single.showing, isTrue);
        expect(saved, hasLength(1));
        expect(saved.single.critters.single.stage, 0);
      },
    );

    testWithGame<TerrariumGame>(
      'a ladybug fed long enough while the jar was shut opens ready, '
      'glowing for its card',
      () => jar(
        Nursery([
          Nursling(
            'ladybug',
            fedFor: growUp - const Duration(hours: 1),
            fedUntil: arrived.add(const Duration(hours: 3)),
            checkedAt: arrived.subtract(const Duration(hours: 5)),
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.stage.name, 'young');
        expect(c.ready, isTrue);
        expect(game.readyToGrow(c), isTrue);
        expect(game.canEat(c), isFalse, reason: 'it has had its fill');
        expect(saved.single.critters.single.stage, 0);
        // It glows gold, halo and stars and all, and draws cleanly.
        game.update(0.5);
        expect(c.glow, greaterThan(0));
        final canvas = ui.Canvas(ui.PictureRecorder());
        c.render(canvas);
        expect(canvas.getSaveCount(), 1);
        // A tap on it only cheers: it grows up from its card's button.
        game.setDevicePixelRatio(3);
        game.onGameResize(Vector2(402, 874));
        final fit = game.fit!;
        final shell = c.hitBox(zoom: fit.zoom).center;
        expect(game.critterAt(shell), c);
        game.tapAt(fit.artOrigin + shell * fit.zoom);
        await Future<void>.delayed(Duration.zero);
        expect(c.stage.name, 'young');
        expect(game.readyToGrow(c), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'a hungry one doesn\'t grow, however long the jar is shut',
      () => jar(
        Nursery([
          Nursling(
            'ladybug',
            fedFor: growUp - const Duration(minutes: 1),
            checkedAt: arrived.subtract(const Duration(days: 9)),
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        expect(game.critterSprites.single.stage.name, 'young');
      },
    );

    testWithGame<TerrariumGame>(
      'it grows up while the jar is open, with a pop, and starts flying',
      () => jar(
        Nursery([
          Nursling(
            'ladybug',
            fedFor: growUp - const Duration(minutes: 1),
            fedUntil: arrived.add(const Duration(hours: 4)),
            checkedAt: arrived,
          ),
        ]),
      ),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        final oldSlot = c.slot;
        expect(c.stage.name, 'young');
        clock.wind(const Duration(minutes: 2));
        game.update(TerrariumGame.growCheckEvery);
        await game.growing;
        await Future<void>.delayed(Duration.zero);
        expect(c.stage.name, 'young', reason: 'it waits for a tap');
        expect(c.ready, isTrue);
        expect(c.shining, isTrue);
        // It glows, ready, and waits for a tap; tapped once it's on the
        // ground and not busy, it grows up.
        for (var i = 0; i < 200 && !game.growUp(c); i++) {
          game.update(TerrariumGame.growCheckEvery);
          await game.growing;
        }
        await game.grewUp;
        expect(c.ready, isFalse);
        expect(c.stage.name, 'grown');
        expect(c.slot, isNot(same(oldSlot)));
        expect(c.wander.canFly, isTrue);
        expect(c.wander.canFlutter, isFalse);
        expect(saved.last.critters.single.stage, 1);
      },
    );

    testWithGame<TerrariumGame>(
      'feeding: the hungry glow and hold still; a tap feeds one',
      () => jar(Nursery.starting(arrived)),
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.glowing, isFalse);
        expect(game.startFeeding(), isTrue);
        game.update(dt);
        expect(game.feeding, isTrue);
        expect(c.glowing, isTrue);
        expect(c.wander.hold, isTrue);
        expect(c.glow, greaterThan(0));
        // It draws with its glow.
        final recorder = ui.PictureRecorder();
        game.render(ui.Canvas(recorder));
        recorder.endRecording().dispose();

        expect(game.feedTapAt(const ui.Offset(-50, -50)), FeedTap.missed);
        expect(game.feedTapAt(middleOf(game, c)), FeedTap.allFed);
        expect(game.feeding, isFalse, reason: 'nobody left to feed');
        expect(c.glowing, isFalse);
        expect(c.wander.hold, isFalse);
        expect(c.wander.cheering?.sipping, isTrue);
        // The drop falls into its open mouth, then hearts pop up over its
        // head.
        final treat = game.world.children.whereType<NectarTreat>().single;
        expect(treat.dropAt, isNull);
        final drops = <ui.Offset>[];
        var hearts = 0;
        for (var t = 0.0; t < Cheer.sipFor; t += dt) {
          c.update(dt);
          if (treat.dropAt case final d?) drops.add(d);
          if (treat.heartsNow.isNotEmpty) {
            hearts++;
            for (final (at, a) in treat.heartsNow) {
              expect(at.dy, lessThan(treat.mouth.dy - 16), reason: 'over it');
              expect(a, inInclusiveRange(0, 1));
            }
          }
        }
        expect(drops, isNotEmpty);
        expect(drops.last.dy, greaterThan(drops.first.dy), reason: 'falls');
        final into = drops.last + const ui.Offset(3, 8);
        expect((into - treat.mouth).distance, lessThan(6), reason: 'in');
        expect(hearts, greaterThan(0));
        expect(game.isFull(c), isTrue);
        expect(game.hungerBubbles.single.showing, isFalse);
        final n = saved.last.critters.single;
        expect(n.fedUntil, arrived.add(Nursling.bellyTime));
        // Full, there's nobody to feed.
        expect(game.startFeeding(), isFalse);
        // Hungry again once its belly empties.
        clock.wind(Nursling.bellyTime);
        expect(game.isHungry(c), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'a full one doesn\'t glow, and says so when tapped',
      () => jar(
        Nursery([
          Nursling('ladybug', checkedAt: arrived).fed(arrived),
          Nursling('ladybug', checkedAt: arrived),
        ]),
      ),
      (game) async {
        await game.ready();
        final [full, hungry] = game.critterSprites;
        expect(
          (full.at - hungry.at).distance,
          greaterThan(30),
          reason: 'on nodes apart, so a tap lands on just one',
        );
        expect(game.startFeeding(), isTrue);
        game.update(dt);
        expect(full.glowing, isFalse);
        expect(hungry.glowing, isTrue);
        expect(game.critterAt(middleOf(game, full)), same(full));
        expect(game.feedTapAt(middleOf(game, full)), FeedTap.full);
        expect(game.feeding, isTrue);
        game.stopFeeding();
        expect(hungry.glowing, isFalse);
        expect(hungry.wander.hold, isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'only babies are fed, a drop of the jar\'s nectar a sip; grown bugs '
      'find their own food, and feeding stops when the nectar runs out',
      () {
        clock = FakeClock(arrived);
        saved = [];
        wallets = [];
        Nursling baby() => Nursling(
          'ladybug',
          checkedAt: arrived,
          arrivedAt: arrived,
        ).hatched(arrived);
        return TerrariumGame(
          content: testContent,
          plants: grownMushroom,
          nursery: Nursery([
            baby(),
            Nursling(
              'ladybug',
              stage: 3,
              checkedAt: arrived,
              arrivedAt: arrived,
            ),
            baby(),
          ]),
          wallet: const Wallet(0, nectar: 1),
          onWalletChanged: wallets.add,
          now: clock.call,
          random: math.Random(3),
          onNurseryChanged: saved.add,
        );
      },
      (game) async {
        await game.ready();
        final [first, grown, second] = game.critterSprites;
        final sip = first.type.stages[1].sipTime!;
        expect(game.sipsNectar(first), isTrue);
        expect(game.sipsNectar(grown), isFalse);
        expect(game.isHungry(grown), isFalse, reason: 'no bubble for nectar');
        expect(game.canEat(grown), isFalse);
        expect(game.anyoneHungry, isTrue);

        expect(game.startFeeding(), isTrue);
        game.update(dt);
        expect(first.glowing, isTrue);
        expect(second.glowing, isTrue);
        expect(grown.glowing, isFalse);
        expect(game.feedTapAt(middleOf(game, grown)), FeedTap.grown);
        expect(game.feeding, isTrue);

        // The last drop: one baby is fed and feeding stops, the other
        // still hungry.
        expect(game.feedTapAt(middleOf(game, first)), FeedTap.lastDrop);
        expect(game.wallet!.nectar, 0);
        expect(wallets.last.nectar, 0, reason: 'saved');
        expect(game.feeding, isFalse);
        expect(second.glowing, isFalse);
        expect(saved.last.critters.first.fedUntil, arrived.add(sip));
        expect(game.isFull(first), isTrue);
        expect(game.feed(second), isFalse, reason: 'no nectar');
        expect(game.startFeeding(), isFalse);
        expect(game.isHungry(second), isTrue);

        // Hungry again once its sip has run out.
        clock.wind(sip);
        expect(game.isHungry(first), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'a baby that\'s had all its sips and waits to be happier wants no more '
      'nectar',
      () {
        clock = FakeClock(arrived);
        saved = [];
        final baby = testContent.critter('ladybug').stages[1];
        return TerrariumGame(
          content: testContent,
          plants: grownMushroom,
          nursery: Nursery([
            Nursling(
              'ladybug',
              stage: 1,
              fedFor: baby.growTime!,
              checkedAt: arrived,
              arrivedAt: arrived,
            ),
          ]),
          wallet: const Wallet(0, nectar: 3),
          now: clock.call,
          random: math.Random(3),
          onNurseryChanged: saved.add,
        );
      },
      (game) async {
        await game.ready();
        final c = game.critterSprites.single;
        expect(c.stage.name, 'baby', reason: 'not happy enough to grow');
        expect(game.nurslingOf(c)!.needsIn(c.type), isNotEmpty);
        expect(game.isHungry(c), isFalse);
        expect(game.startFeeding(), isFalse);
        expect(game.feedTapAt(middleOf(game, c)), FeedTap.full);
        expect(game.wallet!.nectar, 3);
      },
    );

    testWithGame<TerrariumGame>(
      'a jar with no nursery has no bellies to feed',
      () => jar(null),
      (game) async {
        await game.ready();
        expect(game.nursery, isNull);
        expect(game.hungerBubbles, isEmpty);
        expect(game.startFeeding(), isFalse);
        expect(game.canEat(game.critterSprites.single), isFalse);
        expect(saved, isEmpty);
      },
    );
  });

  test(
    'the hunger bubble is on the palette, its tail at the bottom middle',
    () {
      final rows = HungerBubble.pixels;
      expect(rows.every((r) => r.length == HungerBubble.cols), isTrue);
      expect(rows.last.trim(), 'o');
      expect(rows.last.indexOf('o'), HungerBubble.cols ~/ 2);
      for (final r in rows) {
        for (final ch in r.split('')) {
          if (ch != ' ') expect(HungerBubble.colors, contains(ch));
        }
      }
    },
  );
}
