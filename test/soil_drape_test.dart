import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/soil_drape.dart';

import 'content_helper.dart';
import 'plants_test.dart' show bytesOf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final soil = testContent.plant('mushroom').patch;
  // It steps in coarse pixels, as the patch was drawn.
  const d = TerrariumArt.coarse;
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
    step: d,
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
      expect(c.dy, lessThan(h + 4 * d), reason: 'an art pixel or two down');
    }
    // Every piece is a palette pixel of the patch, drawn from inside it.
    for (final (from, _) in slope.pieces) {
      expect(opaque[from.top.toInt() * w + from.left.toInt()], isTrue);
    }
  });

  test('its pattern is its planting\'s, the same every visit', () {
    final a = SoilDrape.seedOf('bed4');
    expect(SoilDrape.seedOf('bed4'), a);
    expect(SoilDrape.seedOf('bed5'), isNot(a));
    expect(drawn(drape(0.4, seed: a)), drawn(drape(0.4, seed: a)));
    expect(
      drawn(drape(0.4, seed: a)),
      isNot(drawn(drape(0.4, seed: SoilDrape.seedOf('bed2')))),
    );
  });

  testWithGame<TerrariumGame>(
    'a patch on a hill lies on its slope; on the open floor it\'s as painted',
    () => TerrariumGame(
      content: testContent,
      critters: const [],
      plants: const [
        Plant('mushroom', plot: Garden.startingPlot),
        Plant('mushroom', plot: 'bed4'),
      ],
    ),
    (game) async {
      await game.ready();
      for (final patch in game.soilPatches) {
        expect(patch.drape, isNotNull);
      }
      // The bed's front row is on the hill's face: crumbs fall below it.
      final front = game.soilPatches.firstWhere(
        (p) => p.plant.plant.plot == 'bed4',
      );
      expect(
        game.groundFacing(
          front.x.round() + soil.size.width ~/ 2,
          front.y.round() + soil.size.height.toInt(),
        ),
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

  test('at fine pixels it sinks and drops crumbs by whole art pixels', () {
    // A 4 x 6 block, two pixels to an art pixel, its foot on row 1.
    SoilDrape block(int step) => SoilDrape.of(
      width: 4,
      height: 6,
      opaque: List.filled(24, true),
      footRow: 1,
      facing: (_, _) => 0.5,
      seed: 3,
      step: step,
    );
    final fine = block(2);
    for (final (from, to) in fine.pieces) {
      expect(to.size, from.size);
      // Every move is by whole art pixels: down two rows, or a crumb's
      // drop from the rim (its last row or the one above) two or six past
      // the sunken edge.
      if (to.top != from.top) {
        expect(to.top - from.top, isIn([1, 2, 4, 5, 8, 9]), reason: '$from');
      }
    }
    // From the foot down it sinks a whole art pixel (two rows), and the
    // foot's row fills the gap.
    expect(
      fine.pieces.where((p) => p.$1.top == 1 && p.$2.top == 3),
      isNotEmpty,
    );
    expect(
      fine.pieces.where((p) => p.$1.top == 1 && p.$2.top == 2),
      isNotEmpty,
    );
    // (Inside its ragged edge.)
    for (var x = 1; x < 3; x++) {
      for (final y in [2, 3]) {
        expect(
          fine.drawn,
          contains(ui.Offset(x.toDouble(), y.toDouble())),
          reason: 'no gap at ($x, $y)',
        );
      }
    }
  });
}
