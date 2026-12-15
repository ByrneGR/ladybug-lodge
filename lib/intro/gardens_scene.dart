import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'intro_art.dart';
import 'intro_scenes.dart';

/// Close up in the town's gardens on a summer's day, the camera panning
/// along a house: a hedge where an ant carries an egg home with its little
/// ones behind it, a window box where baby caterpillars inch along under a
/// butterfly, and last a flowerpot where a ladybug walks her two babies
/// over to their clutch of eggs. "Tiny lives are just beginning."
class GardensScene extends IntroScene {
  GardensScene(super.stage);

  /// The gardens are this wide; the camera pans [panMost] along them over
  /// [panTime] seconds.
  static const width = 1000.0;
  static const panMost = width - stageW;
  static const panTime = 9.0;

  /// Where the hedge ends and the house begins, and where the window box
  /// gives way to the flowerpot.
  static const houseAt = 360.0, potAt = 600.0;

  /// The ground each family walks on: the hedge's soil, the window box's
  /// rim and the pot's rim.
  static const soilY = 274.0, boxY = 232.0, rimY = 212.0;

  /// The pot's rim, end to end.
  static const rimFrom = 612.0, rimTo = 988.0;

  /// The ladybugs walk from [walkFrom] after [walkAfter] seconds, at
  /// [walkSpeed], and stop at [walkTo] (the mother's feet; the babies'
  /// are [babies] behind hers, their tails trailing).
  static const walkFrom = 780.0, walkTo = 860.0, babies = [116.0, 44.0];
  static const walkAfter = 2.5, walkSpeed = 16.0;

  /// Where the ladybugs' eggs lie, on a leaf over the pot.
  static const clutch = [(906.0, 150.0), (928.0, 152.0), (950.0, 150.0)];

  /// How far the camera has panned.
  double pan = 0;

  /// Seconds since the scene began.
  double time = 0;

  late final ui.Image _ground = _paintGround();

  /// The mother's feet at [time]: walking over to the eggs, or there
  /// already when [still] (Reduce Motion).
  static double motherAt(double time, {bool still = false}) => still
      ? walkTo
      : math.min(walkTo, walkFrom + math.max(0, time - walkAfter) * walkSpeed);

  @override
  void paint(Canvas c, double dt) {
    time += dt;
    final rm = stage.reduceMotion;
    c
      ..save()
      ..translate(-pan.roundToDouble(), 0)
      ..drawImage(_ground, Offset.zero, crisp);
    _ants(c, rm);
    _windowBox(c, rm);
    _ladybugs(c, rm);
    c.restore();
    stage.sun(c, 40, -20, 360, .28);
  }

  void _ants(Canvas c, bool rm) {
    final art = stage.art;
    final go = rm ? 0.0 : math.min(time * 10, 200.0);
    void ant(ui.Image image, double x) => c.drawImage(
      image,
      Offset(x.roundToDouble(), soilY - image.height),
      crisp,
    );
    final step = (go / 3).floor() % 2;
    ant(art.ant[step], 70 + go);
    ant(art.antKid[1 - step], 44 + go);
    ant(art.antKid[step], 20 + go);
  }

  void _windowBox(Canvas c, bool rm) {
    final art = stage.art;
    for (final (i, x0) in [404.0, 446.0].indexed) {
      final t = time + i * .6;
      final arched = !rm && (t / .7).floor().isOdd;
      final x = rm ? x0 : math.min(x0 + t * 3, x0 + 120);
      final image = art.caterpillar[arched ? 1 : 0];
      c.drawImage(
        image,
        Offset(x.roundToDouble(), boxY - image.height + 1),
        crisp,
      );
    }
    final fly = rm ? 0.0 : time;
    final bx = 470 + 46 * math.sin(fly * .7);
    final by =
        132 + 16 * math.sin(fly * 1.4) + (rm ? 0 : 2 * math.sin(fly * 9));
    final image = art.butterfly[!rm && (time / .12).floor().isOdd ? 1 : 0];
    c.drawImage(image, Offset(coarse(bx), coarse(by)), crisp);
  }

