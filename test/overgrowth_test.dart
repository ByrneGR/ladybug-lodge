import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/overgrowth.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/terrarium_map.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, kindOf, planted;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bed = TerrariumMap.planter.bed;
  final mushroom = testContent.plant('mushroom');
  final fern = testContent.plant('fern');

  Plant grown(String plot, {int stage = 3, String kind = 'mushroom'}) =>
      Plant(kind, plot: plot, stage: stage, plantedAt: planted);

  ({Map<String, int> shed, List<ShedPiece> landed}) catchUp(
    List<Plant> plants,
    Map<String, int> shed,
    Duration after, {
    List<Debris> lying = const [],
  }) => Overgrowth.catchUp(
    shed: shed,
    plants: plants,
    kindOf: kindOf,
    bed: bed,
    lying: lying,
    now: planted.add(after),
  );

  test('a plant sheds overnight on some days, on its own seeded clock', () {
    final p = grown('r3c2');
    final month = planted.add(const Duration(days: 30));
    final times = Overgrowth.shedTimes(p, month).toList();
    expect(times, Overgrowth.shedTimes(p, month).toList(), reason: 'seeded');
    for (final t in times) {
      expect(t, Litter.dayOf(t), reason: 'at midnight, with the litter');
      expect(t.isAfter(planted), isTrue);
    }
    expect(times.toSet(), hasLength(times.length), reason: 'once a day');
    expect(times.length, closeTo(30 * Overgrowth.shedChance, 10));
    expect(
      Overgrowth.shedTimes(grown('r3c3'), month),
      isNot(times),
      reason: 'each plant its own clock',
    );
    expect(
      Overgrowth.shedTimes(const Plant('mushroom', plot: 'r3c2'), month),
      isEmpty,
      reason: 'no planting time, no clock',
    );
  });

  test('a plant counted for the first time sheds nothing it owes', () {
    final r = catchUp([grown('r3c2')], const {}, const Duration(days: 3));
    expect(r.landed, isEmpty);
    expect(
      r.shed['r3c2'],
      Overgrowth.dueBy(grown('r3c2'), planted.add(const Duration(days: 3))),
    );
  });

  test('time away is caught up, but never past the caps', () {
    final r = catchUp(
      [grown('r3c2')],
      const {'r3c2': 0},
      const Duration(days: 10),
    );
    expect(r.landed, hasLength(Overgrowth.perPlant));
    expect(r.landed.every((p) => p.shedBy == 'r3c2'), isTrue);
    expect(r.shed['r3c2'], greaterThan(Overgrowth.perPlant), reason: 'skipped');
    // Again with what landed lying there: nothing more.
    final lying = [
      for (final (i, p) in r.landed.indexed)
        Debris(id: i, kind: p.kind, at: p.at, shedBy: p.shedBy),
    ];
    final again = catchUp(
      [grown('r3c2')],
      {'r3c2': 0},
      const Duration(days: 30),
      lying: lying,
    );
    expect(again.landed, isEmpty);
    // A full jar stops at [Overgrowth.most].
    final plots = [for (final p in bed.plots) p.id];
    final all = catchUp(
      [for (final p in plots) grown(p)],
      {for (final p in plots) p: 0},
      const Duration(days: 30),
    );
    expect(all.landed.length, lessThanOrEqualTo(Overgrowth.most));
    expect(all.landed.length, greaterThan(Overgrowth.perPlant));
  });

  test('a plant at its first stage sheds nothing, and its clock runs on', () {
    final young = grown('r3c2', stage: 0);
    final r = catchUp([young], const {'r3c2': 0}, const Duration(days: 7));
    expect(r.landed, isEmpty);
    expect(r.shed['r3c2'], greaterThan(0));
  });

  test('shed pieces land on the open moss in front, on no plot, apart', () {
    final plots = [for (final p in bed.plots) p.id];
    for (final id in plots) {
      for (final kind in [mushroom, fern]) {
        final p = grown(id, kind: kind.id);
        final spots = <Offset>[];
        for (var n = 0; n < 6; n++) {
          final piece = Overgrowth.place(p, kind, n, bed, spots);
          if (piece == null) continue;
          expect(
            Overgrowth.place(p, kind, n, bed, spots),
            piece,
            reason: 'seeded',
          );
          expect(kind.sheds, contains(piece.kind));
          expect(MossEdges.contains(piece.at), isTrue);
          final foot = bed.footOf(id);
          expect(piece.at.dy - foot.dy, inInclusiveRange(10, 30));
          expect(bed.plots.any((q) => q.patch.contains(piece.at)), isFalse);
          for (final o in spots) {
            expect((o - piece.at).distance, greaterThanOrEqualTo(10));
          }
          spots.add(piece.at);
        }
      }
    }
  });

  test('a fern sheds fronds and leaves; a mushroom leaves and twigs', () {
    expect(fern.sheds, ['frond', 'leaf']);
    expect(mushroom.sheds, ['leaf', 'twig']);
    expect(PlantType.defaultSheds, isNotEmpty);
  });

  test('it\'s saved with the garden, and a save it can\'t read is none', () {
    const piece = (
      kind: 'leaf',
      at: Offset(120, 300),
      look: 1,
      flip: true,
      shedBy: 'r3c2',
    );
    final garden = Garden([
      grown('r3c2'),
    ], overgrowth: const Overgrowth(shed: {'r3c2': 5}, pieces: [piece]));
    final back = Garden.fromJson(garden.toJson())!;
    expect(back.overgrowth.shed, {'r3c2': 5});
    expect(back.overgrowth.pieces, [piece]);
    expect(back.settled(bed, kindOf).overgrowth.pieces, [piece]);
    expect(Garden([grown('r3c2')]).toJson().containsKey('overgrowth'), isFalse);
    final odd = Overgrowth.fromJson({
      'shed': {'r3c2': -1, 'r1c1': 'x', 'r2c2': 2},
      'debris': [
        {'kind': 'leaf', 'x': 1},
        'junk',
        {'kind': 'twig', 'x': 100, 'y': 300, 'by': 'r2c2'},
      ],
    });
    expect(odd.shed, {'r2c2': 2});
    expect(odd.pieces.single.kind, 'twig');
    expect(Overgrowth.fromJson('nonsense').isEmpty, isTrue);
  });

  group('in the jar', () {
    late List<Garden> saved;

    TerrariumGame jar({
      Overgrowth overgrowth = Overgrowth.none,
      Duration after = const Duration(days: 10),
    }) {
      saved = [];
      return TerrariumGame(
        plants: [grown('r3c2')],
        overgrowth: overgrowth,
        content: testContent,
        now: FakeClock(planted.add(after)).call,
        onGardenChanged: saved.add,
      );
    }

    List<Debris> shedIn(TerrariumGame game) => [
      for (final d in game.litter.pieces)
        if (d.shedBy != null) d,
    ];

    testWithGame<TerrariumGame>(
      'opening the jar catches up what was shed while away, and saves it',
      () => jar(overgrowth: const Overgrowth(shed: {'r3c2': 0})),
      (game) async {
        await game.ready();
        final shed = shedIn(game);
        expect(shed, hasLength(Overgrowth.perPlant));
        for (final d in shed) {
          expect(game.debrisSprites[d.id], isNotNull);
          expect(game.debrisSprites[d.id]!.dropping, isFalse);
        }
        final last = saved.last.overgrowth;
        expect(last.pieces, hasLength(Overgrowth.perPlant));
        expect(last.shed['r3c2'], greaterThan(Overgrowth.perPlant));
      },
    );

    testWithGame<TerrariumGame>(
      'what was shed comes back where it lay',
      () => jar(
        overgrowth: const Overgrowth(
          shed: {'r3c2': 999},
          pieces: [
            (
              kind: 'twig',
              at: Offset(130, 420),
              look: 0,
              flip: false,
              shedBy: 'r3c2',
            ),
          ],
        ),
      ),
      (game) async {
        await game.ready();
        final shed = shedIn(game);
        expect(shed.single.at, const Offset(130, 420));
        expect(game.anyToRake, isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'raked off, it\'s saved gone; time on, more drops in',
      () => jar(overgrowth: const Overgrowth(shed: {'r3c2': 0})),
      (game) async {
        await game.ready();
        for (final d in shedIn(game)) {
          game.litter.push(d.id, Offset(-100, d.at.dy), game.takenPlots);
        }
        game.update(0);
        expect(shedIn(game), isEmpty);
        expect(saved.last.overgrowth.pieces, isEmpty);
        final count = saved.last.overgrowth.shed['r3c2']!;
        await game.skipAhead(const Duration(days: 7));
        final shed = shedIn(game);
        expect(shed, isNotEmpty);
        expect(shed.length, lessThanOrEqualTo(Overgrowth.perPlant));
        expect(
          shed.any((d) => game.debrisSprites[d.id]!.dropping),
          isTrue,
          reason: 'it drops in',
        );
        expect(saved.last.overgrowth.shed['r3c2'], greaterThan(count));
        expect(saved.last.overgrowth.pieces, hasLength(shed.length));
        for (var i = 0; i < 4 * 60; i++) {
          game.update(1 / 60);
        }
        expect(shed.every((d) => !game.debrisSprites[d.id]!.dropping), isTrue);
      },
    );

    testWithGame<TerrariumGame>(
      'with Reduce Motion it lands without dropping',
      () => jar(overgrowth: const Overgrowth(shed: {'r3c2': 0})),
      (game) async {
        await game.ready();
        game.reduceMotion = true;
        for (final d in shedIn(game)) {
          game.litter.push(d.id, Offset(-100, d.at.dy), game.takenPlots);
        }
        game.update(0);
        await game.skipAhead(const Duration(days: 7));
        expect(shedIn(game), isNotEmpty);
        expect(
          shedIn(game).every((d) => !game.debrisSprites[d.id]!.dropping),
          isTrue,
        );
      },
    );
  });
}
