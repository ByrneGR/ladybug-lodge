import 'dart:typed_data';

import '../content/content.dart';

/// A kind of ground the Terrain tool lays over a patch of moss
/// (`docs/terrain-plan.md`): moss (the art's own, [base]), sand or
/// pebbles. Read from its manifest in `assets/content/terrains/`: its
/// [name], what the toast says as a patch turns to it, and its [order] in
/// the tool's round. Its art (`<id>.png` with its normal and occlusion
/// maps, in `assets/images/terrain/`) is drawn over the whole moss by
/// `art/pipeline/build_terrain.py`; the base has none.
class TerrainKind {
  const TerrainKind({
    required this.id,
    required this.name,
    required this.order,
    this.base = false,
  });

  factory TerrainKind.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    return TerrainKind(
      id: json.string('id'),
      name: json.string('name'),
      order: json.number('order').round(),
      base: map['base'] == true,
    );
  }

  final String id;
  final String name;

  /// Where it comes in the tool's round, first to last.
  final int order;

  /// The art's own ground (the moss): no art of its own, and a patch of it
  /// isn't saved.
  final bool base;

  /// Its images, under `assets/images/` (as `images.load` takes them).
  String get file => 'terrain/$id.png';
  String get normalFile => 'terrain/${id}_normal.png';
  String get occlusionFile => 'terrain/${id}_occlusion.png';
}

/// What a tap with the Terrain tool did (`TerrariumGame.terrainTap`): the
/// patch on [plot] turned to [kind], or, on a closed terrace, [why] not.
class TerrainTap {
  const TerrainTap({this.kind, this.plot, this.why});
  final TerrainKind? kind;
  final String? plot;
  final String? why;
}

/// The terrains in the tool's round, first to last, the base first.
List<TerrainKind> terrainRound(Iterable<TerrainKind> kinds) =>
    kinds.toList()..sort((a, b) {
      if (a.base != b.base) return a.base ? -1 : 1;
      return a.order.compareTo(b.order);
    });

/// The terrain after [id] in [round], back to the first after the last (an
/// id it doesn't know is the base, so its next is the second).
TerrainKind nextTerrain(List<TerrainKind> round, String id) {
  final i = round.indexWhere((t) => t.id == id);
  return round[(i < 0 ? 1 : i + 1) % round.length];
}

/// How the moss is split into patches, one a plot
/// (`assets/images/terrain/patches.png`, `build_terrain.py`): each moss
/// pixel's plot, the next nearest plot on its terrace, and whether it
/// takes that one's ground instead (the border's dither). Plots are by
/// their place in the map's list.
class TerrainPatches {
  TerrainPatches(this.rgba, this.width);

  /// The patch map's raw RGBA bytes.
  final Uint8List rgba;
  final int width;

  int get height => rgba.length ~/ (4 * width);

  /// The plot whose patch the pixel at ([x], [y]) is in, or null off the
  /// moss.
  int? plotAt(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final r = rgba[(y * width + x) * 4];
    return r == 0 ? null : r - 1;
  }

  /// The plot whose ground the pixel at [i] (its place in the image)
  /// shows: its own, or across the border's dither, its neighbor's. Null
  /// off the moss.
  int? groundAt(int i) {
    final r = rgba[i * 4];
    if (r == 0) return null;
    if (rgba[i * 4 + 2] > 127) {
      final g = rgba[i * 4 + 1];
      if (g != 0) return g - 1;
    }
    return r - 1;
  }

  /// Every moss pixel of [plot]'s patch (its own, not its dither), as
  /// places in the image.
  Iterable<int> pixelsOf(int plot) sync* {
    final r = plot + 1;
    for (var i = 0; i < rgba.length ~/ 4; i++) {
      if (rgba[i * 4] == r) yield i;
    }
  }
}

/// The jar's ground with each patch's terrain laid over the moss's: [base]
/// (the art's raw RGBA bytes) with, where [patches] says a pixel shows a
/// plot whose terrain ([terrainOf], by plot and pixel: a patch mid-change
/// shows some pixels of each) has [layers], that layer's pixel instead. Each of [base] and a layer is the same size. Only opaque
/// layer pixels are laid, so a layer leaves alone what it doesn't cover.
/// [combine], if given, mixes the base's pixel with the layer's (the
/// occlusion: the darker shadow of the two).
Uint8List layTerrain(
  Uint8List base,
  TerrainPatches patches,
  int? Function(int plot, int pixel) terrainOf,
  List<Uint8List?> layers, {
  bool combine = false,
}) {
  final out = Uint8List.fromList(base);
  final pixels = base.length ~/ 4;
  for (var i = 0; i < pixels; i++) {
    final plot = patches.groundAt(i);
    if (plot == null) continue;
    final t = terrainOf(plot, i);
    if (t == null) continue;
    final layer = layers[t];
    if (layer == null) continue;
    final at = i * 4;
    if (layer[at + 3] < 128) continue;
    if (combine) {
      if (layer[at] > out[at]) {
        out[at] = out[at + 1] = out[at + 2] = layer[at];
      }
    } else {
      out[at] = layer[at];
      out[at + 1] = layer[at + 1];
      out[at + 2] = layer[at + 2];
      out[at + 3] = layer[at + 3];
    }
  }
  return out;
}
