import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/cache.dart';

import '../world/terrain.dart';
import 'foot_shadows.dart';
import 'palette_index.dart';

/// The jar's ground with the Terrain tool's patches laid over the moss
/// (`docs/terrain-plan.md`): the art's palette indices, normals and
/// contact shadows as painted, and each terrain's
/// (`art/pipeline/build_terrain.py`), laid by patch ([layTerrain]). The
/// game relights the art from what it gives ([index], [normal],
/// [occlusion]) when a patch changes, never per frame.
class TerrainGround {
  TerrainGround._({
    required this.patches,
    required this.round,
    required this.width,
    required this._index,
    required this._normal,
    required this._occlusion,
    required this._indices,
    required this._normals,
    required this._occlusions,
  });

  /// The patch map ([TerrainPatches]).
  static const patchFile = 'terrain/patches.png';

  /// Reads the patch map and each terrain of [round] but the base from
  /// [images], over the art's own [index] (its palette indices), [normal]
  /// and [occlusion] (raw RGBA bytes, [width] wide). Throws if an image is
  /// missing or the wrong size.
  static Future<TerrainGround> load(
    Images images,
    List<TerrainKind> round, {
    required int width,
    required Uint8List index,
    required Uint8List normal,
    required Uint8List occlusion,
  }) async {
    final patchMap = await images.load(patchFile);
    final height = index.length ~/ (4 * width);
    void sized(ui.Image i, String name) {
      if (i.width != width || i.height != height) {
        throw StateError('$name must be the art\'s size');
      }
    }

    sized(patchMap, patchFile);
    Future<Uint8List?> layer(TerrainKind t, String file) async {
      if (t.base) return null;
      final image = await images.load(file);
      sized(image, file);
      return rgbaOf(image);
    }

    final indices = <Uint8List?>[], normals = <Uint8List?>[];
    final occlusions = <Uint8List?>[];
    for (final t in round) {
      final color = await layer(t, t.file);
      indices.add(color == null ? null : PaletteIndex.indices(color));
      normals.add(await layer(t, t.normalFile));
      occlusions.add(await layer(t, t.occlusionFile));
    }
    return TerrainGround._(
      patches: TerrainPatches(await rgbaOf(patchMap), width),
      round: round,
      width: width,
      index: index,
      normal: normal,
      occlusion: occlusion,
      indices: indices,
      normals: normals,
      occlusions: occlusions,
    );
  }

  final TerrainPatches patches;

  /// The terrains, in the tool's round (the base first).
  final List<TerrainKind> round;
  final int width;
  int get height => _index.length ~/ (4 * width);

  final Uint8List _index, _normal, _occlusion;
  final List<Uint8List?> _indices, _normals, _occlusions;

  /// The ground's palette indices with each patch's terrain laid on:
  /// [terrainOf] says, by plot and pixel, which of [round] it shows (null
  /// or the base: the moss).
  Uint8List index(int? Function(int plot, int pixel) terrainOf) =>
      layTerrain(_index, patches, terrainOf, _indices);

  /// Its normals, the same way.
  Uint8List normal(int? Function(int plot, int pixel) terrainOf) =>
      layTerrain(_normal, patches, terrainOf, _normals);

  /// Its contact shadows, the same way: where a terrain lays its own, the
  /// darker of the art's and its own.
  Uint8List occlusion(int? Function(int plot, int pixel) terrainOf) =>
      layTerrain(_occlusion, patches, terrainOf, _occlusions, combine: true);

  /// An image of raw RGBA [bytes] the art's size.
  Future<ui.Image> imageOf(Uint8List bytes) =>
      PaletteIndex.fromPixels(bytes, width, height);
}
