import 'dart:ui' as ui;

import 'package:little_critters/scene/misting.dart';
import 'package:little_critters/scene/plant_sprite.dart';
import 'package:little_critters/scene/terrarium_game.dart';

/// Where a finger is for the mist to settle at [art], on screen.
ui.Offset fingerFor(TerrariumGame game, ui.Offset art) =>
    game.fit!.artOrigin + (art - Mister.target) * game.fit!.zoom;

/// One press of the mister (already out) passing over every mist zone of
/// each of [plants] in turn, resting [hold] seconds on each.
void sprayZones(
  TerrariumGame game,
  List<PlantSprite> plants, {
  double hold = 1 / 6,
  bool lift = true,
}) {
  var started = false;
  for (final s in plants) {
    for (var i = 0; i < game.mistZones(s.type).length; i++) {
      final at = fingerFor(game, game.mistZoneAt(s, i));
      if (started) {
        game.mistMove(at);
      } else {
        game.mistStart(at);
        started = true;
      }
      for (var t = 0.0; t < hold; t += 1 / 60) {
        game.update(1 / 60);
      }
    }
  }
  if (lift) game.mistEnd();
}