  void _ladybugs(Canvas c, bool rm) {
    final art = stage.art;
    for (final (x, y) in clutch) {
      stage.egg(c, 0, x, y);
    }
    final mother = motherAt(time, still: rm);
    final walks = mother < walkTo && time > walkAfter;
    // A pose each by its sheet's column: rest, blinking, happy, walking.
    int pose(double x, double phase, {required int walk0, required int happy}) {
      if (walks) return walk0 + (x / 2).floor() % 8;
      if (rm) return 0;
      final t = (time + phase) % 4.4;
      if (t > 1 && t < 1.06 || t > 1.18 && t < 1.24) return 3;
      if (t >= 1.06 && t <= 1.18) return 4;
      if (t > 2.4 && t < 3.6) return happy;
      return 0;
    }

    void bug(ui.Image sheet, int frame, double x, double footX, double footY) {
      const w = 76.0;
      c.drawImageRect(
        sheet,
        Rect.fromLTWH(frame * w, 0, w, footY),
        Rect.fromLTWH((x - footX).roundToDouble(), rimY - footY, w, footY),
        crisp,
      );
    }

    for (final (i, behind) in babies.indexed) {
      final x = mother - behind;
      bug(
        art.ladybugBaby,
        pose(x, i * 1.7 + .9, walk0: 7, happy: 15),
        x,
        46,
        52,
      );
    }
    bug(art.ladybug, pose(mother, 0, walk0: 8, happy: 46), mother, 38, 68);
  }

  /// How lit the hedge is at ([x], [y]), 0 to 3: its leaves in clumps
  /// [clump] apart, each lit on its upper left and shaded round its rim.
  static int _leafShade(int x, int y) {
    const clump = 14;
    final cx = x ~/ clump, cy = y ~/ clump;
    var best = double.infinity;
    var dx = 0.0, dy = 0.0;
    for (var j = cy - 1; j <= cy + 1; j++) {
      for (var i = cx - 1; i <= cx + 1; i++) {
        final h = math.Random(i * 7919 + j * 104729);
        final ox = (i + .2 + h.nextDouble() * .6) * clump;
        final oy = (j + .2 + h.nextDouble() * .6) * clump;
        final d = (x - ox) * (x - ox) + (y - oy) * (y - oy);
        if (d < best) {
          best = d;
          dx = (x - ox) / clump;
          dy = (y - oy) / clump;
        }
      }
    }
    final r = math.sqrt(best) / clump;
    if (r > .62) return 0;
    if (dx + dy < -.35) return 3;
    if (dx + dy > .3 || r > .48) return 1;
    return 2;
  }

