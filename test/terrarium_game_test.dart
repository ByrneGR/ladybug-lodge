import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/dust_motes.dart';
import 'package:little_critters/scene/layers/light_beams.dart';
import 'package:little_critters/scene/layers/sun_glow.dart';
import 'package:little_critters/scene/map_debug.dart';
import 'package:little_critters/scene/occluders.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/terrarium_map.dart';

/// A stand-in for a critter: something standing at [footY].
class Stander extends PositionComponent with DepthSorted {
  Stander(this.footY) {
    updateDepth();
  }
  @override
  final double footY;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWithGame<TerrariumGame>(
    'draws its layers back to front',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final kinds =
          (game.world.children.toList()
                ..sort((a, b) => a.priority.compareTo(b.priority)))
              .map((c) => c.runtimeType)
              .toList();
      final light = kinds.sublist(kinds.indexOf(SunGlow));
      expect(light, [SunGlow, LightBeams, DustMotes]);
      expect(
        kinds.whereType<Type>().where((t) => t == OccluderSprite).length,
        game.map.occluders.length,
      );
    },
  );

  testWithGame<TerrariumGame>(
    'every layer renders without throwing',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      game.showMap = true;
      await game.ready();
      for (final child in game.world.children) {
        final rec = ui.PictureRecorder();
        final canvas = ui.Canvas(rec);
        child.renderTree(canvas);
        rec.endRecording().dispose();
      }
    },
  );

  testWithGame<TerrariumGame>(
    'hill fronts are cut from moss pixels',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      for (final o in game.occluderSprites) {
        expect(o.image.width, greaterThan(0), reason: o.occluder.id);
        expect(o.priority, Depth.of(o.occluder.baseY), reason: o.occluder.id);
      }
    },
  );

  testWithGame<TerrariumGame>(
    'things lower on screen draw in front of props, higher ones behind',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final hill = game.occluderSprites.firstWhere(
        (o) => o.occluder.id == 'log',
      );
      final behind = Stander(hill.occluder.baseY - 10);
      final inFront = Stander(hill.occluder.baseY + 2);
      game.world.addAll([behind, inFront]);
      await game.ready();
      expect(behind.priority, lessThan(hill.priority));
      expect(inFront.priority, greaterThan(hill.priority));
      expect(behind.priority, greaterThan(Depth.art));
      expect(inFront.priority, lessThan(Depth.sunGlow));
    },
  );

  testWithGame<TerrariumGame>(
    'the map toggle adds and removes the overlay',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      game.showMap = true;
      await game.ready();
      expect(game.world.children.whereType<MapDebug>(), hasLength(1));
      expect(game.world.children.whereType<DepthProbe>(), hasLength(1));
      game.showMap = false;
      await game.ready();
      expect(game.world.children.whereType<MapDebug>(), isEmpty);
      expect(game.world.children.whereType<DepthProbe>(), isEmpty);
    },
  );

  testWithGame<TerrariumGame>(
    'the probe walks the paths, resorting as it goes',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      game.showMap = true;
      await game.ready();
      final probe = game.world.children.whereType<DepthProbe>().single;
      final start = probe.position.clone();
      game.update(2);
      expect(probe.position, isNot(start));
      expect(probe.priority, Depth.of(probe.position.y));
    },
  );

  testWithGame<TerrariumGame>(
    'dust drifts, and holds still with Reduce Motion',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      final dust = game.world.children.whereType<DustMotes>().single;
      final before = dust.motes.first.position;
      game.update(1);
      expect(dust.motes.first.position, isNot(before));
      expect(
        dust.motes.every((m) => DustMotes.area.inflate(1).contains(m.position)),
        isTrue,
      );
      game.reduceMotion = true;
      final held = dust.motes.first.position;
      game.update(1);
      expect(dust.motes.first.position, held);
    },
  );

  testWithGame<TerrariumGame>(
    'dust is brighter in a shaft than in a mullion\'s shadow',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      // Just below the window, under the second pane's middle and under
      // the mullion beside it (the shafts slant right as they fall).
      const row = 200.0;
      final slant =
          LightBeams.shiftAt(LightBeams.farRow) /
          (LightBeams.farRow - LightBeams.windowTop) *
          (row - LightBeams.windowTop);
      final pane = TerrariumArt.windowPanes[1];
      final mullion = (pane.right + TerrariumArt.windowPanes[2].left) / 2;
      final inside = ui.Offset(pane.center.dx + slant, row);
      final outside = ui.Offset(mullion + slant, row);
      expect(game.beams.shaftAt(inside), greaterThan(0.3));
      expect(game.beams.shaftAt(outside), 0);
      expect(game.beams.shaftAt(const ui.Offset(-100, 200)), 0);
    },
  );

  testWithGame<TerrariumGame>(
    'the beams leave the window\'s sky panes clear',
    TerrariumGame.new,
    (game) async {
      await game.ready();
      // Under the second pane, between the window and its pool.
      final belowWindow = ui.Offset(
        TerrariumArt.windowPanes[1].center.dx + 10,
        LightBeams.wallRow,
      );
      expect(
        TerrariumArt.windowPanes.any((p) => p.contains(belowWindow)),
        isFalse,
      );
      expect(TerrariumArt.glass.contains(belowWindow), isTrue);
      expect(game.beams.shaftAt(belowWindow), greaterThan(0));
      for (final pane in TerrariumArt.windowPanes) {
        expect(game.beams.shaftAt(pane.center), 0);
        expect(game.beams.intensityAt(pane.center), 0);
      }

      // And as drawn: nothing over any pane, light just below the window.
      final size = TerrariumArt.size;
      final rec = ui.PictureRecorder();
      game.beams.render(ui.Canvas(rec));
      final image = await rec.endRecording().toImage(
        size.width.toInt(),
        size.height.toInt(),
      );
      final bytes = (await image.toByteData())!;
      int alphaAt(ui.Offset p) =>
          bytes.getUint8((p.dy.floor() * image.width + p.dx.floor()) * 4 + 3);
      expect(alphaAt(belowWindow), greaterThan(0));
      for (final pane in TerrariumArt.windowPanes) {
        for (var y = pane.top; y < pane.bottom; y++) {
          for (var x = pane.left; x < pane.right; x++) {
            expect(alphaAt(ui.Offset(x, y)), 0, reason: 'at ($x, $y)');
          }
        }
      }
    },
  );

  testWithGame<TerrariumGame>('fits the camera on resize', TerrariumGame.new, (
    game,
  ) async {
    await game.ready();
    game.setDevicePixelRatio(3);
    game.onGameResize(Vector2(402, 874));
    expect(game.fit!.scale, 3);
    expect(game.camera.viewfinder.zoom, closeTo(1, 1e-6));
  });

  test('OccluderCut keeps only moss inside the outline', () {
    final hill = TerrariumGameTestData.square;
    // 4 x 4 image: left half moss, right half dirt.
    final rgba = TerrariumGameTestData.halfMoss(4, 4);
    final cut = OccluderCut.of(hill, rgba, 4, 4);
    expect(cut.width, 4);
    expect(cut.opaquePixels, 8);
    expect(OccluderCut.of(hill, rgba, 4, 4, mossOnly: false).opaquePixels, 16);
  });
}

abstract final class TerrariumGameTestData {
  static const square = Occluder('sq', [
    ui.Offset(0, 0),
    ui.Offset(4, 0),
    ui.Offset(4, 4),
    ui.Offset(0, 4),
  ], baseY: 4);

  static Uint8List halfMoss(int w, int h) {
    final moss = Palette.ramps['moss']!.first.toARGB32();
    final dirt = Palette.ramps['wood']!.first.toARGB32();
    final out = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final c = x < w / 2 ? moss : dirt;
        final i = (y * w + x) * 4;
        out[i] = (c >> 16) & 0xFF;
        out[i + 1] = (c >> 8) & 0xFF;
        out[i + 2] = c & 0xFF;
        out[i + 3] = 0xFF;
      }
    }
    return out;
  }
}
