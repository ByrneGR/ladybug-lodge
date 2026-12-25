import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'art/terrarium_art.dart';
import 'scene/layers/sea.dart';
import 'scene/lighting.dart';

/// What moves in the view behind a bug up close ([PortraitView]): the
/// window's clouds and the masks that keep them on the sky and the sea's
/// motion on the sea, the same pictures the jar's own window uses.
class ViewArt {
  ViewArt({
    required this.clouds,
    required this.sky,
    required this.sea,
    required this.water,
    required this.foamy,
  });

  /// The midday's clouds, and the sky and sea as masks (the art's size).
  final ui.Image clouds, sky, sea;

  /// The open water a glint may twinkle on (coarse pixels), and the shore
  /// a wave's foam may reach (fine ones).
  final List<SeaCell> water, foamy;

  /// The lighthouse's lamp, for its flash by day.
  final lamp = LighthouseLamp();

  /// Reads it all from the game's assets; nothing if any won't load.
  static Future<ViewArt?> load() async {
    final loaded = <ui.Image>[];
    try {
      for (final file in const [
        TerrariumArt.cloudsFile,
        TerrariumArt.skyFile,
        TerrariumArt.seaFile,
      ]) {
        final data = await rootBundle.load('assets/images/$file');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        loaded.add((await codec.getNextFrame()).image);
        codec.dispose();
      }
      final sea = loaded[2];
      final bytes = (await sea.toByteData())!.buffer.asUint8List();
      return ViewArt(
        clouds: loaded[0],
        sky: loaded[1],
        sea: sea,
        water: [
          for (final c in seaCellsOf(bytes, sea.width))
            if (c.shore >= TerrariumArt.sea.glintFrom) c,
        ],
        foamy: SeaLayer.foamyOf(seaCellsOf(bytes, sea.width, c: 1)),
      );
    } on Object {
      for (final image in loaded) {
        image.dispose();
      }
      return null;
    }
  }

  void dispose() {
    clouds.dispose();
    sky.dispose();
    sea.dispose();
  }

  Rect? _seen;
  List<SeaCell> _waterSeen = const [], _foamySeen = const [];

  /// [water] and [foamy] within [seen], so nothing twinkles out of sight.
  (List<SeaCell>, List<SeaCell>) within(Rect seen) {
    if (seen != _seen) {
      _seen = seen;
      _waterSeen = [
        for (final c in water)
          if (seen.contains(c.at)) c,
      ];
      _foamySeen = [
        for (final c in foamy)
          if (seen.contains(c.at)) c,
      ];
    }
    return (_waterSeen, _foamySeen);
  }
}

/// The view behind a bug up close, moving as the jar's window does: the
/// clouds drift, waves lap foam round the lighthouse's rocks, the sun
/// glints on the water, the lamp flashes as it turns and a far sailboat
/// crosses the horizon. Drawn over the card's painted view, in the art's
/// pixels, [origin] at the corner and each [pixel] logical pixels; the
/// clouds and the boat aside, all of it lands on whole art pixels.
///
/// It's all worked out from [seconds] alone, so it needs no state: the
/// card starts its clock anywhere, and each opening finds the clouds and
/// the boat somewhere new. [still] (Reduce Motion), the clouds hold where
/// they were painted and nothing else shows.
class PortraitView extends CustomPainter {
  PortraitView({
    required this.art,
    required this.seconds,
    required this.origin,
    required this.pixel,
    required this.ratio,
    required this.rows,
    this.still = false,
    super.repaint,
  });

  final ViewArt art;

  /// How long the view has been moving. A listenable's is read as it
  /// paints ([repaint]), so the card needn't rebuild each frame.
  final double Function() seconds;

  /// The art's pixel at the corner.
  final Offset origin;

  /// Logical pixels per art pixel, and physical ones per logical.
  final double pixel, ratio;

  /// How many of the art's rows show above the moss.
  final double rows;

  /// Reduce Motion: only the clouds, where they were painted.
  final bool still;

  /// How many glints may twinkle at once, each on its own beat.
  static const glintSlots = 3;

