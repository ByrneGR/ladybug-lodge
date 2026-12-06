import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/scene/lighting.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/cheer.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/idle.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

/// The ladybug's personality: its faces, its reaction to a tap, and its
/// little habits (visiting plants, glancing at the window, smiling, being
/// sleepy at night).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const map = TerrariumMap.sunsetJar;
  const dt = 1 / 60;

  /// A wander that's settled on its node (any opening rest done), resting.
  Wander resting({int seed = 1, bool reduceMotion = false}) => Wander(
    map: map,
    node: 'middleWest',
    random: math.Random(seed),
    reduceMotion: reduceMotion,
  );

  group('tapped', () {
    test('it turns to the finger, hops once and beams, then rests', () {
      final w = resting();
      expect(w.facing, Facing.right);
      expect(w.cheer(toward: Facing.left), isTrue);
      // It swings round through facing straight out, beaming as it comes
      // round.
      final turn = <CritterPose>[];
      for (var t = 0.0; w.turning; t += dt) {
        if (turn.isEmpty || turn.last != w.pose) turn.add(w.pose);
        w.update(dt);
      }
      expect(turn, [CritterPose.rest, CritterPose.front, CritterPose.happy]);
      var top = 0.0, hopStart = -1.0, hopEnd = 0.0;
      final at = w.at;
      final poses = <CritterPose>[];
      for (var t = 0.0; t < Cheer.happyFor + 0.1; t += dt) {
        if (w.cheering != null && (poses.isEmpty || poses.last != w.pose)) {
          poses.add(w.pose);
        }
        w.update(dt);
        if (w.lift > top) top = w.lift;
        if (w.lift > 0 && hopStart < 0) hopStart = t;
        if (w.lift > 0) hopEnd = t;
        expect(w.at, at, reason: 'it hops on the spot');
      }
      // It crouches, springs up (stretched), squashes as it lands, beams,
      // and half-blinks out of it.
      // Squash and stretch: stretched rising, its own shape at the top,
      // stretched falling, squashed landing, crouched rising out of it.
      expect(poses, [
        CritterPose.crouch,
        CritterPose.stretch,
        CritterPose.happy,
        CritterPose.stretch,
        CritterPose.squash,
        CritterPose.crouch,
        CritterPose.happy,
        CritterPose.blinkHalf,
      ]);
      expect(hopStart, closeTo(Cheer.crouchTime, 2 * dt));
      expect(w.facing, Facing.left);
      // A 2-3 coarse pixel arc, like the walk's bounce but bigger, done
      // well before the beaming is.
      expect(top, inInclusiveRange(4, 6));
      expect(top, greaterThan(CritterSprite.stepRise));
      expect(hopEnd, lessThan(Cheer.crouchTime + Cheer.hopTime + dt));
      expect(w.cheering, isNull);
      expect(w.lift, 0);
      expect(w.pose, isNot(CritterPose.happy));
    });

    test('facing the finger already, it hops straight away', () {
      final w = resting()..cheer(toward: Facing.right);
      expect(w.turning, isFalse);
      expect(w.pose, CritterPose.crouch, reason: 'crouching to spring');
      w.update(Cheer.crouchTime + Cheer.hopTime * Cheer.stretchShare / 2);
      expect(w.pose, CritterPose.stretch, reason: 'stretched, rising');
      w.update(Cheer.hopTime * (1 - Cheer.stretchShare) / 2);
      expect(w.lift, closeTo(Cheer.hopHeight, 0.01));
      expect(w.pose, CritterPose.happy, reason: 'its own shape at the top');
      w.update(Cheer.hopTime / 2);
      expect(w.pose, CritterPose.squash, reason: 'landing');
    });

    test('tapped again soon after, it winks; later, it beams again', () {
      final w = resting()..cheer(toward: Facing.right);
      for (var t = 0.0; w.cheering != null; t += dt) {
        w.update(dt);
      }
      w.update(Wander.winkWithin / 2);
      expect(w.cheer(toward: Facing.right), isTrue);
      w.update(Cheer.crouchTime + Cheer.hopTime + Cheer.squashTime + 0.1);
      expect(w.pose, CritterPose.wink);
      for (var t = 0.0; w.cheering != null; t += dt) {
        w.update(dt);
      }
      w.update(Wander.winkWithin + 0.5);
      w.cheer(toward: Facing.right);
      w.update(Cheer.crouchTime + Cheer.hopTime + Cheer.squashTime + 0.1);
      expect(w.pose, CritterPose.happy);
    });

    test('with Reduce Motion, just the face', () {
      final w = resting(reduceMotion: true)..cheer(toward: Facing.left);
      for (var t = 0.0; t < Wander.turnTime + Cheer.happyFor; t += dt) {
        w.update(dt);
        expect(w.lift, 0);
      }
      expect(w.facing, Facing.left);
    });

    test('walking, it stops, beams, then turns back and walks on', () {
      final w = resting()..walkTo('front', pauses: false);
      for (var t = 0.0; t < 1; t += dt) {
        w.update(dt);
      }
      expect(w.walking, isTrue);
      final way = w.facing;
      final other = way == Facing.right ? Facing.left : Facing.right;
      w.cheer(toward: other);
      final at = w.at;
      for (var t = 0.0; t < Wander.turnTime + Cheer.happyFor + dt; t += dt) {
        w.update(dt);
        expect(w.at, at, reason: 'stopped');
      }
      expect(w.cheering, isNull);
      // It faces its way again and carries on to where it was going.
      for (var t = 0.0; t < Wander.turnTime + dt; t += dt) {
        w.update(dt);
      }
      expect(w.facing, way);
      for (var t = 0.0; w.walking && t < 30; t += dt) {
        w.update(dt);
      }
      expect(w.node, 'front');
    });

    test('it doesn\'t smile again straight after beaming', () {
      for (var seed = 0; seed < 8; seed++) {
        final w = resting(seed: seed);
        for (var t = 0.0; t < 20; t += dt) {
          w.update(dt);
        }
        if (w.travelling) continue;
        w.cheer(toward: w.facing);
        for (var t = 0.0; t < IdleAnimation.smileEvery.$1; t += dt) {
          w.update(dt);
          if (w.cheering == null) expect(w.pose, isNot(CritterPose.happy));
        }
      }
    });

    test('not in the air, and not twice at once', () {
      final w = resting()..flyTo('leftNook');
      expect(w.cheer(toward: Facing.left), isFalse);
      final r = resting()..cheer(toward: Facing.right);
      expect(r.cheer(toward: Facing.left), isFalse);
    });
  });

  group('habits', () {
    test('it smiles to itself now and then, each at its own pace', () {
      final idle = IdleAnimation(random: math.Random(3));
      final smiles = <double>[];
      var held = 0.0, was = false;
      for (var t = 0.0; t < 600; t += dt) {
        idle.update(dt);
        final now = idle.pose == CritterPose.happy;
        if (now && !was) smiles.add(t);
        if (now) held += dt;
        was = now;
      }
      expect(smiles.length, greaterThan(5));
      for (var i = 1; i < smiles.length; i++) {
        expect(
          smiles[i] - smiles[i - 1],
          greaterThan(IdleAnimation.smileEvery.$1 - 1),
        );
      }
      expect(held / smiles.length, lessThan(IdleAnimation.smileHold.$2 + dt));

      final quiet = IdleAnimation(random: math.Random(3));
      for (var t = 0.0; t < 600; t += dt) {
        quiet.update(dt, smiles: false);
        expect(quiet.pose, isNot(CritterPose.happy));
      }
    });

    test('it walks over to see a plant and looks at it, curious', () {
      // A plant up on the back hill, by the path's far bend.
      const plant = Offset(110, 147);
      final w = resting();
      final near = w.nearestNode(plant);
      expect(near, isNot('middleWest'));
      expect(w.visit(plant), isTrue);
      expect(w.walking, isTrue);
      for (var t = 0.0; w.walking && t < 30; t += dt) {
        w.update(dt);
      }
      expect(w.node, near);
      expect(w.lookingAtPlant, isTrue);
      final faceIt = plant.dx < w.at.dx ? Facing.left : Facing.right;
      var curious = 0.0, looked = 0.0;
      for (var t = 0.0; w.lookingAtPlant && t < 10; t += dt) {
        w.update(dt);
        looked += dt;
        if (w.lookingAtPlant && !w.turning) {
          expect(w.facing, faceIt);
          expect(
            w.pose,
            anyOf(
              CritterPose.curious,
              CritterPose.blink,
              CritterPose.blinkHalf,
            ),
          );
          if (w.pose == CritterPose.curious) curious += dt;
        }
      }
      // (after turning to it, if it had to)
      expect(
        looked,
        inInclusiveRange(
          Wander.visitFor.$1,
          Wander.visitFor.$2 + Wander.turnTime + dt,
        ),
      );
      expect(curious, greaterThan(Wander.visitFor.$1 * 0.8));
      expect(w.visiting, isNull);
      expect(w.travelling, isFalse);
    });

    test('left to itself, it visits the plants now and then', () {
      const plant = Offset(91, 165);
      final w = Wander(
        map: map,
        node: 'middleWest',
        random: math.Random(2),
        plants: const [plant],
      );
      final visits = <double>[];
      var was = false;
      for (var t = 0.0; t < 400; t += 1 / 30) {
        w.update(1 / 30);
        if (w.lookingAtPlant && !was) visits.add(t);
        was = w.lookingAtPlant;
      }
      expect(visits.length, greaterThanOrEqualTo(3));
      for (var i = 1; i < visits.length; i++) {
        expect(visits[i] - visits[i - 1], greaterThan(Wander.visitEvery.$1));
      }
    });

    test('resting, it glances up toward the window', () {
      final window = TerrariumArt.windowMiddleX;
      var glances = 0, was = false;
      Facing? before;
      for (var seed = 0; seed < 4; seed++) {
        final w = Wander(
          map: map,
          node: 'leftNook',
          random: math.Random(seed),
          windowX: window,
        );
        was = false;
        for (var t = 0.0; t < 200; t += 1 / 30) {
          final facing = w.facing;
          w.update(1 / 30);
          final now = w.lookingAtWindow;
          if (now && !was) {
            glances++;
            before = facing;
            // It turns toward the window to look up.
            expect(w.facing, window < w.at.dx ? Facing.left : Facing.right);
            expect(w.travelling, isFalse);
          }
          if (now) {
            // (facing straight out for a beat as it swings round to look)
            expect(
              w.pose,
              anyOf(
                CritterPose.curious,
                CritterPose.blink,
                CritterPose.blinkHalf,
                CritterPose.front,
              ),
            );
          }
          // Then it looks back the way it faced.
          if (!now && was) expect(w.facing, before);
          was = now;
        }
      }
      expect(glances, greaterThan(8));
    });

    test('never two habits at once', () {
      for (var seed = 0; seed < 4; seed++) {
        final w = Wander(
          map: map,
          node: 'middleWest',
          random: math.Random(seed),
          plants: const [Offset(91, 165)],
          windowX: TerrariumArt.windowMiddleX,
        );
        for (var t = 0.0; t < 300; t += 1 / 30) {
          w.update(1 / 30);
          final showing = [
            w.lookingAtPlant,
            w.lookingAtWindow,
            w.glancing && !w.lookingAtWindow,
            w.idle.pose == CritterPose.happy,
            w.cheering != null,
          ].where((on) => on).length;
          expect(showing, lessThanOrEqualTo(1), reason: 'seed $seed at $t');
        }
      }
    });

    test(
      'at night, resting, it\'s sleepy, then falls asleep and stays put',
      () {
        final w = Wander(
          map: map,
          node: 'middleWest',
          random: math.Random(4),
          windowX: TerrariumArt.windowMiddleX,
        )..night = true;
        final seen = <CritterPose>{};
        for (var t = 0.0; t < 120; t += 1 / 30) {
          w.update(1 / 30);
          if (w.travelling) continue;
          seen.add(w.pose);
          expect(w.glancing, isFalse);
        }
        expect(
          seen,
          containsAll([
            CritterPose.sleepy,
            CritterPose.blinkHalf,
            CritterPose.blink,
            ...CritterPose.asleep,
          ]),
        );
        expect(
          seen.difference({
            CritterPose.sleepy,
            CritterPose.blinkHalf,
            CritterPose.blink,
            ...CritterPose.asleep,
            CritterPose.rest, // turning round
            CritterPose.front,
          }),
          isEmpty,
        );
        // Asleep, it breathes slowly, in and out; it doesn't with Reduce
        // Motion.
        final asleep = Wander(
          map: map,
          node: 'middleWest',
          random: math.Random(4),
        )..night = true;
        for (var t = 0.0; !asleep.asleep; t += 1 / 30) {
          expect(t, lessThan(60));
          asleep.update(1 / 30);
        }
        expect(asleep.pose, CritterPose.sleeping);
        asleep.update(Wander.sleepBreath);
        expect(asleep.pose, CritterPose.sleepingBreathe);
        asleep.reduceMotion = true;
        expect(asleep.pose, CritterPose.sleeping);
        // A tap still wakes a smile out of it.
        final tapped = resting()
          ..night = true
          ..cheer(toward: Facing.right);
        expect(tapped.pose, CritterPose.crouch);
      },
    );
  });

  group('in the jar', () {
    testWithGame<TerrariumGame>(
      'tapping the ladybug makes it hop and beam; tapping elsewhere doesn\'t',
      () => TerrariumGame(random: math.Random(1)),
      (game) async {
        await game.ready();
        game.setDevicePixelRatio(3);
        game.onGameResize(Vector2(402, 874));
        final fit = game.fit!;
        final bug = game.critterSprites.single;
        Offset onScreen(Offset art) => fit.artOrigin + art * fit.zoom;

        // A tap target at least a fingertip each way.
        final box = bug.hitBox(zoom: fit.zoom);
        expect(box.width * fit.zoom, greaterThanOrEqualTo(44));
        expect(box.height * fit.zoom, greaterThanOrEqualTo(44));

        expect(game.tapAt(onScreen(bug.at + const Offset(0, -80))), isFalse);
        expect(bug.wander.cheering, isNull);

        // On its shell, a little left of its feet: it turns left.
        final shell = bug.at + const Offset(-6, -16);
        expect(game.critterAt(shell), bug);
        expect(game.tapAt(onScreen(shell)), isTrue);
        expect(bug.wander.cheering, isNotNull);
        for (
          var t = 0.0;
          t < Wander.turnTime + Cheer.crouchTime + Cheer.hopTime / 2;
          t += dt
        ) {
          bug.update(dt);
        }
        expect(bug.facing, Facing.left);
        expect(bug.lift, greaterThan(4));
        // Drawn higher, its feet (and its sorting) still on the ground.
        expect(bug.physicalAt.dy, lessThan(bug.at.dy - 4));
        expect(bug.footY, bug.at.dy);
        // At the top of its hop, its own happy shape.
        expect(bug.pose, CritterPose.happy);
        expect(bug.slot.cell, bug.stage.cellOf(Facing.left, CritterPose.happy));
      },
    );

    testWithGame<TerrariumGame>(
      'at night the ladybug knows it',
      () => TerrariumGame(time: TimeOfDay.night, random: math.Random(1)),
      (game) async {
        await game.ready();
        final bug = game.critterSprites.single;
        bug.update(dt);
        expect(bug.wander.night, isTrue);
        expect(bug.wander.plants, game.plantFeet);
        expect(bug.wander.windowX, TerrariumArt.windowMiddleX);
      },
    );
  });
}
