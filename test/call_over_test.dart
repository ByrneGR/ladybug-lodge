import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/thing_sprite.dart';
import 'package:little_critters/thing_button.dart';
import 'package:little_critters/world/ball.dart';
import 'package:little_critters/world/bounce.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/stats.dart';
import 'package:little_critters/world/things.dart';
import 'package:little_critters/world/tuck_in.dart';
import 'package:material_ui/material_ui.dart';

import 'content_helper.dart';

final arrived = DateTime.utc(2026, 12, 22, 9);

/// Calling a bug over to the trampoline or its bed with the thing's button.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TerrariumGame jar(
    String thing, {
    int stage = 1,
    DateTime? last,
    List<Thing> more = const [],
  }) => TerrariumGame(
    content: testContent,
    plants: const [],
    things: [Thing(thing, plot: Garden.startingPlot, owner: 0)],
    nursery: Nursery([
      Nursling(
        'ladybug',
        stage: stage,
        name: 'Dotty',
        fedUntil: arrived.add(const Duration(hours: 4)),
        checkedAt: arrived,
        arrivedAt: arrived.subtract(const Duration(hours: 2)),
        stats: const Stats(happy: 2),
        jumpedAt: last,
        nappedAt: last,
      ),
    ]),
    now: () => arrived,
    random: math.Random(3),
  );

  bool until(TerrariumGame game, bool Function() done, {double seconds = 60}) {
    for (var s = 0.0; s < seconds && !done(); s += 1 / 30) {
      game.update(1 / 30);
    }
    return done();
  }

  final justNow = arrived.subtract(const Duration(minutes: 1));
  ThingSprite thingOf(TerrariumGame game) => game.thingSprites.single;

  testWithGame<TerrariumGame>(
    'a resting bug called to the trampoline comes and can flip, but fills '
    'nothing',
    () => jar('trampoline', last: justNow),
    (game) async {
      await game.ready();
      final c = game.critterSprites.single;
      final t = thingOf(game);
      final at = game.fit!.toScreen((t.topLeft & t.kind.size).center);
      expect(game.callableAt(at), t);
      expect(game.callTo(t).bug, c);
      expect(until(game, () => c.wander.bouncing?.onIt ?? false), isTrue);
      expect(game.callTo(t).why, isNotNull, reason: 'one at a time');
      var flipped = false;
      game.onFlip = (_) => flipped = true;
      // A hit each landing till it's warmed up and flipped, then none:
      // the miss ends its run.
      until(game, () {
        final b = c.wander.bouncing;
        if (b != null && b.sag && b.landed < Bounce.warmUp + 2) {
          game.bounceHit(b.want);
        }
        return !c.wander.jumping;
      }, seconds: 60);
      expect(flipped, isTrue);
      // Its hits in a row are the jar's high score, saved with the garden.
      expect(game.bounceBest, Bounce.warmUp + 1);
      final saved = Garden.fromJson(game.gardenNow.toJson())!;
      expect(saved.bounceBest, Bounce.warmUp + 1);
      expect(Garden.fromJson({'plants': [], 'bounceBest': 'x'})!.bounceBest, 0);
      expect(game.nurslingOf(c)!.stats.blocks(Stat.happy), 2);
      expect(game.nurslingOf(c)!.jumpedAt, justNow);
    },
  );

  testWithGame<TerrariumGame>(
    'a bug due a go still fills a block when called, even off a walk',
    () => jar('trampoline'),
    (game) async {
      await game.ready();
      final c = game.critterSprites.single;
      final far = game.map.nodes.last.id;
      c.wander.walkTo(far);
      game.update(1 / 30);
      expect(game.callTo(thingOf(game)).bug, c);
      expect(until(game, () => c.wander.jumping, seconds: 5), isTrue);
      expect(until(game, () => !c.wander.jumping), isTrue);
      game.update(1 / 30);
      expect(game.nurslingOf(c)!.stats.blocks(Stat.happy), 3);
    },
  );

  testWithGame<TerrariumGame>(
    'called from far off, it sprints so the player isn\'t kept waiting',
    () => jar('trampoline'),
    (game) async {
      await game.ready();
      final c = game.critterSprites.single, w = c.wander;
      final t = thingOf(game);
      final far = game.map.nodes.reduce(
        (a, b) => (a.at - t.foot).distance >= (b.at - t.foot).distance ? a : b,
      );
      w.walkTo(far.id, pauses: false, hurry: 6);
      expect(until(game, () => !w.travelling), isTrue);
      expect(game.callTo(t).bug, c);
      expect(until(game, () => w.walking, seconds: 5), isTrue);
      expect(w.hurry, greaterThan(BallGame.scamper));
      expect(w.hurry, lessThanOrEqualTo(TerrariumGame.callSprint));
      var took = 0.0;
      while (w.bouncing == null && took < 30) {
        game.update(1 / 30);
        took += 1 / 30;
      }
      expect(took, lessThan(TerrariumGame.callWithin + 2.5));
    },
  );

  testWithGame<TerrariumGame>(
    'a bug called to its bed waits sleepy to be tucked in; not due a nap, '
    'it fills nothing',
    () => jar('bed', last: justNow),
    (game) async {
      await game.ready();
      final c = game.critterSprites.single;
      final before = game.nurslingOf(c)!.stats.blocks(Stat.cozy);
      expect(game.callTo(thingOf(game)).bug, c);
      expect(until(game, () => game.tuckIn?.phase == TuckPhase.sleepy), isTrue);
      final events = <TuckEvent>[];
      game.onTuck = (_, e) => events.add(e);
      final t = game.tuckIn!;
      t
        ..grab()
        ..drag(TuckIn.swipe)
        ..release();
      until(game, () => t.phase == TuckPhase.inBed);
      t
        ..grab()
        ..drag(-TuckIn.swipe)
        ..release();
      expect(until(game, () => events.contains(TuckEvent.asleep)), isTrue);
      expect(game.nurslingOf(c)!.stats.blocks(Stat.cozy), before);
    },
  );

  testWithGame<TerrariumGame>(
    'an egg can\'t be called',
    () => jar('trampoline', stage: 0),
    (game) async {
      await game.ready();
      final call = game.callTo(thingOf(game));
      expect(call.bug, isNull);
      expect(call.why, 'Hatch your egg first');
    },
  );

  testWidgets('the button calls once tapped, in its quest or not', (
    tester,
  ) async {
    for (final quest in [false, true]) {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ThingButton(
              label: 'Bounce',
              quest: quest,
              onTap: () => taps++,
            ),
          ),
        ),
      );
      await tester.pump(ThingButton.popTime);
      await tester.tap(find.text('Bounce'));
      expect(taps, 1);
    }
  });
}
