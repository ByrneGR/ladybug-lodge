import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/watering.dart';
import 'package:little_critters/terrarium_screen.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/litter.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/saw.dart';
import 'package:little_critters/world/wallet.dart';

import 'content_helper.dart';
import 'garden_test.dart' show FakeClock, planted, bed, kindOf;

void main() {
  unshelveNectar();
  TestWidgetsFlutterBinding.ensureInitialized();

  final fern = testContent.plant('fern');
  final over = fern.overgrowth!;
  final last = fern.stages.length - 1;

  /// A fern grown at [planted] on [plot].
  Plant grownFern([String plot = 'r3c2']) => Plant(
    'fern',
    plot: plot,
    stage: last,
    plantedAt: planted,
    growth: fern.growthTo(last),
  );

  /// When [plant]'s drying-out is whole.
  DateTime wholeAt(Plant plant) =>
      plant.tidySince(fern)!.add(over.tidyTimeOn(plant.plot));

  group('the rules', () {
    test('the fern and fittonia overgrow; each piece is a clipping', () {
      for (final id in ['fern', 'fittonia']) {
        final o = testContent.plant(id).overgrowth!;
        expect(o.pieces, isNotEmpty);
        expect(o.clipping, '${id}_clipping');
        expect(Litter.kinds, isNot(contains(o.clipping)), reason: 'no drifts');
        final clip = testContent.debrisKind(o.clipping)!;
        expect(clip.looks, o.pieces.length, reason: 'a look a piece');
        expect(clip.from, hasLength(o.pieces.length));
        for (final (i, p) in o.pieces.indexed) {
          expect(
            (clip.from[i] - p.middle).distance,
            lessThan(clip.size.longestSide),
            reason: 'each falls from about where its cut is',
          );
        }
        final size = testContent.plant(id).size;
        for (final p in o.pieces) {
          for (final end in [p.from, p.to]) {
            expect((ui.Offset.zero & size).contains(end), isTrue);
          }
        }
      }
    });

    test('a grown plant stays tidy, then dries out one or two pieces', () {
      final p = grownFern();
      final spell = over.tidyTimeOn(p.plot);
      expect(p.overgrowthAt(fern, planted.add(spell * 0.4)), isEmpty);
      final drying = p.overgrowthAt(fern, planted.add(spell * 0.6));
      expect(drying, isNotEmpty);
      expect(drying.values, everyElement(lessThan(PlantOvergrowth.trimFrom)));
      expect(p.toTrim(fern, planted.add(spell * 0.6)), isEmpty);
      final browned = planted.add(spell * 0.8);
      expect(
        p.toTrim(fern, browned),
        isNotEmpty,
        reason: 'plainly brown, so ready before it\'s dried through',
      );
      expect(p.overgrowthAt(fern, browned).values, contains(lessThan(1)));
      final whole = p.toTrim(fern, wholeAt(p));
      expect(whole.length, inInclusiveRange(1, PlantOvergrowth.most));
      expect(p.overgrown(fern, wholeAt(p)), isTrue);
      expect(p.overgrowsIn(fern, wholeAt(p)), Duration.zero);
    });

    test('its tidy spell is its kind\'s, give or take a fifth by plot', () {
      for (final plot in bed.bed.plots.take(8)) {
        final t = over.tidyTimeOn(plot.id);
        expect(t, greaterThanOrEqualTo(over.tidyTime * 0.8));
        expect(t, lessThanOrEqualTo(over.tidyTime * 1.2));
        expect(over.tidyTimeOn(plot.id), t, reason: 'the same every time');
      }
    });

    test('a seed, a young plant or one that never grows doesn\'t', () {
      final young = Plant('fern', plot: 'r3c2', plantedAt: planted);
      final later = planted.add(const Duration(days: 3));
      expect(young.overgrowthAt(fern, later), isEmpty);
      const seed = Plant('fern', plot: 'r3c2', sowing: 0);
      expect(seed.overgrowthAt(fern, later), isEmpty);
      final mushroom = testContent.plant('mushroom');
      expect(mushroom.overgrowth, isNull);
    });

    test('sawing off the last piece leaves it tidy till the next day', () {
      var p = grownFern();
      final at = wholeAt(p);
      final pieces = p.toTrim(fern, at);
      for (final (i, piece) in pieces.indexed) {
        p = p.trimmed(fern, piece, at);
        if (i < pieces.length - 1) {
          expect(p.snipped, contains(piece));
          expect(p.toTrim(fern, at), isNot(contains(piece)));
        }
      }
      expect(p.snipped, isEmpty);
      final tomorrow = Plant.nextDayAfter(at);
      expect(p.tidyAt, tomorrow);
      expect(tomorrow.isAfter(at), isTrue);
      expect(tomorrow.toLocal().hour, 0, reason: 'midnight, by the clock');
      final spell = fern.overgrowth!.tidyTimeOn(p.plot);
      expect(
        p.overgrowthAt(fern, at.add(spell * 2)),
        isEmpty,
        reason: 'it waits for the next day, however long that is',
      );
      expect(p.overgrowthAt(fern, tomorrow.add(spell * 0.4)), isEmpty);
      expect(p.overgrown(fern, wholeAt(p)), isTrue, reason: 'and again');
      expect(wholeAt(p), tomorrow.add(spell), reason: 'once a day at most');
    });

    test('watering it grown doesn\'t reset its overgrowth', () {
      final p = grownFern();
      final watered = p.watered(fern, planted.add(const Duration(minutes: 5)));
      expect(watered.tidySince(fern), planted);
    });

    test('one with a bite out of it isn\'t overgrown till it\'s whole', () {
      final p = grownFern();
      final at = wholeAt(p);
      expect(p.overgrown(fern, at), isTrue);
      final bitten = p.eaten(fern, at, PlantSide.left);
      expect(bitten.overgrowthAt(fern, at), isEmpty);
      expect(bitten.overgrown(fern, at), isFalse);
      expect(bitten.overgrowsIn(fern, at), isNull);
      final whole = bitten.copyWith(bites: Bitten.none);
      expect(whole.toTrim(fern, at), p.toTrim(fern, at));
    });

    test('a plant growing up is tidy from when it got there', () {
      final crook = fern.stages.length - 2;
      final p = Plant(
        'fern',
        plot: 'r3c2',
        stage: crook,
        plantedAt: planted,
        growth: fern.growthTo(crook),
      ).watered(fern, planted);
      final grown = planted.add(fern.stages[crook].growTime!);
      expect(p.grownAt(fern), grown);
      expect(p.tidySince(fern), grown);
    });

    test('the pieces dried out differ from one drying-out to the next', () {
      final seen = <String>{};
      for (var s = 0; s < 40; s++) {
        final out = over.grownOut(s * 7919);
        expect(out.length, inInclusiveRange(1, PlantOvergrowth.most));
        expect(out.toSet(), hasLength(out.length));
        seen.add(out.join(','));
      }
      expect(seen.length, greaterThan(over.pieces.length));
    });
  });

  /// Which pixels of `assets/images/plants/[name].png` are opaque.
  Future<List<bool>> solidOf(String name) async {
    final codec = await ui.instantiateImageCodec(
      File('assets/images/plants/$name.png').readAsBytesSync(),
    );
    final image = (await codec.getNextFrame()).image;
    final Uint8List px = (await image.toByteData())!.buffer.asUint8List();
    image.dispose();
    return [for (var i = 3; i < px.length; i += 4) px[i] > 0];
  }

  test(
    'each piece dries in from its tip, inside the plant, off its bites',
    () async {
      for (final id in ['fern', 'fittonia']) {
        final type = testContent.plant(id);
        final o = type.overgrowth!;
        final grown = '${id}_grown';
        final under = [
          await solidOf(grown),
          for (final b in type.bites!.looks)
            await solidOf('${grown}_bitten_${b.left}_${b.right}'),
        ];
        for (final piece in o.pieces) {
          List<bool>? before;
          for (var k = 1; k <= o.frames; k++) {
            final look = await solidOf('${grown}_over_${piece.name}_$k');
            final n = look.where((v) => v).length;
            expect(n, greaterThan(0), reason: '$id ${piece.name} $k');
            for (var i = 0; i < look.length; i++) {
              if (!look[i]) continue;
              for (final u in under) {
                expect(u[i], isTrue, reason: '$id ${piece.name} on a bite');
              }
            }
            if (before != null) {
              for (var i = 0; i < look.length; i++) {
                if (before[i]) expect(look[i], isTrue, reason: 'it only dries');
              }
            }
            before = look;
          }
        }
      }
    },
  );

  group('the save', () {
    test('keeps when it was tidy and what\'s been sawn off', () {
      final at = DateTime.utc(2026, 12, 6, 10);
      final p = grownFern().withSnipped({1}, tidyAt: at);
      final back = Garden.fromJson(Garden([p]).toJson())!.plants.single;
      expect(back.tidyAt, at);
      expect(back.snipped, {1});
      final whole = Garden.fromJson(Garden([grownFern()]).toJson())!;
      expect(whole.toJson()['plants'].toString(), isNot(contains('snipped')));
    });

    test('settling drops pieces its kind doesn\'t have', () {
      final p = grownFern().withSnipped({0, 9});
      final settled = Garden([p]).settled(bed.bed, kindOf).plants.single;
      expect(settled.snipped, {0});
    });

    test('overgrowth it can\'t read is worked out again', () {
      final json = Garden([grownFern()]).toJson();
      final plant = (json['plants']! as List).single as Map<String, Object?>;
      plant['tidyAt'] = 'soon';
      plant['snipped'] = 'some';
      final back = Garden.fromJson(json)!.plants.single;
      expect(back.tidyAt, isNull);
      expect(back.snipped, isEmpty);
    });
  });

  group('the saw', () {
    const line = (
      plot: 'r3c2',
      piece: 0,
      from: ui.Offset(100, 100),
      to: ui.Offset(112, 100),
    );

    test('sawing back and forth across a line cuts it', () {
      final saw = Saw();
      var t = 0.0;
      final cuts = <CutLine>[];
      for (var i = 0; i < Saw.strokesToCut; i++) {
        final down = i.isEven;
        final step = saw.move(
          ui.Offset(106, down ? 94 : 106),
          ui.Offset(106, down ? 106 : 94),
          t += 0.2,
          [line],
        );
        cuts.addAll(step.cuts);
        if (i < Saw.strokesToCut - 1) expect(step.strokes, 1);
      }
      expect(cuts, [line]);
      expect(saw.progress(line), 0);
    });

    test('going on the same way, or stopping a while, doesn\'t', () {
      final saw = Saw();
      for (var i = 0; i < 8; i++) {
        saw.move(ui.Offset(106, 94.0 + i), ui.Offset(106, 95.0 + i), i * 0.1, [
          line,
        ]);
      }
      expect(saw.progress(line), 1 / Saw.strokesToCut);
      final restart = saw.move(
        const ui.Offset(106, 106),
        const ui.Offset(106, 94),
        10,
        [line],
      );
      expect(restart.cuts, isEmpty);
      expect(saw.progress(line), 1 / Saw.strokesToCut);
    });

    test('a move nowhere near a line does nothing', () {
      final saw = Saw();
      final step = saw.move(
        const ui.Offset(10, 10),
        const ui.Offset(10, 30),
        0,
        [line],
      );
      expect(step.strokes, 0);
      expect(Saw.near(const ui.Offset(106, 101), [line]), isTrue);
      expect(Saw.near(const ui.Offset(10, 10), [line]), isFalse);
    });
  });

  test('a sawn-off piece lands as itself in front, on the open moss', () {
    final litter = Litter(now: () => planted, random: math.Random(3));
    final plot = bed.bed.plot('r3c2');
    final around = plot.foot + const ui.Offset(0, TerrariumGame.clipFront);
    final first = litter.clip(
      'fern_clipping',
      2,
      around,
      keepOff: (p) => plot.patch.contains(p),
    )!;
    expect(first.kind, 'fern_clipping');
    expect(first.look, 2, reason: 'the piece it was');
    expect(first.flip, isFalse, reason: 'as it was on the plant');
    expect(first.at, around, reason: 'right there, with room');
    final next = litter.clip('fern_clipping', 0, around)!;
    expect(
      (next.at - first.at).distance,
      greaterThanOrEqualTo(Litter.clipApart),
    );
    expect(
      (next.at - around).distance,
      lessThanOrEqualTo(Litter.clipReach + 2),
    );
  });

  test('the plant card says when it needs a trim', () {
    final p = grownFern();
    expect(soilNote(fern, p, planted), 'Needs misting for nectar');
    expect(soilNote(fern, p, wholeAt(p)), 'Overgrown · Needs a trim');
  });

  test('an idle nudge points at the shears after the rake', () {
    expect(
      toolToNudge(
        hungry: false,
        toWater: false,
        toRake: false,
        toTrim: true,
        plants: 3,
        painted: true,
      ),
      JarTool.shears,
    );
    expect(
      toolToNudge(
        hungry: false,
        toWater: false,
        toRake: true,
        toTrim: true,
        plants: 3,
        painted: true,
      ),
      JarTool.rake,
    );
  });

  group('in the jar', () {
    late FakeClock clock;
    TerrariumGame jar() {
      clock = FakeClock(planted);
      final p = grownFern();
      clock.time = wholeAt(p).add(const Duration(seconds: 1));
      return TerrariumGame(
        critters: const [],
        content: testContent,
        plants: [p],
        now: clock.call,
        wallet: Wallet.starting,
        litter: LitterState(next: planted.add(const Duration(days: 9))),
        random: math.Random(4),
      );
    }

    ui.Offset screen(TerrariumGame game, ui.Offset art) =>
        game.fit!.artOrigin + art * game.fit!.zoom;

    /// Saws back and forth across [line] until it's cut.
    void sawThrough(TerrariumGame game, CutLine line) {
      final mid = (line.from + line.to) / 2;
      final along = line.to - line.from;
      final across = ui.Offset(-along.dy, along.dx) / along.distance * 8;
      game.sawStart(screen(game, mid - across));
      for (var i = 0; i < Saw.strokesToCut; i++) {
        for (var k = 1; k <= 6; k++) {
          game.update(1 / 60);
          final t = i.isEven ? k / 6 : 1 - k / 6;
          game.sawMove(
            screen(game, ui.Offset.lerp(mid - across, mid + across, t)!),
          );
        }
      }
      game.sawEnd();
    }

    testWithGame<TerrariumGame>(
      'a grown fern opens overgrown, and the shears saw it tidy',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        final pieces = sprite.toTrim;
        expect(pieces, isNotEmpty);
        expect(game.anyToTrim, isTrue);
        expect(game.cutLines, hasLength(pieces.length));
        final dew = game.wallet!.dew;
        var snips = 0;
        var tidied = false;
        game.onSnipped = (_, {required tidy}) {
          snips++;
          tidied = tidy;
        };
        expect(game.piecesToTrim, pieces.length, reason: 'the Shears\' count');
        expect(game.startTrimming(), isTrue);
        for (final (i, line) in game.cutLines.indexed) {
          sawThrough(game, line);
          if (i > 0) continue;
          final falling = game.debrisSprites.values.single;
          expect(falling.debris.look, line.piece);
          expect(falling.dropping, isTrue, reason: 'it falls from the plant');
          expect(falling.at.dy, lessThan(falling.debris.at.dy));
          expect(
            (falling.at -
                    (sprite.foot - fern.foot + over.pieces[line.piece].middle))
                .distance,
            lessThan(16),
            reason: 'from about where it was',
          );
        }
        expect(game.piecesToTrim, 0);
        expect(snips, pieces.length);
        expect(tidied, isTrue);
        expect(sprite.toTrim, isEmpty);
        expect(game.anyToTrim, isFalse);
        expect(game.trimming, isFalse, reason: 'put away once all are off');
        expect(sprite.plant.tidyAt, Plant.nextDayAfter(game.gardenTime));
        expect(
          game.litter.pieces.where((d) => d.kind == over.clipping),
          hasLength(pieces.length),
          reason: 'its clippings lie on the moss for the rake',
        );
        expect(
          [
            for (final d in game.litter.pieces)
              if (d.kind == over.clipping) d.look,
          ]..sort(),
          pieces,
          reason: 'each piece lies there as itself',
        );
        expect(game.wallet!.dew, dew + pieces.length * Earning.trimmed.dew);
        expect(game.gardenNow.plants.single.tidyAt, sprite.plant.tidyAt);
      },
    );

    testWithGame<TerrariumGame>(
      'a bite out of an overgrown fern hides its dried pieces at once',
      jar,
      (game) async {
        await game.ready();
        final sprite = game.plantSprites.single;
        expect(sprite.toTrim, isNotEmpty);
        game.bite(sprite, PlantSide.left);
        expect(sprite.dried, isEmpty);
        expect(game.anyToTrim, isFalse);
        expect(game.startTrimming(), isFalse);
      },
    );

    testWithGame<TerrariumGame>(
      'the shears stay away with nothing overgrown',
      () {
        clock = FakeClock(planted);
        return TerrariumGame(
          critters: const [],
          content: testContent,
          plants: [grownFern()],
          now: clock.call,
        );
      },
      (game) async {
        await game.ready();
        expect(game.anyToTrim, isFalse);
        expect(game.startTrimming(), isFalse);
        expect(game.plantSprites.single.dried, isEmpty);
      },
    );
  });
}
