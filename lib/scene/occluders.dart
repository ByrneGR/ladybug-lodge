import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/terrarium_map.dart';
import 'depth.dart';

/// The pixels an [Occluder] cuts from the art: inside its outline and, for a
/// hill, only moss (so dirt and wall in a rough outline stay behind).
class OccluderCut {
  const OccluderCut(this.left, this.top, this.width, this.height, this.rgba);
  final int left;
  final int top;
  final int width;
  final int height;
  final Uint8List rgba;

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

  /// Cuts [occluder] from an art image's raw RGBA bytes.
  factory OccluderCut.of(
    Occluder occluder,
    Uint8List artRgba,
    int artWidth,
    int artHeight, {
    bool mossOnly = true,
  }) {
    final b = occluder.bounds;
    final left = b.left.floor().clamp(0, artWidth);
    final top = b.top.floor().clamp(0, artHeight);
    final right = b.right.ceil().clamp(0, artWidth);
    final bottom = b.bottom.ceil().clamp(0, artHeight);
    final w = right - left, h = bottom - top;
    final out = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final ax = left + x, ay = top + y;
        if (!occluder.contains(ui.Offset(ax + 0.5, ay + 0.5))) continue;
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
    return OccluderCut(left, top, w, h, out);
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
/// [image] is its cut ([OccluderCut]). With a [source] (the lit art), the
/// cut is only a mask: the pixels are taken from [source], so the hill is lit
/// just like the art around it.
class OccluderSprite extends PositionComponent with DepthSorted {
  OccluderSprite(
    this.occluder,
    this.image, {
    required Vector2 position,
    this.source,
  }) : super(position: position) {
    updateDepth();
  }

  final Occluder occluder;
  final ui.Image image;
  final ui.Image Function()? source;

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
    if (from == null) {
      canvas.drawImage(image, ui.Offset.zero, _paint);
      return;
    }
    final bounds = ui.Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas
      ..saveLayer(bounds, ui.Paint())
      ..drawImage(image, ui.Offset.zero, _paint)
      ..drawImage(from, ui.Offset(-position.x, -position.y), _cutFrom)
      ..restore();
  }
}
