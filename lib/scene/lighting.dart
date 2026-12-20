import 'dart:ui';

import '../art/palette.dart';
import 'glow_and_grade.dart';
import 'scene_light.dart';

/// Everything the light layers read: how warm, how strong, which way.
///
/// The layers never hard-code colors or strengths; they read the game's
/// [Lighting] ([day], the painting's bright midday, the room's one light;
/// each day through the window has it with its own view's colors,
/// `WindowDays`).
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
    required this.sea,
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

  /// The colors of what moves on the sea and the lighthouse's flash.
  final SeaColors sea;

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
    sea: SeaColors.day,
    scene: SceneLight.day,
    grade: Grade.day,
    bloom: Bloom.day,
  );

  /// This light with another day through the window: the far birds' and
  /// the sea's colors its own (`WindowDays`).
  Lighting withView({required Color bird, required SeaColors sea}) => Lighting(
    glow: glow,
    glowStrength: glowStrength,
    beam: beam,
    beamStrength: beamStrength,
    dust: dust,
    dustStrength: dustStrength,
    shade: shade,
    shadeStrength: shadeStrength,
    bird: bird,
    sea: sea,
    scene: scene,
    grade: grade,
    bloom: bloom,
  );
}

/// What moves in the window's view, in palette colors (the view is unlit,
/// so these are drawn as they are, like the birds).
class SeaColors {
  const SeaColors({
    required this.foam,
    required this.foamEdge,
    required this.glint,
    required this.glintDim,
    required this.glintPeak,
    required this.sail,
    required this.sailShade,
    required this.hull,
    required this.lamp,
    required this.lampRay,
    this.beam = Palette.cream3,
    this.beamDim = Palette.cream1,
    this.beamFaint = Palette.room98,
    this.beamSea = Palette.cream1,
  });

  /// A wave's foam lapping up the shore, and its leading edge.
  final Color foam;
  final Color foamEdge;

  /// The sun glinting on the water: a glint's pale blue, a step paler
  /// than the sea as it comes and goes, and a sparkle's white peak.
  final Color glint;
  final Color glintDim;
  final Color glintPeak;

  /// A far sailboat: its sail's lit and shaded sides and its hull.
  final Color sail;
  final Color sailShade;
  final Color hull;

  /// The lighthouse's lamp at its brightest, and the rays out from it.
  final Color lamp;
  final Color lampRay;

  /// The lighthouse's beam sweeping the night (`LighthouseLamp`): its
  /// bright core, its body and its faint edge over the sky, and its light
  /// glittering on the sea.
  final Color beam;
  final Color beamDim;
  final Color beamFaint;
  final Color beamSea;

  /// The painting's midday: the painted foam's pale blues and whites.
  static const day = SeaColors(
    foam: Palette.room98,
    foamEdge: Palette.room103,
    glint: Palette.room98,
    glintDim: Palette.room87,
    glintPeak: Palette.room105,
    sail: Palette.cream3,
    sailShade: Palette.cream1,
    hull: Palette.wood6,
    lamp: Palette.cream3,
    lampRay: Palette.room105,
  );
}
