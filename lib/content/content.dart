import 'dart:convert';

import 'package:flutter/services.dart';

import '../world/cds.dart';
import '../world/critters.dart';
import '../world/debris.dart';
import '../world/plants.dart';
import '../world/terrain.dart';
import '../world/things.dart';

/// Every kind of plant, soil patch, critter and debris, read from the manifests
/// under `assets/content/` (one JSON file each). The art pipeline reads
/// the same files (`art/pipeline/content.py`), so a manifest is the one
/// place a kind's size, foot and frames are written down.
class ContentRegistry {
  ContentRegistry({
    required List<SoilPatch> patches,
    required List<PlantType> plants,
    required List<CritterType> critters,
    List<DebrisKind> debris = const [],
    List<ThingKind> things = const [],
    List<VisitorKind> visitors = const [],
    List<CdKind> cds = const [],
    List<TerrainKind> terrains = const [],
  }) : _terrains = {for (final t in terrains) t.id: t},
       _cds = {for (final c in cds) c.id: c},
       _visitors = {for (final v in visitors) v.id: v},
       _debris = {for (final d in debris) d.id: d},
       _things = {for (final t in things) t.id: t},
       _patches = {for (final p in patches) p.id: p},
       _plants = {for (final p in plants) p.id: p},
       _critters = {for (final c in critters) c.id: c} {
    _unique('soil patch', patches.map((p) => p.id), _patches.length);
    _unique('plant', plants.map((p) => p.id), _plants.length);
    _unique('critter', critters.map((c) => c.id), _critters.length);
    _unique('debris kind', debris.map((d) => d.id), _debris.length);
    _unique('thing', things.map((t) => t.id), _things.length);
    _unique('visitor', visitors.map((v) => v.id), _visitors.length);
    _unique('CD', cds.map((c) => c.id), _cds.length);
    _unique('terrain', terrains.map((t) => t.id), _terrains.length);
    if (terrains.isNotEmpty && terrains.where((t) => t.base).length != 1) {
      throw const FormatException('the terrains need one base (the moss)');
    }
    for (final t in things) {
      if (_plants.containsKey(t.id)) {
        throw FormatException('a thing and a plant share an id: ${t.id}');
      }
    }
  }

  /// Where the manifests are, by kind.
  static const root = 'assets/content';
  static const patchDir = '$root/soil_patches/';
  static const plantDir = '$root/plants/';
  static const critterDir = '$root/critters/';
  static const debrisDir = '$root/debris/';
  static const thingDir = '$root/things/';
  static const visitorDir = '$root/visitors/';
  static const cdDir = '$root/cds/';
  static const terrainDir = '$root/terrains/';

  /// The registry from manifests by path (`assets/content/<kind>/<id>.json`)
  /// and their text. Throws a [FormatException] naming the file if one is
  /// wrong. A plant whose manifest says `"shelved": true` (kept for later,
  /// like the mushroom) is left out unless [shelved] asks for it (tests).
  factory ContentRegistry.fromFiles(
    Map<String, String> files, {
    bool shelved = false,
  }) {
    final paths = files.keys.toList()..sort();
    Map<String, Object?> read(String path) {
      final json = jsonDecode(files[path]!);
      if (json is! Map<String, Object?>) {
        throw FormatException('$path: not a JSON object');
      }
      return json;
    }

    T parse<T>(String path, T Function(Map<String, Object?>) of) {
      try {
        return of(read(path));
      } on FormatException catch (e) {
        throw FormatException('$path: ${e.message}');
      } on TypeError catch (e) {
        throw FormatException('$path: $e');
      }
    }

    final patches = [
      for (final p in paths.where((p) => p.startsWith(patchDir)))
        parse(p, SoilPatch.fromJson),
    ];
    final byId = {for (final p in patches) p.id: p};
    return ContentRegistry(
      patches: patches,
      plants: [
        for (final p in paths.where((p) => p.startsWith(plantDir)))
          if (shelved || read(p)['shelved'] != true)
            parse(p, (json) => PlantType.fromJson(json, byId)),
      ],
      critters: [
        for (final p in paths.where((p) => p.startsWith(critterDir)))
          parse(p, CritterType.fromJson),
      ],
      debris: [
        for (final p in paths.where((p) => p.startsWith(debrisDir)))
          parse(p, DebrisKind.fromJson),
      ],
      things: [
        for (final p in paths.where((p) => p.startsWith(thingDir)))
          parse(p, ThingKind.fromJson),
      ],
      visitors: [
        for (final p in paths.where((p) => p.startsWith(visitorDir)))
          parse(p, VisitorKind.fromJson),
      ],
      cds: [
        for (final p in paths.where((p) => p.startsWith(cdDir)))
          parse(p, CdKind.fromJson),
      ],
      terrains: [
        for (final p in paths.where((p) => p.startsWith(terrainDir)))
          parse(p, TerrainKind.fromJson),
      ],
    );
  }