  /// Seconds between one boat setting off and the next.
  static const boatEvery = 75.0;

  /// Art pixels a second.
  static const boatSpeed = 2.0;

  /// How far the clouds have drifted right [s] seconds in, in art pixels,
  /// to the nearest of the [scale] physical pixels in each: round and
  /// round their strip of sky.
  static double cloudShift(double s, double scale) {
    final band = TerrariumArt.cloudBands.first;
    final period = math.max(1, (band.period * scale).round());
    return ((s * band.speed * scale).round() % period) / scale;
  }

  static int _hash(int a, int b, int c) {
    var h = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791);
    h = (h ^ (h >> 13)) * 0x5bd1e995;
    return (h ^ (h >> 15)) & 0xffff;
  }

  /// The glints twinkling [s] seconds in, on [water]: each of
  /// [glintSlots] beats picks a new place every time round, as brief and
  /// as often a sparkle as the window's own.
  static List<SeaGlint> glintsAt(double s, List<SeaCell> water) {
    if (water.isEmpty) return const [];
    final sea = TerrariumArt.sea;
    return [
      for (var i = 0; i < glintSlots; i++)
        ?_glint(s + i * 0.47, i, 1.1 + 0.37 * i, water, sea),
    ];
  }

  static SeaGlint? _glint(
    double s,
    int slot,
    double every,
    List<SeaCell> water,
    SeaSky sea,
  ) {
    final beat = (s / every).floor();
    final (lo, hi) = sea.glintLife;
    final life = lo + _hash(slot, beat, 1) / 0xffff * (hi - lo);
    final into = s - beat * every;
    if (into >= life) return null;
    return SeaGlint(
      at: water[_hash(slot, beat, 2) % water.length].at,
      life: life,
      sparkle: _hash(slot, beat, 3) / 0xffff < sea.sparkleShare,
    )..time = into;
  }

  /// The boat out [s] seconds in, if one is: each sets off rightward from
  /// behind the headland, one every [boatEvery].
  static Sailboat? boatAt(double s) {
    final into = s % boatEvery;
    final boat = Sailboat(rightward: true, speed: boatSpeed)
      ..time = into
      ..sailed = into * boatSpeed;
    return boat.done ? null : boat;
  }

  static final _crisp = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;

  static final _mask = Paint()
    ..blendMode = BlendMode.dstIn
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;

  @override
  void paint(Canvas canvas, Size size) {
    final s = seconds();
    final seen = Rect.fromLTWH(origin.dx, origin.dy, size.width / pixel, rows);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(pixel);
    canvas.translate(-origin.dx, -origin.dy);

    // The clouds, drifted along their strip, on the sky only.
    final band = TerrariumArt.cloudBands.first;
    final strip = band.bounds;
    final sky = strip.intersect(seen);
    if (!sky.isEmpty) {
      final shift = still ? 0.0 : cloudShift(s, pixel * ratio);
      canvas.saveLayer(sky, Paint());
      canvas.clipRect(sky, doAntiAlias: false);
      for (final wrap in const [-1, 0]) {
        final at = strip.shift(Offset(shift + wrap * band.period, 0));
        if (at.overlaps(sky)) {
          canvas.drawImageRect(art.clouds, strip, at, _crisp);
        }
      }
      canvas.drawImageRect(art.sky, sky, sky, _mask);
      canvas.restore();
    }

    if (still) {
      canvas.restore();
      return;
    }
    final (water, foamy) = art.within(seen);
    SeaLayer.draw(
      canvas,
      colors: SeaColors.day,
      sea: art.sea,
      sky: art.sky,
      lap: ShoreLap.at(s),
      foamy: foamy,
      glints: glintsAt(s, water),
      boat: boatAt(s),
    );
    art.lamp
      ..time = s
      ..drawFlash(canvas, SeaColors.day);
    canvas.restore();
  }

  @override
  bool shouldRepaint(PortraitView old) =>
      old.art != art ||
      old.origin != origin ||
      old.pixel != pixel ||
      old.ratio != ratio ||
      old.rows != rows ||
      old.still != still;
}
