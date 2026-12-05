import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/soil_drape.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final soil = testContent.plant('mushroom').patch;
  final w = soil.size.width.toInt(), h = soil.size.height.toInt();
  final footRow = soil.foot.dy.floor();
  late List<bool> opaque;

  setUpAll(() async {
    final codec = await ui.instantiateImageCodec(
      File('assets/images/${soil.maps.sprite}').readAsBytesSync(),
    );
    final px = await bytesOf((await codec.getNextFrame()).image);
    opaque = [for (var i = 3; i < px.length; i += 4) px[i] > 0];
  });

  SoilDrape drape(double slope, {int seed = 7}) => SoilDrape.of(
    width: w,
    height: h,
    opaque: opaque,
    footRow: footRow,
    facing: (_, _) => slope,
    seed: seed,
  );

  Set<ui.Offset> drawn(SoilDrape d) => d.drawn.toSet();

  test('plain draws the patch whole', () {
    final d = SoilDrape.plain(w, h);
    expect(d.drawn, hasLength(w * h));
  });

  test('on flat ground its edge is ragged, but it keeps its shape', () {
    final d = drape(-0.2);
    final px = drawn(d);
    final inside = {
      for (var y = 0; y < h; y++)
        for (var x = 0; x < w; x++)
          if (opaque[y * w + x]) ui.Offset(x.toDouble(), y.toDouble()),
    };
    // Nothing moves on flat ground: every piece is drawn where it was.
    for (final (from, to) in d.pieces) {
      expect(to, from);
    }
    expect(inside.containsAll(px), isTrue, reason: 'no crumbs, no sinking');
    final missing = inside.difference(px);
    expect(missing, isNotEmpty, reason: 'ragged');
    expect(missing.length, lessThan(inside.length ~/ 5), reason: 'slightly');
    // Only edge pixels go: the middle row is whole but for its ends.
    for (var x = 1; x < w - 1; x++) {
      expect(px, contains(ui.Offset(x.toDouble(), footRow.toDouble())));
    }
  });

  test('on a slope facing out, it sinks a row and crumbs fall downhill', () {
    final flat = drawn(drape(-0.2));
    final slope = drape(0.4);
    final px = drawn(slope);
    // Columns whose foot row is drawn again a row down, closing the gap
    // under the sunken rows.
    final sunk = slope.pieces
        .where((p) => p.$1.top == footRow && p.$2.top == footRow + 1)
        .length;
    expect(flat, isNotEmpty);
    expect(sunk, greaterThan(w ~/ 2), reason: 'its near half sinks');
    // The rows above the foot stay put.
    for (final (from, to) in slope.pieces) {
      if (from.top < footRow) expect(to.top, from.top);
    }
    final crumbs = px.where((p) => p.dy > h).toList();
    expect(crumbs, isNotEmpty);
    expect(crumbs.length, lessThan(w), reason: 'a few');
    for (final c in crumbs) {
      expect(c.dy, lessThanOrEqualTo(h + 3), reason: 'a row or two down');
    }
    // Every piece is a palette pixel of the patch, drawn from inside it.
    for (final (from, _) in slope.pieces) {
      expect(opaque[from.top.toInt() * w + from.left.toInt()], isTrue);
    }
  });

  test('its pattern is its planting\'s, the same every visit', () {
    final a = SoilDrape.seedOf('centerFront', 2);
    expect(SoilDrape.seedOf('centerFront', 2), a);
    expect(SoilDrape.seedOf('centerFront', 4), isNot(a));
    expect(drawn(drape(0.4, seed: a)), drawn(drape(0.4, seed: a)));
    expect(
      drawn(drape(0.4, seed: a)),
      isNot(drawn(drape(0.4, seed: SoilDrape.seedOf('centerBack', 1)))),
    );
  });

  testWithGame<TerrariumGame>(
    'a patch on a hill lies on its slope; on the open floor it\'s as painted',
    () => TerrariumGame(
      content: testContent,
      critters: const [],
      plants: const [
        Plant('mushroom', cell: Garden.startingCell),
        Plant('mushroom', cell: (level: 'centerFront', column: 0)),
      ],
    ),
    (game) async {
      await game.ready();
      for (final patch in game.soilPatches) {
        expect(patch.drape, isNotNull);
      }
      // The front level is on the hill's face: crumbs fall below it.
      final front = game.soilPatches.firstWhere(
        (p) => p.plant.plant.cell.level == 'centerFront',
      );
      expect(
        game.groundFacing(front.x.round() + 13, front.y.round() + h),
        greaterThan(SoilDrape.slopeFrom),
      );
      expect(front.drape!.drawn.any((p) => p.dy >= h), isTrue);
      // It draws through its pieces.
      game.update(0.1);
      final recorder = ui.PictureRecorder();
      game.render(ui.Canvas(recorder));
      recorder.endRecording().dispose();
    },
  );
}
