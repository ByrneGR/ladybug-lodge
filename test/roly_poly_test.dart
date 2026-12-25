import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/scene/critter_sprite.dart';
import 'package:little_critters/world/cheer.dart';
import 'package:little_critters/world/critters.dart';
import 'package:little_critters/world/terrarium_map.dart';
import 'package:little_critters/world/wander.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf, decode;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final roly = testContent.critter('roly_poly');
  final ladybug = testContent.critter('ladybug');

  test('it walks and never flies, with every pose the ladybug has on the '
      'ground', () {
    expect(roly.grown.walks, isTrue);
    expect(roly.grown.flight, CritterFlight.none);
    final airborne = {
      ...CritterPose.liftoff,
      CritterPose.pushOff,
      CritterPose.touchdown,
      ...CritterPose.inFlight,
      ...CritterPose.airKicking,
    };
    expect(roly.grown.poses.toSet(), {
      ...ladybug.grown.poses.toSet().difference(airborne),
      ...CritterPose.curling,
      ...CritterPose.roll,
    });
    expect(roly.grown.rolls, isTrue);
    expect(ladybug.grown.rolls, isFalse);
    expect(roly.shy, isTrue);
    expect(ladybug.shy, isFalse);
  });

  test('its head is the ladybug\'s size', () async {
    // The widest row and the rows of each head: above the chin, antennae
    // (the rows above its head's top) left out.
    Future<(int, int)> headOf(CritterType type) async {
      final s = type.grown;
      final w = s.size.width.toInt();
      final sheet = w * s.poses.length;
      final px = await bytesOf(await decode(s.look.sprite));
      final top = s.head!.dy.toInt(), chin = s.chinRow.toInt();
      var widest = 0;
      for (var y = top; y < chin; y++) {
        final xs = [
          for (var x = 0; x < w; x++)
            if (px[(y * sheet + x) * 4 + 3] != 0) x,
        ];
        widest = math.max(widest, xs.last - xs.first + 1);
      }
      return (widest, chin - top);
    }

    final (width, height) = await headOf(roly);
    final (ladyWidth, ladyHeight) = await headOf(ladybug);
    expect((width - ladyWidth).abs(), lessThanOrEqualTo(1));
    // (Their chins are cut a row or two apart for bed.)
    expect((height - ladyHeight).abs(), lessThanOrEqualTo(4));
  });

  Wander roller(int seed, {bool reduceMotion = false}) => Wander(
    map: TerrariumMap.planter,
    node: 'middleWest',
    random: math.Random(seed),
    canFly: false,
    canRoll: true,
    reduceMotion: reduceMotion,
  );

  test('now and then it curls into a ball and rolls where it\'s going, '
      'quicker than it walks, then uncurls and peeks out', () {
    const dt = 1 / 60;
    var rolls = 0, walks = 0;
    for (var seed = 0; seed < 12; seed++) {
      final w = roller(seed);
      for (var t = 0.0; !w.walking && t < 30; t += dt) {
        w.update(dt);
      }
      if (!w.rolling) {
        walks++;
        expect(CritterPose.roll, isNot(contains(w.pose)));
        continue;
      }
      rolls++;
      final goal = w.goal!;
      final seen = <CritterPose>[];
      var fastest = 0.0;
      for (var t = 0.0; w.walking && t < 60; t += dt) {
        w.update(dt);
        if (!w.walking) break;
        if (seen.isEmpty || seen.last != w.pose) seen.add(w.pose);
        expect(CritterPose.walk, isNot(contains(w.pose)));
        fastest = math.max(fastest, w.velocity);
      }
      expect(seen.take(3), [...CritterPose.curling, CritterPose.roll0]);
      expect(seen.sublist(seen.length - 3), [
        ...CritterPose.curling.reversed,
        CritterPose.hide,
      ]);
      expect(seen.toSet(), containsAll(CritterPose.roll));
      expect(fastest, greaterThan(Wander.fastest));
      expect(w.at, TerrariumMap.planter.node(goal).at);
      expect(w.rolling, isFalse);
    }
    expect(rolls, greaterThan(0));
    expect(walks, greaterThan(rolls), reason: 'only now and then');
  });

  test('tapped in its ball it\'s up at once, and walks the rest of the way; '
      'with Reduce Motion it never rolls', () {
    const dt = 1 / 60;
    for (var seed = 0; seed < 12; seed++) {
      final still = roller(seed, reduceMotion: true);
      for (var t = 0.0; t < 40; t += dt) {
        still.update(dt);
        expect(still.rolling, isFalse);
      }
    }
    final w = [for (var seed = 0; seed < 12; seed++) roller(seed)]
        .firstWhere((w) {
          for (var t = 0.0; !w.walking && t < 30; t += dt) {
            w.update(dt);
          }
          return w.rolling;
        });
    final goal = w.goal!;
    for (var t = 0.0; t < 1; t += dt) {
      w.update(dt);
    }
    expect(CritterPose.roll, contains(w.pose));
    expect(w.cheer(toward: Facing.left), isTrue);
    w.update(dt);
    expect(w.rolling, isFalse);
    expect([
      ...CritterPose.roll,
      ...CritterPose.curling,
    ], isNot(contains(w.pose)));
    for (var t = 0.0; w.walking && t < 90; t += dt) {
      w.update(dt);
      expect(w.rolling, isFalse);
      expect(w.velocity, lessThanOrEqualTo(Wander.fastest + 0.01));
    }
    expect(w.at, TerrariumMap.planter.node(goal).at);
  });

  test('tapped, it hides in its shell and peeks out before it smiles, without '
      'a hop; tapped again soon after, it hops like any bug', () {
    final shy = Cheer(shy: true);
    final seen = <CritterPose>[];
    for (var t = 0.0; !shy.done; t += 1 / 60) {
      expect(shy.lift, 0);
      if (seen.isEmpty || seen.last != shy.pose) seen.add(shy.pose);
      shy.update(1 / 60);
    }
    expect(seen, [
      CritterPose.surprised,
      CritterPose.hide,
      CritterPose.peek,
      CritterPose.happy,
      CritterPose.blinkHalf,
    ]);
    final warm = Cheer(shy: true, wink: true);
    expect(warm.shy, isFalse);
    var lift = 0.0;
    for (var t = 0.0; !warm.done; t += 1 / 60) {
      lift = math.max(lift, warm.lift);
      warm.update(1 / 60);
    }
    expect(lift, greaterThan(Cheer.hopHeight - 1));
  });

  test('it hides from a bug passing close, then peeks out at it', () {
    const dt = 1 / 60;
    final jar = [
      for (final (i, node) in ['leftUpper', 'middleWest', 'middle'].indexed)
        Wander(
          map: TerrariumMap.planter,
          node: node,
          random: math.Random(i),
          canFly: false,
          shy: i == 0,
        ),
    ];
    for (final w in jar) {
      w.others = jar;
    }
    final shy = jar.first;
    final seen = <CritterPose>{};
    for (var t = 0.0; t < 900 && !seen.contains(CritterPose.peek); t += dt) {
      for (final w in jar) {
        w.update(dt);
      }
      if (shy.lookingAtCritter && !shy.turning) seen.add(shy.pose);
    }
    expect(seen, containsAll([CritterPose.hide, CritterPose.peek]));
    expect(seen, isNot(contains(CritterPose.wink)));
  });

  test('it is never sold', () => expect(roly.price, isNull));

  test('its feet are on the ground, and its head and lying body are all in '
      'what is drawn in bed', () async {
    final s = roly.grown;
    final w = s.size.width.toInt(), h = s.size.height.toInt();
    final sheet = w * s.poses.length;
    for (final facing in Facing.values) {
      final px = await bytesOf(await decode(s.look.facing(facing).sprite));
      bool filled(CritterPose p, int x, int y) =>
          px[(y * sheet + s.frameLeft(p).toInt() + x) * 4 + 3] != 0;
      for (final p in [CritterPose.rest, ...CritterPose.walk]) {
        expect(
          [for (var x = 0; x < w; x++) x].any((x) => filled(p, x, h - 1)),
          isTrue,
          reason: '$facing $p',
        );
      }
      if (facing == Facing.left) continue;
      final head = s.mouthFacing(facing).dx;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (y < s.chinRow - 8 && filled(CritterPose.rest, x, y)) {
            expect((x + 0.5 - head).abs(), lessThan(CritterSprite.headReach));
          }
          if (filled(CritterPose.lying, x, y)) {
            expect(y, greaterThanOrEqualTo(s.chinRow));
            expect(y, lessThan(s.chinRow + CritterSprite.lyingRows));
            expect((x + 0.5 - head).abs(), lessThan(CritterSprite.bodyReach));
          }
        }
      }
    }
  });

  test('its sheets are drawn both ways, not mirrored: the shine on its hood '
      'is on the sun\'s side either way', () async {
    final s = roly.grown;
    final w = s.size.width.toInt();
    final sheet = w * s.poses.length;
    for (final facing in Facing.values) {
      final px = await bytesOf(await decode(s.look.facing(facing).sprite));
      var sum = 0.0, count = 0;
      // Its hood's palest pixels (slate4), under its antennae.
      for (var y = 15; y < 24; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * sheet + x) * 4;
          if (px[i] == 0xDC && px[i + 1] == 0xD7 && px[i + 2] == 0xEC) {
            sum += x;
            count++;
          }
        }
      }
      expect(count, greaterThan(10), reason: '$facing');
      expect(sum / count, lessThan(s.footFacing(facing).dx), reason: '$facing');
    }
  });

  test('in the sun its shell never bleaches to its shine, and a contact '
      'shadow on it stays slate', () async {
    final ramps = await decode('sprite_ramps.png');
    final px = await bytesOf(ramps);
    final slate = [
      for (final c in Palette.ramps['slate']!) c.toARGB32() & 0xFFFFFF,
    ];
    final middle = ramps.height ~/ 2;
    int lit(int step, int row) {
      final column = Palette.all.indexOf(Palette.ramps['slate']![step]);
      final i = (row * ramps.width + column) * 4;
      return (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
    }

    for (var step = 0; step < 4; step++) {
      for (var row = middle; row < ramps.height; row++) {
        expect(slate.sublist(0, 4), contains(lit(step, row)));
      }
    }
    expect(lit(0, middle - 1), slate[0]);
  });
}
