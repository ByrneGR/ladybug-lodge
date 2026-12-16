import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/build_show.dart';
import 'package:little_critters/world/build_story.dart';
import 'package:little_critters/world/things.dart';

Map<String, Object?> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

void main() {
  final trampoline = ThingKind.fromJson(
    _json('assets/content/things/trampoline.json'),
  );
  final story = trampoline.story!;
  final ants = {
    for (final id in ['ant_randy', 'ant_chip'])
      id: VisitorKind.fromJson(_json('assets/content/visitors/$id.json')),
  };

  test('every frame it shows is one its ant or the thing has', () {
    expect(story.keys.keys, unorderedEquals(ants.keys));
    for (final MapEntry(key: who, value: frames) in story.frames.entries) {
      expect(ants[who]!.frames, containsAll(frames), reason: who);
      expect(story.hands[who]!.keys, containsAll(frames), reason: who);
    }
    final built = [
      for (final p in story.props)
        if (p.kind == StoryPropKind.build) p.frame!,
    ];
    expect(trampoline.frames, containsAll(built.toSet()));
    // It's built up in order, and done before it ends.
    expect(built.take(4), ['build1', 'build2', 'build3', 'rest']);
    final done = story.props.lastWhere(
      (p) => p.kind == StoryPropKind.build && p.frame == 'build3',
    );
    expect(done.t, lessThan(story.seconds));
  });

  test('its loop is a swing of the mallet, and fills a longer build', () {
    expect(story.loopTime, greaterThan(0.3));
    expect(story.loopsFor(story.seconds - 1), 0);
    final loops = story.loopsFor(story.seconds + 10);
    expect(story.lengthWith(loops), lessThanOrEqualTo(story.seconds + 10));
    expect(story.lengthWith(loops + 1), greaterThan(story.seconds + 10));
    // Before the loop as written, then round it, then the rest shifted.
    final l = story.loop;
    expect(story.timeIn(l.from - 1, 3), l.from - 1);
    final round = story.timeIn(l.to + story.loopTime * 1.5, 3);
    expect(round, closeTo(l.from + story.loopTime / 2, 1e-9));
    expect(story.timeIn(story.lengthWith(3), 3), closeTo(story.seconds, 1e-9));
    // Round the loop, Randy swings as he does in it.
    for (var k = 0.0; k < story.loopTime; k += 0.05) {
      final once = story.poseOf('ant_randy', l.from + k)!;
      final again = story.poseOf(
        'ant_randy',
        story.timeIn(l.to + story.loopTime * 2 + k, 3),
      )!;
      expect(again.frame, once.frame);
      expect(again.at, once.at);
    }
  });

  test('a build with time to spare loops; a short one plays quicker', () {
    final spare = BuildShow.fit(story, story.seconds + story.loopTime * 3.5);
    expect(spare, (loops: 3, pace: 1.0));
    final short = BuildShow.fit(story, story.seconds * 0.8);
    expect(short.loops, 0);
    expect(short.pace, closeTo(1.25, 1e-9));
    expect(BuildShow.fit(story, 1).pace, BuildShow.quickest);
  });

  test('walking, an ant moves across and steps', () {
    final walk = story.keys['ant_chip']!.firstWhere((k) => k.to != null);
    final mid = (walk.t + walk.by!) / 2;
    final a = story.poseOf('ant_chip', walk.t + 0.01)!;
    final b = story.poseOf('ant_chip', mid)!;
    expect((b.at.dx - walk.x).abs(), greaterThan(1));
    expect(b.at.dx, closeTo((walk.x + walk.to!) / 2, 1));
    final seen = {
      for (var t = walk.t; t < walk.by!; t += 0.05)
        story.poseOf('ant_chip', t)!.frame,
    };
    expect(seen.length, greaterThan(1));
    expect(a.left, walk.to! < walk.x);
    // With Reduce Motion it holds still in its first frame.
    expect({
      for (var t = walk.t; t < walk.by!; t += 0.05)
        story.poseOf('ant_chip', t, still: true)!.frame,
    }, hasLength(1));
  });

  StoryScene sceneAt(double t, {bool still = false}) {
    Offset hand(String who) {
      final kind = ants[who]!;
      return story.handOf(
        who,
        story.poseOf(who, t)!,
        kind.size.width,
        kind.foot,
      );
    }

    return story.sceneAt(t, hand, still: still);
  }

  test('the tape runs from hand to hand and zips back', () {
    final tapes = story.props
        .where((p) => p.kind == StoryPropKind.tape)
        .toList();
    expect(tapes, hasLength(2));
    final first = tapes.first;
    final zip = story.props.firstWhere(
      (p) => p.kind == StoryPropKind.zip && p.t > first.t,
    );
    final out = sceneAt(zip.t - 0.1).tape!;
    expect((out.to - out.from).distance, greaterThan(40));
    expect(sceneAt(first.t - 0.01).tape, isNull);
    // Zipping, its far end rushes to the case, and it's gone.
    final zipping = sceneAt(zip.t + zip.seconds / 2).tape!;
    expect(
      (zipping.to - zipping.from).distance,
      lessThan((out.to - out.from).distance),
    );
    expect(sceneAt(zip.t + zip.seconds + 0.01).tape, isNull);
    // The second, from a pebble.
    expect(tapes.last.pebble, isNotNull);
    expect(sceneAt(tapes.last.t + 0.1).pebble, tapes.last.pebble);
  });

  test('marks and stakes go down, then are cleared for the legs', () {
    final clear = story.props.firstWhere((p) => p.kind == StoryPropKind.clear);
    final before = sceneAt(clear.t - 0.01);
    expect(before.marks, hasLength(2));
    expect(before.stakes.map((s) => s.up), everyElement(1.0));
    final after = sceneAt(clear.t + 0.01);
    expect(after.marks, isEmpty);
    expect(after.stakes, isEmpty);
    expect(after.pebble, isNull);
  });

  test('the hoop wobbles into place, but not with Reduce Motion', () {
    final hoop = story.props.firstWhere((p) => p.frame == 'build2');
    expect(hoop.wobble, isTrue);
    final wobbles = {
      for (var t = hoop.t; t < hoop.t + BuildStory.wobbleTime; t += 0.02)
        sceneAt(t).wobble,
    };
    expect(wobbles.length, greaterThan(1));
    expect(sceneAt(hoop.t + 0.05, still: true).wobble, 0);
    expect(sceneAt(hoop.t + 0.05).frame, 'build2');
  });

  test('by a wall it plays mirrored, the side with room', () {
    final asIs = StorySqueeze.fit(story, const Offset(175, 400), 20, 340);
    expect(asIs.flip, isFalse);
    final byWall = StorySqueeze.fit(story, const Offset(60, 400), 20, 340);
    expect(byWall.flip, isTrue);
    // As written they cover each other only now and then; squeezed in by
    // the wall as written, much more; mirrored, no more than as written.
    final unmirrored = StorySqueeze(left: byWall.left, right: byWall.right);
    expect(
      story.crowdedFor(unmirrored),
      greaterThan(story.crowdedFor(StorySqueeze.none) + 2),
    );
    expect(
      story.crowdedFor(byWall),
      lessThanOrEqualTo(story.crowdedFor(StorySqueeze.none)),
    );
    // Mirrored, each ant is across the other way and faces the other way.
    final k = story.keys['ant_chip']!.first;
    final pose = story.poseOf('ant_chip', k.t, squeeze: byWall)!;
    expect(pose.left, !k.left);
    expect(pose.at.dx.sign, -k.x.sign);
  });

  test('squeezed, its middle stays as written and the rest stays on', () {
    // A plot 70 pixels in from the moss's left side, played as written.
    const room = 70.0;
    final reach = story.reach;
    final share =
        (room - StorySqueeze.margin - StorySqueeze.keep) /
        (reach.left - StorySqueeze.keep);
    final squeeze = StorySqueeze(left: share);
    expect(squeeze.of(-StorySqueeze.keep), -StorySqueeze.keep);
    expect(squeeze.of(10), 10);
    expect(squeeze.of(60), 60);
    expect(
      squeeze.of(-reach.left),
      closeTo(-(room - StorySqueeze.margin), 1e-9),
    );
    // Mirrored, what's written on the right comes out on the left.
    final mirrored = StorySqueeze(left: share, flip: true);
    expect(mirrored.of(10), -10);
    expect(
      mirrored.of(reach.left),
      closeTo(-(room - StorySqueeze.margin), 1e-9),
    );
  });
}