  /// The hedge, the house with its window box, and the flowerpot on the
  /// sill, drawn once on coarse pixels.
  static ui.Image _paintGround() {
    final px = Px(width.toInt(), stageH.toInt());
    const wall = Color(0xFFEBD9B5), siding = Color(0xFFD6BF95);
    const soil = Color(0xFF6B4A33), soilD = Color(0xFF4E3424);
    const pebble = Color(0xFF9C7A5A);
    const hedge = [
      Color(0xFF2E5A34),
      Color(0xFF3F7A3E),
      Color(0xFF5A9A48),
      Color(0xFF86BE5C),
    ];
    final r = math.Random(5);
    for (var y = 0; y < stageH; y += 2) {
      for (var x = 0; x < width; x += 2) {
        if (x < houseAt) {
          final top = 118 + 14 * math.sin(x * .045) + 8 * math.sin(x * .13 + 1);
          if (y >= soilY - 6) {
            final dot = r.nextDouble() < .05;
            px.r(x, y, 2, 2, dot ? pebble : (y < soilY ? soilD : soil));
          } else if (y >= top) {
            final depth = (y - top) / (soilY - top);
            var i = _leafShade(x, y);
            if (depth > .7 && i > 1) i--;
            if (y - top < 4) i = 3;
            px.r(x, y, 2, 2, hedge[i]);
          }
        } else {
          px.r(x, y, 2, 2, y % 16 == 14 ? siding : wall);
        }
      }
    }
    // The house's corner, and its shade on the hedge side.
    px
      ..r(houseAt, 0, 4, stageH, const Color(0xFFC4AA80))
      ..r(houseAt + 4, 0, 2, stageH, const Color(0xFFF6EAD0));

    // The window, over the window box.
    const frame = Color(0xFFF8F2E4), glass = Color(0xFF9FC4E0);
    px
      ..r(406, 28, 168, 160, const Color(0xFFB79C70))
      ..r(408, 30, 164, 156, frame)
      ..r(416, 38, 148, 140, glass)
      ..r(488, 38, 4, 140, frame)
      ..r(416, 104, 148, 4, frame);
    for (var i = 0; i < 40; i += 2) {
      px.r(424 + i, 70 - i, 2, 2, const Color(0xFFC8E0F0));
      px.r(498 + i, 150 - i, 2, 2, const Color(0xFFC8E0F0));
    }

    // Flowers in the window box, behind its rim.
    const stem = Color(0xFF3F7A3E);
    for (final (x, h, col) in const [
      (392, 40, Color(0xFFF08AA0)),
      (420, 30, Color(0xFFF3C64A)),
      (452, 46, Color(0xFFF8EAD0)),
      (488, 34, Color(0xFFF08AA0)),
      (520, 42, Color(0xFFF3C64A)),
      (552, 28, Color(0xFFF8EAD0)),
      (580, 38, Color(0xFFF08AA0)),
    ]) {
      final top = boxY - h;
      px
        ..r(x, top, 2, h, stem)
        ..e(x - 3, top + h * .5, 4, 2, const Color(0xFF5A9A48))
        ..r(x - 4, top - 2, 10, 6, col)
        ..r(x - 2, top - 4, 6, 10, col)
        ..r(x, top, 2, 2, const Color(0xFFC8964F));
    }
    // The box.
    const wood = Color(0xFF9A6A43), woodD = Color(0xFF6E4A2E);
    px
      ..r(372, boxY - 2, 220, 4, soil)
      ..r(368, boxY, 228, 8, woodD)
      ..r(370, boxY + 2, 224, 4, const Color(0xFFB98A5E))
      ..r(374, boxY + 8, 216, 56, wood)
      ..r(374, boxY + 30, 216, 2, woodD)
      ..r(374, boxY + 62, 216, 4, woodD)
      ..r(374, boxY + 66, 216, 6, const Color(0x40000000));

    // The sill under the flowerpot.
    const stone = Color(0xFFB8B0A4), stoneD = Color(0xFF8A8276);
    px
      ..r(potAt, 288, width - potAt, 6, const Color(0xFFD8D0C2))
      ..r(potAt, 294, width - potAt, 12, stone)
      ..r(potAt, 306, width - potAt, 14, stoneD);

    // The plant in the pot, behind its rim: stems and a leaf for the eggs.
    const leaf = Color(0xFF5A9A48), leafL = Color(0xFF86BE5C);
    for (final (x, top, leaves) in const [
      (650, 150, [(-1, 166), (1, 186)]),
      (700, 118, [(-1, 130), (1, 150), (-1, 178)]),
      (980, 130, [(-1, 140), (1, 176)]),
    ]) {
      px.r(x, top, 2, rimY - top, stem);
      for (final (side, y) in leaves) {
        px
          ..e(x + side * 9, y, 9, 4, leaf)
          ..e(x + side * 8, y - 1, 5, 1.5, leafL);
      }
      px
        ..e(x, top - 4, 5, 6, leaf)
        ..e(x - 1, top - 6, 2, 3, leafL);
    }
    px
      ..r(896, 156, 2, rimY - 156, stem)
      ..e(930, 156, 40, 8, leaf)
      ..e(926, 153, 32, 3, leafL)
      ..r(894, 156, 72, 1, const Color(0xFF3F7A3E));

    // The pot: terracotta, its rim the ladybugs' path.
    const clay = Color(0xFFC96F45), clayD = Color(0xFF9A4E30);
    const clayL = Color(0xFFE39A6A);
    for (var y = rimY + 14; y < 288; y += 2) {
      final k = (y - rimY - 14) / (288 - rimY - 14);
      final inset = (k * 26).roundToDouble();
      final x0 = rimFrom + 14 + inset, x1 = rimTo - 14 - inset;
      px
        ..r(x0, y, x1 - x0, 2, clay)
        ..r(x0, y, 6, 2, clayL)
        ..r(x1 - 10, y, 10, 2, clayD);
    }
    px
      ..r(rimFrom, rimY, rimTo - rimFrom, 14, clay)
      ..r(rimFrom, rimY, rimTo - rimFrom, 2, clayL)
      ..r(rimFrom, rimY + 12, rimTo - rimFrom, 2, clayD)
      ..r(rimFrom + 4, rimY - 2, rimTo - rimFrom - 8, 2, soilD);
    return px.image();
  }
}
