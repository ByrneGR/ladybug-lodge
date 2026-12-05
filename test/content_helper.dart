import 'dart:io';

import 'package:little_critters/content/content.dart';

/// The app's content, read from `assets/content/` on disk (tests run from
/// the project's root), so tests can use it without loading the bundle.
final testContent = ContentRegistry.fromFiles({
  for (final f in Directory(
    ContentRegistry.root,
  ).listSync(recursive: true).whereType<File>())
    if (f.path.endsWith('.json')) f.path: f.readAsStringSync(),
});
