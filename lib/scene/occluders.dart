import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';

/// The pixels an [Occluder] cuts from the art: inside its outline and, for a
/// hill, only moss (so dirt and wall in a rough outline stay behind).
///
/// [left] and [top] are in art pixels; [width], [height] and [rgba] are the
/// art's own pixels, [density] to an art pixel each way.
class OccluderCut {
  const OccluderCut(
    this.left,
    this.top,
    this.width,
    this.height,
    this.rgba, {
    this.density = 1,
  });
  final int left;
  final int top;
  final int width;
  final int height;
  final Uint8List rgba;
  final int density;

  int get opaquePixels {
    var n = 0;
    for (var i = 3; i < rgba.length; i += 4) {
      if (rgba[i] != 0) n++;
    }
    return n;
  }

  static final _moss = {
    for (final c in Palette.ramps['moss']!) c.toARGB32() & 0xFFFFFF,
  };

  /// Cuts [occluder] from an art image's raw RGBA bytes ([artWidth] ×
  /// [artHeight] of its own pixels, [density] to an art pixel each way).
  factory OccluderCut.of(
    Occluder occluder,
    Uint8List artRgba,
    int artWidth,
    int artHeight, {
    bool mossOnly = true,
    int density = 1,
  }) {
    final d = density;
    final b = occluder.bounds;
    final left = b.left.floor().clamp(0, artWidth ~/ d);
    final top = b.top.floor().clamp(0, artHeight ~/ d);
    final right = b.right.ceil().clamp(0, artWidth ~/ d);
    final bottom = b.bottom.ceil().clamp(0, artHeight ~/ d);
    final w = (right - left) * d, h = (bottom - top) * d;
    final out = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final ax = left * d + x, ay = top * d + y;
        final at = ui.Offset((ax + 0.5) / d, (ay + 0.5) / d);
        if (!occluder.contains(at)) continue;
        final i = (ay * artWidth + ax) * 4;
        final rgb = (artRgba[i] << 16) | (artRgba[i + 1] << 8) | artRgba[i + 2];
        if (mossOnly && !_moss.contains(rgb)) continue;
        final o = (y * w + x) * 4;
        out[o] = artRgba[i];
        out[o + 1] = artRgba[i + 1];
        out[o + 2] = artRgba[i + 2];
        out[o + 3] = artRgba[i + 3];
      }
    }
    return OccluderCut(left, top, w, h, out, density: d);
  }

  Future<ui.Image> toImage() {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }
}

/// A hill front or rock in the depth-sorted band: its art pixels, drawn over
/// anything standing behind it.
///
/// [image] is its cut ([OccluderCut]), [density] of its pixels to an art
/// pixel each way, drawn at art size. With a [source] (the lit art, at the
/// same density), the cut is only a mask: the pixels are taken from
/// [source], so the hill is lit just like the art around it.
class OccluderSprite extends PositionComponent with DepthSorted {
  OccluderSprite(
    this.occluder,
    this.image, {
    required Vector2 position,
    this.source,
    this.density = 1,
  }) : super(position: position) {
    updateDepth();
  }

  final Occluder occluder;
  final ui.Image image;
  final ui.Image Function()? source;
  final int density;

  /// The whole of [image], in its own pixels.
  ui.Rect get imageRect =>
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  /// Where it's drawn in the jar, in art pixels.
  ui.Rect get bounds => ui.Rect.fromLTWH(
    position.x,
    position.y,
    image.width / density,
    image.height / density,
  );

  static final _paint = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;
  static final _cutFrom = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false
    ..blendMode = ui.BlendMode.srcIn;

  @override
  double get footY => occluder.baseY;

  @override
  void render(ui.Canvas canvas) {
    final from = source?.call();
    final local = ui.Offset.zero & bounds.size;
    if (from == null) {
      canvas.drawImageRect(image, imageRect, local, _paint);
      return;
    }
    final whole = ui.Rect.fromLTWH(
      -position.x,
      -position.y,
      from.width / density,
      from.height / density,
    );
    canvas
      ..saveLayer(local, ui.Paint())
      ..drawImageRect(image, imageRect, local, _paint)
      ..drawImageRect(
        from,
        ui.Rect.fromLTWH(0, 0, from.width.toDouble(), from.height.toDouble()),
        whole,
        _cutFrom,
      )
      ..restore();
  }
}
