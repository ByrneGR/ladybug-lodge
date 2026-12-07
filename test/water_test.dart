import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/palette.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/terrarium_game.dart';

import 'art_helper.dart';

const _water = TerrariumArt.water;

Future<(Uint8List, int, int)> _sheet() async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/${_water.file}').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  final w = image.width, h = image.height;
  final px = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return (px, w, h);
}

Future<Uint8List> _rgba(ui.Image image) async =>
    (await image.toByteData())!.buffer.asUint8List();

int _rgb(Uint8List px, int i) => (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];

final _palette = {for (final c in Palette.all) c.toARGB32() & 0xFFFFFF};

final _artW = TerrariumArt.size.width.toInt();
final _left = _water.rect.left.toInt(), _top = _water.rect.top.toInt();
final _cellW = _water.rect.width.toInt(), _cellH = _water.rect.height.toInt();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the water\'s frames', () {
    test('are its rect\'s size, side by side, inside the art', () async {
      final (_, w, h) = await _sheet();
      expect(w, _cellW * _water.frames);
      expect(h, _cellH);
      expect(
        (Offset.zero & TerrariumArt.size).intersect(_water.rect),
        _water.rect,
      );
    });

    test(
      'are on the palette, on the art\'s water, and only ever its blues',
      () async {
        final (px, w, _) = await _sheet();
        final art = await artPixelsOf(TerrariumArt.artFile);
        for (var n = 0; n < _water.frames; n++) {
          for (var y = 0; y < _cellH; y++) {
            for (var x = 0; x < _cellW; x++) {
              final i = (y * w + n * _cellW + x) * 4;
              final first = (y * w + x) * 4;
              // The same pixels are water in every frame.
              expect(px[i + 3], px[first + 3]);
              if (px[i + 3] == 0) continue;
              expect(px[i + 3], 255);
              expect(_palette, contains(_rgb(px, i)));
              // Bluish: never stepped into a rock's grey or the moss.
              expect(px[i + 2], greaterThanOrEqualTo(px[i]));
              final a = ((_top + y) * _artW + _left + x) * 4;
              expect(art[a + 2], greaterThanOrEqualTo(art[a]));
            }
          }
        }
      },
    );

    test('move: each frame differs from the painting and the last', () async {
      final (px, w, _) = await _sheet();
      final art = await artPixelsOf(TerrariumArt.artFile);
      Uint8List? last;
      for (var n = 0; n < _water.frames; n++) {
        final cell = Uint8List(_cellW * _cellH * 4);
        var fromArt = 0;
        for (var y = 0; y < _cellH; y++) {
          for (var x = 0; x < _cellW; x++) {
            final i = (y * w + n * _cellW + x) * 4;
            final o = (y * _cellW + x) * 4;
            cell.setRange(o, o + 4, px, i);
            final a = ((_top + y) * _artW + _left + x) * 4;
            if (px[i + 3] > 0 && _rgb(px, i) != _rgb(art, a)) fromArt++;
          }
        }
        expect(fromArt, greaterThan(20), reason: 'frame $n');
        if (last != null) expect(cell, isNot(last), reason: 'frame $n');
        last = cell;
      }
    });
  });

  group('WaterFrames', () {
    test('loops at its pace', () {
      expect(_water.frameAt(0), 0);
      expect(_water.frameAt(1.01 / _water.fps), 1);
      expect(_water.frameAt(_water.frames / _water.fps + 0.01), 0);
      expect(_water.cell(2).left, 2 * _water.rect.width);
    });
  });

  group('in the scene', () {
    testWithGame<TerrariumGame>(
      'flows with time and holds still, as painted, with Reduce Motion',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        game.waterfall.time = 0;
        game.update(0);
        expect(game.litArt.waterFrame, 0);
        game.update(3.01 / _water.fps);
        expect(game.litArt.waterFrame, 3);
        game.reduceMotion = true;
        final time = game.waterfall.time;
        game.update(1);
        expect(game.waterfall.time, time);
        expect(game.litArt.waterFrame, isNull);
        expect(game.litArt.litFrom, same(game.litArt.index));
      },
    );

    testWithGame<TerrariumGame>(
      'the art is lit with the frame\'s water, and only that changes',
      TerrariumGame.new,
      (game) async {
        await game.ready();
        game.waterfall.time = 5 / _water.fps;
        game.update(0);
        expect(game.litArt.waterFrame, 5);
        final shown = await _rgba(game.litArt.litFrom);
        final painted = await _rgba(game.litArt.index);
        final frame = await _rgba(game.waterfall.index);
        final sheetW = _cellW * _water.frames;
        var changed = 0;
        for (var y = 0; y < TerrariumArt.size.height; y++) {
          for (var x = 0; x < _artW; x++) {
            final i = (y * _artW + x) * 4;
            final cx = x - _left, cy = y - _top;
            final inside = cx >= 0 && cx < _cellW && cy >= 0 && cy < _cellH;
            final f = inside ? (cy * sheetW + 5 * _cellW + cx) * 4 : -1;
            if (inside && frame[f + 3] > 0) {
              expect(shown[i], frame[f]);
              if (shown[i] != painted[i]) changed++;
            } else {
              expect(shown[i], painted[i]);
            }
          }
        }
        expect(changed, greaterThan(20));
        // The shown art is lit from it.
        expect(game.litArt.image, isNot(same(game.litArt.albedo)));
      },
    );
  });
}
