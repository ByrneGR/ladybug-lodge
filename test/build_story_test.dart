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
    expect({...built}.toList(), [
      'bare',
      'legsL',
      'build1',
      'build2',
      'build3',
      'rest',
      'sag',
    ]);
    final done = story.props.lastWhere(
      (p) => p.kind == StoryPropKind.build && p.frame == 'build3',
    );
    expect(done.t, lessThan(story.seconds));
  });

  final stories = {
    for (final id in ['trampoline', 'bed', 'waterfall'])
      id: ThingKind.fromJson(_json('assets/content/things/$id.json')),
  };

  test('each thing they build has a story, of frames there are', () {
    for (final MapEntry(key: id, value: kind) in stories.entries) {
      final s = kind.story!;
      for (final MapEntry(key: who, value: frames) in s.frames.entries) {
        expect(ants[who]!.frames, containsAll(frames), reason: '$id: $who');
      }
      for (final p in s.props) {
        if (p.frame case final f?) expect(kind.frames, contains(f), reason: id);
      }
      // Its water runs only once it's built.
      if (id == 'waterfall') {
        expect(s.props.map((p) => p.frame), isNot(contains('rest')));
      }
      for (final k in s.keys.values.expand((ks) => ks)) {
        if (k.holds.isNotEmpty) expect(k.holds.length, k.frames.length);
      }
    }
  });

  test('a gag leaves them as it found them, so any cut runs on', () {
    for (final MapEntry(key: id, value: kind) in stories.entries) {
      final s = kind.story!;
      expect(s.gags.length, greaterThanOrEqualTo(5), reason: id);
      for (final g in s.gags) {
        for (final who in ants.keys) {
          final before = s.poseOf(who, g.from - 1e-3)!;
          final after = s.poseOf(who, g.to - 1e-3)!;
          final reason = '$id: $who in ${g.name}';
          expect((after.at - before.at).distance, lessThan(1), reason: reason);
          expect(after.left, before.left, reason: reason);
        }
      }
      // Played through with some of them, nobody jumps across.
      final cut = s.cutFor(const StoryCut([]).lengthOf(s) + 9, seed: 4);
      for (final who in ants.keys) {
        var last = s.poseOf(who, 0)!.at;
        for (var t = 0.0; t < cut.lengthOf(s); t += 1 / 30) {
          final at = s.poseOf(who, cut.timeIn(s, t))!.at;
          expect((at - last).distance, lessThan(6), reason: '$id: $who at $t');
          last = at;
        }
      }
    }
  });

  test('a longer build has more gags, not the same again', () {
    final bare = const StoryCut([]).lengthOf(story);
    expect(story.cutFor(bare).gags, isEmpty);
    expect(story.cutFor(bare - 5).gags, isEmpty);
    final spare = story.cutFor(bare + 10);
    expect(spare.gags.length, greaterThanOrEqualTo(2));
    expect(spare.gags.toSet(), hasLength(spare.gags.length));
    expect(spare.lengthOf(story), lessThanOrEqualTo(bare + 10));
    // Which ones differ from build to build, and don't for the same one.
    String named(int seed) =>
        [for (final g in story.cutFor(bare + 10, seed: seed).gags) g.name]
            .join(' ');
    expect({for (var i = 0; i < 12; i++) named(i)}.length, greaterThan(3));
    expect(named(5), named(5));
    // Only a very long one sees any again, and once it's seen them all.
    final long = story.cutFor(story.seconds + 12);
    expect(long.gags.length, greaterThan(story.gags.length));
    expect(long.gags.toSet(), hasLength(story.gags.length));
  });

  test('a cut plays the story on from start to end', () {
    final bare = const StoryCut([]);
    final first = story.gags.first;
    expect(bare.timeIn(story, first.from - 0.5), first.from - 0.5);
    expect(
      bare.timeIn(story, bare.lengthOf(story)),
      closeTo(story.seconds, 1e-6),
    );
    // With one, it's let in where it comes and the rest follows it.
    final last = story.gags.last;
    final one = StoryCut([last]);
    final length = one.lengthOf(story);
    expect(length, closeTo(bare.lengthOf(story) + last.to - last.from, 1e-9));
    expect(one.timeIn(story, length), closeTo(story.seconds, 1e-6));
    final seen = [for (var t = 0.0; t < length; t += 0.1) one.timeIn(story, t)];
    expect(seen.any((t) => t > last.from && t < last.to), isTrue);
    expect(
      seen.any((t) => t > first.from + 0.1 && t < first.to - 0.1),
      isFalse,
    );
  });

  test('a build with time to spare has gags; a short one plays quicker', () {
    final bare = const StoryCut([]).lengthOf(story);
    final spare = BuildShow.fit(story, bare + 9);
    expect(spare.cut.gags, isNotEmpty);
    expect(spare.pace, inInclusiveRange(BuildShow.slowest, 1));
    final short = BuildShow.fit(story, bare * 0.8);
    expect(short.cut.gags, isEmpty);
    expect(short.pace, closeTo(1.25, 1e-9));
    expect(BuildShow.fit(story, 1).pace, BuildShow.quickest);
  });

  test('no one\'s left standing: they act right through', () {
    for (final MapEntry(key: id, value: kind) in stories.entries) {
      final s = kind.story!;
      for (final who in ants.keys) {
        var held = 0.0;
        var last = '';
        for (var t = 0.0; t < s.seconds; t += 0.05) {
          final frame = s.poseOf(who, t)!.frame;
          held = frame == last ? held + 0.05 : 0;
          last = frame;
          expect(held, lessThan(1.3), reason: '$id: $who, $frame at $t');
        }
      }
    }
  });

  test('walking, an ant moves across and steps', () {
    final walk = story.keys['ant_chip']!.firstWhere(
      (k) => k.to != null && k.frames.contains('walk1'),
    );
    final mid = (walk.t + walk.by!) / 2;
    final a = story.poseOf('ant_chip', walk.t + 0.01)!;
    final b = story.poseOf('ant_chip', mid)!;
    expect((b.at.dx - walk.x).abs(), greaterThan(1));
    expect(b.at.dx, closeTo((walk.x + walk.to!) / 2, 1));
    // It eases off and in.
    double at(double s) =>
        story.poseOf('ant_chip', walk.t + (walk.by! - walk.t) * s)!.at.dx;
    expect((at(0.1) - at(0)).abs(), lessThan((at(0.55) - at(0.45)).abs() / 2));
    expect((at(1) - at(0.9)).abs(), lessThan((at(0.55) - at(0.45)).abs() / 2));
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
    // Measured once, and right.
    expect(tapes, hasLength(1));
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
  });

  test('marks and stakes go down, then are cleared for the legs', () {
    final clears = story.props.where((p) => p.kind == StoryPropKind.clear);
    final clear = clears.first;
    final before = sceneAt(clear.t - 0.01);
    expect(before.marks, hasLength(2));
    expect(before.stakes.map((s) => s.up), everyElement(1.0));
    // One side at a time, as each pair takes its mark's place.
    expect(sceneAt(clear.t + 0.01).marks, hasLength(1));
    expect(sceneAt(clear.t + 0.01).stakes, hasLength(1));
    final after = sceneAt(clears.last.t + 0.01);
    expect(after.marks, isEmpty);
    expect(after.stakes, isEmpty);
    expect(after.pebble, isNull);
  });

  test('the hoop wobbles into place, but not with Reduce Motion', () {
    final hoop = story.props.firstWhere((p) => p.frame == 'build2' && p.wobble);
    expect(hoop.wobble, isTrue);
    final wobbles = {
      for (var t = hoop.t; t < hoop.t + BuildStory.wobbleTime; t += 0.02)
        sceneAt(t).wobble,
    };
    expect(wobbles.length, greaterThan(1));
    expect(sceneAt(hoop.t + 0.05, still: true).wobble, 0);
    expect(sceneAt(hoop.t + 0.05).frame, 'build2');
  });

  test('nothing goes in that was not brought over', () {
    for (final MapEntry(key: id, value: kind) in stories.entries) {
      final s = kind.story!;
      expect(s.pieceIds, isNotEmpty, reason: id);
      for (final piece in s.pieceIds) {
        final cues = [
          for (final p in s.props)
            if (p.kind == StoryPropKind.piece && p.id == piece) p,
        ];
        for (final c in cues) {
          if (c.frame case final f?) expect(kind.frames, contains(f));
        }
        // Whatever ends up in it was in someone's hands first (a heap is
        // only ever taken from), and none's left lying when it's done.
        expect(cues.last.frame, isNull, reason: '$id: $piece left over');
        if (piece == 'heap' || piece == 'pile') continue;
        expect(cues[cues.length - 2].by, isNotEmpty, reason: '$id: $piece');
      }
    }
  });

  test('a piece goes with the hands that have it', () {
    // The hoop, in Chip's arms, then on its legs.
    final cues = story.props
        .where((p) => p.kind == StoryPropKind.piece && p.id == 'hoop')
        .toList();
    expect(cues.first.by, ['ant_chip']);
    StoryPiece? hoopAt(double t) =>
        sceneAt(t).pieces.where((p) => p.id == 'hoop').firstOrNull;
    final a = hoopAt(cues.first.t + 0.3)!, b = hoopAt(cues.last.t - 0.1)!;
    final chip = (
      story.poseOf('ant_chip', cues.first.t + 0.3)!.at.dx,
      story.poseOf('ant_chip', cues.last.t - 0.1)!.at.dx,
    );
    expect(a.at.dx - b.at.dx, closeTo(chip.$1 - chip.$2, 8));
    expect((a.at.dx - b.at.dx).abs(), greaterThan(20), reason: 'carried');
    expect(b.at.dx.abs(), lessThan(8), reason: 'over its legs');
    expect(hoopAt(cues.last.t + 0.01), isNull);
    expect(sceneAt(cues.last.t + 0.01).frame, 'build2');
  });

  test('mirrored, the first pair of legs goes in on the other side', () {
    final first = story.props.firstWhere((p) => p.frame == 'legsL');
    final scene = story.sceneAt(
      first.t + 0.01,
      (_) => null,
      squeeze: const StorySqueeze(flip: true),
    );
    expect(scene.frame, 'legsR');
    // The waterfall's gap is on its right: it's never played mirrored.
    final falls = stories['waterfall']!.story!;
    expect(
      StorySqueeze.fit(falls, const Offset(60, 400), 20, 340).flip,
      isFalse,
    );
  });

  test('by a wall it plays mirrored, the side with room', () {
    final asIs = StorySqueeze.fit(story, const Offset(175, 400), 20, 340);
    expect(asIs.flip, isFalse);
    final byWall = StorySqueeze.fit(story, const Offset(300, 400), 20, 340);
    expect(byWall.flip, isTrue);
    // As written they cover each other only now and then; squeezed in by
    // the wall and mirrored, no more than as written, nor than unmirrored.
    final unmirrored = StorySqueeze(left: byWall.left, right: byWall.right);
    expect(
      story.crowdedFor(byWall),
      lessThanOrEqualTo(story.crowdedFor(unmirrored)),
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