  /// Reads every manifest under [root] from [bundle], leaving out shelved
  /// plants unless [shelved].
  static Future<ContentRegistry> load(
    AssetBundle bundle, {
    bool shelved = false,
  }) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    final paths = manifest.listAssets().where(
      (p) => p.startsWith('$root/') && p.endsWith('.json'),
    );
    return ContentRegistry.fromFiles({
      for (final p in paths) p: await bundle.loadString(p, cache: false),
    }, shelved: shelved);
  }

  final Map<String, SoilPatch> _patches;
  final Map<String, PlantType> _plants;
  final Map<String, CritterType> _critters;
  final Map<String, DebrisKind> _debris;
  final Map<String, ThingKind> _things;
  final Map<String, VisitorKind> _visitors;
  final Map<String, CdKind> _cds;
  final Map<String, TerrainKind> _terrains;

  /// Every kind of ground the Terrain tool lays, in its round: the moss
  /// first ([terrainRound]).
  late final List<TerrainKind> terrains = terrainRound(_terrains.values);

  /// The terrain called [id], or null if there's none.
  TerrainKind? terrain(String id) => _terrains[id];

  /// Every CD for the boombox, by file name.
  Iterable<CdKind> get cds => _cds.values;

  /// The CD called [id], or null if there's none.
  CdKind? cd(String id) => _cds[id];

  Iterable<SoilPatch> get patches => _patches.values;
  Iterable<PlantType> get plants => _plants.values;
  Iterable<CritterType> get critters => _critters.values;
  Iterable<DebrisKind> get debris => _debris.values;
  Iterable<ThingKind> get things => _things.values;

  Iterable<VisitorKind> get visitors => _visitors.values;

  /// The visitor called [id], or null if there's none.
  VisitorKind? visitor(String id) => _visitors[id];

  /// The kind of thing called [id], or null if there's none.
  ThingKind? thing(String id) => _things[id];

  /// The kind of debris called [id], or null if there's none.
  DebrisKind? debrisKind(String id) => _debris[id];

  PlantType plant(String id) =>
      _plants[id] ?? (throw ArgumentError.value(id, 'id', 'no such plant'));

  CritterType critter(String id) =>
      _critters[id] ?? (throw ArgumentError.value(id, 'id', 'no such critter'));

  SoilPatch patch(String id) =>
      _patches[id] ??
      (throw ArgumentError.value(id, 'id', 'no such soil patch'));

  static void _unique(String kind, Iterable<String> ids, int distinct) {
    if (ids.length != distinct) {
      throw FormatException('two ${kind}s share an id: ${ids.toList()}');
    }
  }
}

/// Reading manifests' values.
extension type const Json(Map<String, Object?> map) {
  Object? operator [](String key) => map[key];

  String string(String key) => map[key] as String? ?? _missing(key);

  double number(String key, [double? fallback]) =>
      (map[key] as num?)?.toDouble() ?? fallback ?? _missing(key);

  /// `[x, y]`.
  Offset offset(String key, [Offset? fallback]) {
    final v = map[key] as List?;
    if (v == null) return fallback ?? _missing(key);
    return Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }

  /// `[width, height]`.
  Size size(String key) {
    final o = offset(key);
    return Size(o.dx, o.dy);
  }

  Json object(String key) =>
      Json(map[key] as Map<String, Object?>? ?? _missing(key));

  List<Object?> list(String key) => map[key] as List? ?? _missing(key);

  static Never _missing(String key) => throw FormatException('no "$key"');
}
