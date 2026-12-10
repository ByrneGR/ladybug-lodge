import 'dart:ui';

import '../art/palette.dart';
import 'glow_and_grade.dart';
import 'scene_light.dart';

/// Everything the light layers read: how warm, how strong, which way.
///
/// The layers never hard-code colors or strengths; they read the game's
/// [Lighting] ([day], the painting's bright midday: the lodge's one time of
/// day).
class Lighting {
  const Lighting({
    required this.glow,
    required this.glowStrength,
    required this.beam,
    required this.beamStrength,
    required this.dust,
    required this.dustStrength,
    required this.shade,
    required this.shadeStrength,
    required this.bird,
    required this.scene,
    required this.grade,
    required this.bloom,
  });

  /// The warm wash from the upper left.
  final Color glow;
  final double glowStrength;

  /// The light beams through the window.
  final Color beam;
  final double beamStrength;

  /// Dust motes, brightest where they cross a beam.
  final Color dust;
  final double dustStrength;

  /// The shadow toward the room's edges.
  final Color shade;
  final double shadeStrength;

  /// The far birds' silhouette, seen through the window: a palette color.
  final Color bird;

  /// The lights the shader shines on the art, plants and critters through
  /// their normal maps.
  final SceneLight scene;

  /// The whole frame's color grade.
  final Grade grade;

  /// The glow that spills past bright things.
  final Bloom bloom;

  /// The painting's midday: a soft warm-white wash, pale beams through the
  /// window, light shade.
  static const day = Lighting(
    glow: Palette.cream3,
    glowStrength: 0.06,
    beam: Color(0xFFFFF1D2),
    beamStrength: 0.34,
    dust: Color(0xFFFFF6E2),
    dustStrength: 0.9,
    shade: Color(0xFF2A1E14),
    shadeStrength: 0.22,
    // Dark against the bright blue sky.
    bird: Palette.dusk0,
    scene: SceneLight.day,
    grade: Grade.day,
    bloom: Bloom.day,
  );
}
