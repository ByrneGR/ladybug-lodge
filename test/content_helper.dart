import 'dart:io';

import 'package:little_critters/content/content.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/plants.dart';

/// The app's content, read from `assets/content/` on disk (tests run from
/// the project's root), so tests can use it without loading the bundle.
final testContent = ContentRegistry.fromFiles({
  for (final f in Directory(
    ContentRegistry.root,
  ).listSync(recursive: true).whereType<File>())
    if (f.path.endsWith('.json')) f.path: f.readAsStringSync(),
});

/// A grown mushroom where a first jar plants its own, that never grows (no
/// planting time): for tests of the grown plant's look.
const grownMushroom = [Plant('mushroom', plot: Garden.startingPlot, stage: 3)];
