import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/critters.dart';

import 'content_helper.dart';

/// A stage's manifest, with [poses] and optionally [growHours].
Map<String, Object?> stage(
  String name, {
  List<String> poses = const ['rest', 'breathe', 'blink'],
  num? growHours,
}) => {
  'name': name,
  'sheet': 'bug_$name',
  'size': [10, 12],
  'foot': [5, 12],
  'shadow': {'halfWidth': 3},
  'poses': poses,
  'growHours': ?growHours,
};

CritterType kind(List<Map<String, Object?>> stages) => CritterType.fromJson(
  jsonDecode(jsonEncode({'id': 'bug', 'stages': stages})),
);

void main() {
  final walkAndFly = [for (final p in CritterPose.values) p.name];
  final walk = [for (final p in CritterPose.walk) p.name];
  final liftoff = [for (final p in CritterPose.liftoff) p.name];

  group('a critter manifest\'s stages', () {
    test('read first to last, each with its own sheet and poses', () {
      final bug = kind([
        stage('egg', growHours: 2),
        stage('baby', poses: ['rest', ...walk], growHours: 12),
        stage('grown', poses: walkAndFly),
      ]);
      expect([for (final s in bug.stages) s.name], ['egg', 'baby', 'grown']);
      expect(bug.grown.name, 'grown');
      expect(bug.stages.first.look.sprite, 'critters/bug_egg.png');
      expect(bug.stages.first.growTime, const Duration(hours: 2));
      expect(bug.grown.growTime, isNull);
      expect(bug.growTime, const Duration(hours: 14));

      final egg = bug.stages[0], baby = bug.stages[1];
      expect(egg.walks, isFalse);
      expect(egg.flies, isFalse);
      expect(baby.walks, isTrue);
      expect(baby.flies, isFalse);
      expect(bug.grown.walks && bug.grown.flies, isTrue);
    });

    test('a stage\'s frames are its own poses, side by side', () {
      final baby = kind([
        stage('baby', poses: ['rest', 'blink', ...walk]),
      ]).grown;
      expect(baby.frameLeft(CritterPose.rest), 0);
      expect(baby.frameLeft(CritterPose.walk0), 20);
      expect(baby.cellOf(Facing.right, CritterPose.blink), 1);
      // Facing left, a row down: after all ten facing right.
      expect(baby.cellOf(Facing.left, CritterPose.blink), 11);
      expect(baby.has(CritterPose.fly0), isFalse);
      expect(() => baby.frameLeft(CritterPose.fly0), throwsArgumentError);
      // An in-between it hasn't drawn shows the frame it eases into.
      expect(baby.shown(CritterPose.blinkHalf), CritterPose.blink);
      expect(baby.shown(CritterPose.front), CritterPose.rest);
      expect(baby.cellOf(Facing.right, CritterPose.blinkHalf), 1);
      expect(
        () => baby.cellOf(Facing.right, CritterPose.twitchHalf),
        throwsArgumentError,
        reason: 'nor the twitch it eases into',
      );
    });

    test('poses must be in order, start with rest, and be whole cycles', () {
      for (final poses in [
        <String>[],
        ['blink', 'rest'],
        ['rest', 'rest'],
        ['breathe'],
        ['rest', 'hop'],
        ['rest', 'walk0', 'walk1'],
        ['rest', 'walk0', 'walk1', 'walk2', 'walk3'],
        ['rest', 'liftoff0', 'liftoff1', 'fly0'],
        [
          'rest',
          'liftoff0',
          'liftoff1',
          ...[for (var i = 0; i < 6; i++) 'fly$i'],
        ],
        // part of a happy flight, or one with no flight
        [
          'rest',
          ...liftoff,
          ...[for (var i = 0; i < 6; i++) 'fly$i'],
          'flyHappy0',
        ],
        [
          'rest',
          ...[for (var i = 0; i < 6; i++) 'flyHappy$i'],
        ],
      ]) {
        expect(
          () => kind([stage('grown', poses: poses)]),
          throwsFormatException,
          reason: '$poses',
        );
      }
    });

    test('a frame a sheet hasn\'t drawn shows the nearest it has', () {
      final plain = kind([
        stage(
          'grown',
          poses: [
            'rest',
            'blink',
            ...liftoff,
            ...[for (var i = 0; i < 6; i++) 'fly$i'],
            'happy',
            'curious',
            'sleepy',
          ],
        ),
      ]).grown;
      expect(plain.shown(CritterPose.stretch), CritterPose.happy);
      expect(plain.shown(CritterPose.wink), CritterPose.happy);
      expect(plain.shown(CritterPose.surprised), CritterPose.curious);
      expect(plain.shown(CritterPose.sleeping), CritterPose.sleepy);
      expect(plain.shown(CritterPose.sleepingBreathe), CritterPose.sleepy);
      for (var i = 0; i < 6; i++) {
        expect(plain.shown(CritterPose.flyHappy[i]), CritterPose.fly[i]);
        expect(CritterPose.flyHappy[i].airborne, isTrue);
      }
    });

    test('a stage flies if it has wings, unless it only flutters', () {
      final flight = [
        'rest',
        ...liftoff,
        ...[for (var i = 0; i < 6; i++) 'fly$i'],
      ];
      Map<String, Object?> with_(String? f, List<String> poses) =>
          stage('grown', poses: poses)..['flight'] = f;
      expect(kind([stage('grown', poses: flight)]).grown.flies, isTrue);
      expect(kind([stage('grown')]).grown.flight, CritterFlight.none);
      final young = kind([with_('flutter', flight)]).grown;
      expect(young.flutters, isTrue);
      expect(young.flies, isFalse);
      expect(kind([with_('none', flight)]).grown.flight, CritterFlight.none);
      expect(
        () => kind([
          with_('flutter', ['rest']),
        ]),
        throwsFormatException,
      );
      expect(() => kind([with_('soar', flight)]), throwsFormatException);
    });

    test('every stage but the last says how long it takes', () {
      expect(() => kind([stage('egg'), stage('grown')]), throwsFormatException);
      expect(
        () => kind([stage('egg', growHours: 1), stage('grown', growHours: 1)]),
        throwsFormatException,
      );
      expect(() => kind([]), throwsFormatException);
      expect(
        () => kind([stage('grown', growHours: 1), stage('grown')]),
        throwsFormatException,
      );
    });

    test('it grows a stage at a time, and stays grown', () {
      final bug = kind([
        stage('egg', growHours: 2),
        stage('baby', growHours: 12),
        stage('grown'),
      ]);
      int at(double hours) =>
          bug.stageAt(Duration(minutes: (hours * 60).round()));
      expect(at(0), 0);
      expect(at(1.9), 0);
      expect(at(2), 1);
      expect(at(13.9), 1);
      expect(at(14), 2);
      expect(at(1000), 2);
    });
  });

  group('the ladybug', () {
    final ladybug = testContent.critter('ladybug');

    test('is grown, with every pose', () {
      expect(ladybug.grown.name, 'grown');
      // All but the faces and moves only the fresh ladybug has drawn.
      expect(ladybug.grown.poses, [
        for (final p in CritterPose.values)
          if (p != CritterPose.stretch &&
              p != CritterPose.squash &&
              p != CritterPose.pushOff &&
              p != CritterPose.touchdown &&
              !CritterPose.flyHappy.contains(p) &&
              !CritterPose.moreFaces.contains(p))
            p,
      ]);
      expect(ladybug.grown.look.sprite, 'critters/ladybug.png');
    });

    test('a critter is grown unless it says which stage it\'s at', () {
      expect(
        const Critter('ladybug', node: 'middle').stageOf(ladybug),
        same(ladybug.grown),
      );
      expect(
        const Critter(
          'ladybug',
          node: 'middle',
          stage: 'grown',
        ).stageOf(ladybug),
        same(ladybug.grown),
      );
      expect(
        () => const Critter(
          'ladybug',
          node: 'middle',
          stage: 'tadpole',
        ).stageOf(ladybug),
        throwsArgumentError,
      );
    });
  });
}
