import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../world/plants.dart';
import 'scene_light.dart';

/// Draws plants' shadows on the ground ([FootShadow]) into the art's
/// occlusion map's raw RGBA bytes ([occlusion], [width] wide), in place: each
/// pixel keeps the darker of its own contact shadow and the plants'. The map
/// holds steps over [SceneLight.shadeSteps], like `build_lighting.py`'s, and
/// has [density] pixels to an art pixel each way (the art's); the shadows'
/// feet are in art pixels.
void addFootShadows(
  Uint8List occlusion,
  int width,
  Iterable<(FootShadow, ui.Offset)> shadows, {
  double shadeSteps = 3,
  int density = 1,
}) {
  final d = density;
  final height = occlusion.length ~/ (4 * width);
  for (final (shadow, foot) in shadows) {
    final b = shadow.boundsAt(foot);
    final top = math.max(0, (b.top * d).floor()),
        bottom = math.min(height, (b.bottom * d).ceil());
    final left = math.max(0, (b.left * d).floor()),
        right = math.min(width, (b.right * d).ceil());
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final at = ui.Offset((x + 0.5) / d, (y + 0.5) / d);
        final steps = shadow.stepsAt(foot, at);
        if (steps <= 0) continue;
        final g = (steps / shadeSteps * 255).round().clamp(0, 255);
        final i = (y * width + x) * 4;
        if (g <= occlusion[i]) continue;
        occlusion[i] = occlusion[i + 1] = occlusion[i + 2] = g;
        occlusion[i + 3] = 255;
      }
    }
  }
}

/// The art's occlusion map with [shadows] drawn in ([addFootShadows]).
Future<ui.Image> withFootShadows(
  ui.Image occlusion,
  Iterable<(FootShadow, ui.Offset)> shadows, {
  int density = 1,
}) async {
  if (shadows.isEmpty) return occlusion;
  return footShadowsOver(
    await rgbaOf(occlusion),
    occlusion.width,
    shadows,
    density: density,
  );
}

/// [image]'s raw RGBA bytes.
Future<Uint8List> rgbaOf(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

/// A new image of an occlusion map's raw RGBA bytes ([base], [width] wide,
/// [density] to an art pixel, left as they are) with [shadows] drawn in
/// ([addFootShadows]): how the plants' shadows are redrawn on the ground
/// when one grows.
Future<ui.Image> footShadowsOver(
  Uint8List base,
  int width,
  Iterable<(FootShadow, ui.Offset)> shadows, {
  int density = 1,
}) {
  final bytes = Uint8List.fromList(base);
  addFootShadows(
    bytes,
    width,
    shadows,
    shadeSteps: SceneLight.sunset.shadeSteps,
    density: density,
  );
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    bytes,
    width,
    bytes.length ~/ (4 * width),
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}
