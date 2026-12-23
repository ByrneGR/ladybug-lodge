import 'dart:ui';

import '../art/palette.dart';
import 'glow_and_grade.dart';
import 'room_bulbs.dart';
import 'scene_light.dart';

/// Everything the light layers read: how warm, how strong, which way.
///
/// The layers never hard-code colors or strengths; they read the game's
/// [Lighting] ([day], the painting's bright midday; [night], moonlit, with
/// the room's bulbs on, [withBulbs]; each day through the window has one with its own view's colors,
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
    this.bulb = _white,
    this.bulb2 = _white,
    this.bulbStrength = 0,
    this.bulbHue = 0,
    this.wash = _white,
    this.wash2 = _white,
    this.headlamp = const Color(0xFFFFDF9A),
    this.headlampStrength = 0,
  });

  static const _white = Color(0xFFFFFFFF);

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

  /// The room's two smart bulbs' glows ([RoomBulbs]), off the screen at
  /// [bulbAt] and [bulb2At] (art pixels), each reaching [bulbReach]: off by
  /// day.
  final Color bulb;
  final Color bulb2;
  final double bulbStrength;

  /// How far the room turns to the bulbs' colors, its light and dark kept.
  final double bulbHue;
  static const bulbAt = Offset(-50, 150);
  static const bulb2At = Offset(410, 650);
  static const bulbReach = 560.0;

  /// What the bulbs' light multiplies the room by, but for the window's
  /// view (so the night sky stays as painted), running from the first
  /// bulb's to the second's: white (nothing) by day.
  final Color wash;
  final Color wash2;

  /// The carpenter ants' headlamps (`HeadlampLight`): their light's color
  /// and how bright they are: off by day.
  final Color headlamp;
  final double headlampStrength;

  /// Whether it's dark enough for the ants to come with their headlamps on:
  /// more night than day.
  bool get dark => headlampStrength > night.headlampStrength / 2;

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
    bulb: bulb,
    bulb2: bulb2,
    bulbStrength: bulbStrength,
    bulbHue: bulbHue,
    wash: wash,
    wash2: wash2,
    headlamp: headlamp,
    headlampStrength: headlampStrength,
  );

  /// This light with the room's bulbs set to [bulbs].
  Lighting withBulbs(RoomBulbs bulbs) => Lighting(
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
    bulb: bulbs.glow,
    bulb2: bulbs.glow2,
    bulbStrength: 0.21,
    bulbHue: bulbs.hue,
    wash: bulbs.tint,
    wash2: bulbs.tint2,
    headlamp: headlamp,
    headlampStrength: headlampStrength,
  );

  /// A clear night in the room, before its bulbs are on ([withBulbs], one
  /// mood a night): the moon through the window, pale beams and dust, the
  /// room's edges in a soft plum shade, the lit windows glowing. The bulbs
  /// light the room, so it's moody but bright enough to play in.
  static const night = Lighting(
    glow: Palette.room98,
    glowStrength: 0.05,
    beam: Color(0xFFCFDDFF),
    beamStrength: 0.3,
    dust: Color(0xFFDDE7FF),
    dustStrength: 0.55,
    shade: Color(0xFF241A3C),
    shadeStrength: 0.42,
    bird: Palette.dusk0,
    sea: SeaColors.day,
    scene: SceneLight.night,
    grade: Grade.night,
    bloom: Bloom.night,
    headlampStrength: 0.8,
  );

  /// Whether this lights the room as [other] does (only the view's colors
  /// may differ).
  bool sameRoom(Lighting other) => identical(scene, other.scene);

  /// The room's light blended from [a] toward [b] by [t] (0..1), the
  /// view's colors (birds, sea) [a]'s till halfway, then [b]'s: a day
  /// dissolving into one with another light.
  static Lighting lerp(Lighting a, Lighting b, double t) {
    double f(double x, double y) => x + (y - x) * t;
    final view = t < 0.5 ? a : b;
    return Lighting(
      glow: Color.lerp(a.glow, b.glow, t)!,
      glowStrength: f(a.glowStrength, b.glowStrength),
      beam: Color.lerp(a.beam, b.beam, t)!,
      beamStrength: f(a.beamStrength, b.beamStrength),
      dust: Color.lerp(a.dust, b.dust, t)!,
      dustStrength: f(a.dustStrength, b.dustStrength),
      shade: Color.lerp(a.shade, b.shade, t)!,
      shadeStrength: f(a.shadeStrength, b.shadeStrength),
      bird: view.bird,
      sea: view.sea,
      scene: SceneLight.lerp(a.scene, b.scene, t),
      grade: Grade.lerp(a.grade, b.grade, t),
      bloom: Bloom.lerp(a.bloom, b.bloom, t),
      bulb: Color.lerp(a.bulb, b.bulb, t)!,
      bulb2: Color.lerp(a.bulb2, b.bulb2, t)!,
      bulbStrength: f(a.bulbStrength, b.bulbStrength),
      bulbHue: f(a.bulbHue, b.bulbHue),
      wash: Color.lerp(a.wash, b.wash, t)!,
      wash2: Color.lerp(a.wash2, b.wash2, t)!,
      headlamp: Color.lerp(a.headlamp, b.headlamp, t)!,
      headlampStrength: f(a.headlampStrength, b.headlampStrength),
    );
  }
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
