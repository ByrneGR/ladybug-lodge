import 'dart:convert';
import 'dart:io';

import 'package:little_critters/content/content.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/world/garden.dart';
import 'package:little_critters/world/nursery.dart';
import 'package:little_critters/world/plants.dart';
import 'package:little_critters/world/shelf.dart';

/// The app's content, read from `assets/content/` on disk (tests run from
/// the project's root), so tests can use it without loading the bundle.
/// Shelved plants (the mushroom) are in it, so their code stays tested.
final testContent = ContentRegistry.fromFiles(shelved: true, {
  for (final f in Directory(
    ContentRegistry.root,
  ).listSync(recursive: true).whereType<File>())
    if (f.path.endsWith('.json')) f.path: f.readAsStringSync(),
});

/// A mushroom just come up where a first jar plants its first plant, that
/// never grows: for tests of the mushroom's young look (it's shelved, so a
/// first jar grows a fern now).
const youngMushroom = [Plant('mushroom', plot: Garden.startingPlot)];

/// A grown mushroom where a first jar plants its own, that never grows (no
/// planting time): for tests of the grown plant's look.
const grownMushroom = [Plant('mushroom', plot: Garden.startingPlot, stage: 3)];

/// [testContent] with the ladybug in two stages and no egg: a young one
/// that grows up after a day of being fed, in three sips (it doesn't
/// fly), then the grown one, both drawn as the grown ladybug. The ladybug
/// is an egg and then grown for now; tests of growing up use this.
final growingContent = ContentRegistry.fromFiles(shelved: true, {
  for (final f in Directory(
    ContentRegistry.root,
  ).listSync(recursive: true).whereType<File>())
    if (f.path.endsWith('.json'))
      f.path: f.path.endsWith('critters/ladybug.json')
          ? _twoStages(f.readAsStringSync())
          : f.readAsStringSync(),
});

String _twoStages(String manifest) {
  final json = jsonDecode(manifest) as Map<String, Object?>;
  final grown = (json['stages']! as List).last as Map<String, Object?>;
  json['stages'] = [
    // Three sips of 8 hours each.
    {
      ...grown,
      'name': 'young',
      'flight': 'none',
      'growHours': 24,
      'sips': 3,
      // It can't fly up to a ball.
      'ball': [
        for (final m in grown['ball'] as List? ?? const [])
          if ((m as Map)['lift'] == null) m,
      ],
    },
    grown,
  ];
  return jsonEncode(json);
}

/// Steps [game] on until every plant is drawn as grown as it is
/// ([TerrariumGame.revealing]: a watering's growth, or what it grew while
/// the jar was closed, glides on over a few seconds), then waits for the
/// ground's shadows.
Future<void> settleGrowth(TerrariumGame game) async {
  for (var i = 0; i < 200 && game.revealing; i++) {
    game.update(0.25);
  }
  await game.growing;
}

/// A fern just planted on the middle plot, as a first jar used to start
/// with (a first jar is bare now: `Garden.starting`).
const starterFern = Plant('fern', plot: Garden.startingPlot);

/// For a file whose tests cover nectar, misting or hand-feeding, shelved
/// in the game ([Shelf.nectar]): brings them back, so their code stays
/// tested.
void unshelveNectar() => Shelf.nectar = false;

/// [n] with every egg's letter read ([Nursling.letterRead]), so its eggs
/// take warming at once: for tests of warming, not of the letter.
Nursery lettersRead(Nursery n) =>
    Nursery([for (final c in n.critters) c.letterRead()]);
