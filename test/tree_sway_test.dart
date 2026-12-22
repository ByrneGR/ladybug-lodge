import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/depth.dart';
import 'package:little_critters/scene/layers/tree_sway.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';

final _t0 = DateTime(2026, 12, 1, 9);

TerrariumGame _on(int day) => TerrariumGame(
  now: () => _t0.add(const Duration(seconds: 60)),
  dayRun: DayRun(first: day, from: _t0),
);

/// Steps only the breeze and the trees, [seconds] in frames of 1/30 s.
void _run(TerrariumGame game, double seconds, [void Function()? each]) {
  for (var t = 0.0; t < seconds; t += 1 / 30) {
    game.breeze.update(1 / 30);
    game.treeSway.update(1 / 30);
    each?.call();
  }
}

Future<(Uint8List, int, int)> _pixels(String file) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$file').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  return (
    (await image.toByteData())!.buffer.asUint8List(),
    image.width,
    image.height,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the crowns are the near trees\' tops, never a house', () async {
    final (px, w, h) = await _pixels(TreeSway.crownsFile);
    expect(
      (w, h),
      (TerrariumArt.view.width.toInt(), TerrariumArt.view.height.toInt()),
    );
    var top = 0, mid = 0;
    for (var i = 0; i < w * h; i++) {
      final (r, g, b) = (px[i * 4], px[i * 4 + 1], px[i * 4 + 2]);
      if (r > 0) top++;
      if (g > 0) mid++;
      // A crown that leans may cover where it is.
      if (r > 0 || g > 0) expect(b, 255);
      expect(r > 0 && g > 0, isFalse, reason: 'one band each');
    }
    expect(top, greaterThan(500));
    expect(mid, greaterThan(500));
    // A roof the robin lands on is a house: no crown may cover it.
    final ridge = TerrariumArt.robin.perches.first;
    final x = (ridge.left - TerrariumArt.view.left).toInt();
    final y = (ridge.row + 2 - TerrariumArt.view.top).toInt();
    expect(px[(y * w + x) * 4 + 2], 0);
  });

  test('draws over the far birds, behind the robin and the room', () {
    expect(Depth.treeSway, greaterThan(Depth.birds));
    expect(Depth.treeSway, lessThan(Depth.roofBird));
    expect(Depth.treeSway, lessThan(Depth.roomCat));
  });

  testWithGame<TerrariumGame>(
    'a gust leans the crowns its way, strip by strip, then they settle',
    () => _on(0),
    (game) async {
      await game.ready();
      final trees = game.treeSway;
      _run(game, 0.2);
      expect(trees.leans.every((l) => l.abs() < 1), isTrue, reason: 'calm');
      game.breeze.gust();
      final most = List.filled(TreeSway.strips, 0);
      final leanedAt = List.filled(TreeSway.strips, -1.0);
      var t = 0.0;
      _run(game, 4, () {
        t += 1 / 30;
        for (var i = 0; i < TreeSway.strips; i++) {
          final s = trees.shiftOf(i, 0);
          if (s > most[i]) most[i] = s;
          if (s >= 1 && leanedAt[i] < 0) leanedAt[i] = t;
          expect(s.abs(), lessThanOrEqualTo(TreeSway.leanMost));
          expect(
            trees.shiftOf(i, 1).abs(),
            lessThanOrEqualTo(s.abs()),
            reason: 'the lower rows lean less',
          );
        }
      });
      expect(most.every((m) => m >= 1), isTrue, reason: 'every strip leans');
      expect(
        leanedAt.last,
        greaterThan(leanedAt.first),
        reason: 'the gust rolls left to right',
      );
      game.reduceMotion = true;
      _run(game, 0.1);
      expect(trees.leans.every((l) => l == 0), isTrue);
    },
  );

  testWithGame<TerrariumGame>(
    'every day\'s crowns are cut from its own view',
    () => _on(0),
    (game) async {
      await game.ready();
      final days = game.treeSway.days;
      expect(days, hasLength(WindowDays.all.length));
      final (mask, w, _) = await _pixels(TreeSway.crownsFile);
      final (snow, _, _) = await _pixels(WindowDays.snow.viewFile!);
      final top = (await days[1].$1.toByteData())!.buffer.asUint8List();
      final cover = (await game.treeSway.cover.toByteData())!.buffer
          .asUint8List();
      var crown = 0;
      for (var i = 0; i < top.length ~/ 4; i++) {
        expect(cover[i * 4 + 3], mask[i * 4 + 2], reason: 'cover at $i');
        if (mask[i * 4] == 0) {
          expect(top[i * 4 + 3], 0, reason: 'clear off the crowns at $i');
          continue;
        }
        crown++;
        expect(top.sublist(i * 4, i * 4 + 4), snow.sublist(i * 4, i * 4 + 4));
      }
      expect(crown, greaterThan(0));
      expect(w, TerrariumArt.view.width.toInt());
    },
  );
}
