import 'dart:ui';

import '../art/palette.dart';
import 'glow_and_grade.dart';
import 'scene_light.dart';

/// The time of day the lodge is lit for. Only [day] is shown, the
/// painting's bright midday; the others are the jar's drafts, kept for when
/// the sky changes.
enum TimeOfDay { day, sunrise, sunset, night }

/// Everything the light layers read: how warm, how strong, which way.
///
/// The layers never hard-code colors or strengths; they read the game's
/// current [Lighting], so a time-of-day change is a [lerp] between presets.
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
    required this.skyTint,
    required this.skyTintStrength,
    required this.townGlowStrength,
    required this.glassStrength,
    required this.bird,
    required this.birdShare,
    required this.smoke,
    required this.shimmer,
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

  /// The shadow toward the room's edges and the jar's floor.
  final Color shade;
  final double shadeStrength;

  /// A tint over the window panes (night darkens the sky).
  final Color skyTint;
  final double skyTintStrength;

  /// How brightly the town's windows glow.
  final double townGlowStrength;

  /// How bright the glass shine is.
  final double glassStrength;

  /// The far birds' silhouette, seen through the window: a palette color
  /// (dusk or ink), never mixed, so a change of time of day swaps it
  /// halfway ([lerp]).
  final Color bird;

  /// The share of the birds' flights that happen: 1 all of them, 0 none
  /// (night: they're roosting).
  final double birdShare;

  /// The chimney smoke's colors, densest first: palette colors, never
  /// mixed, so a change of time of day swaps them halfway ([lerp]).
  final List<Color> smoke;

  /// How much the haze over the far hills shimmers: 1 fully, 0 not at
  /// all (night: the air has cooled).
  final double shimmer;

  /// The lights the shader shines on the art (and later plants and
  /// critters) through their normal maps.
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
    beamStrength: 0.3,
    dust: Color(0xFFFFF6E2),
    dustStrength: 0.8,
    shade: Color(0xFF2A1E14),
    shadeStrength: 0.22,
    skyTint: Palette.dusk0,
    skyTintStrength: 0,
    townGlowStrength: 0,
    glassStrength: 0.8,
    // Dark against the bright blue sky.
    bird: Palette.dusk0,
    birdShare: 1,
    smoke: [Palette.dusk3, Palette.dusk4],
    shimmer: 0.6,
    scene: SceneLight.day,
    grade: Grade.day,
    bloom: Bloom.day,
  );

  static const sunset = Lighting(
    glow: Palette.glow3,
    // The shader lights the art; this is only the warm haze in the air.
    glowStrength: 0.16,
    beam: Color(0xFFFFC27A),
    beamStrength: 0.42,
    dust: Color(0xFFFFE1B0),
    dustStrength: 1,
    shade: Color(0xFF2A1410),
    shadeStrength: 0.4,
    skyTint: Palette.dusk0,
    skyTintStrength: 0,
    townGlowStrength: 0.45,
    glassStrength: 0.8,
    // As dark as the town's shade: a far silhouette against the glow.
    bird: Palette.dusk0,
    birdShare: 1,
    // Lilac against the orange glow over the roofs.
    smoke: [Palette.dusk3, Palette.dusk4],
    // The day's warmth still rising off the hills.
    shimmer: 1,
    scene: SceneLight.sunset,
    grade: Grade.sunset,
    bloom: Bloom.sunset,
  );

  /// Draft: cooler, pinker, softer beams.
  static const sunrise = Lighting(
    glow: Palette.rose8,
    glowStrength: 0.26,
    beam: Color(0xFFFFD6C8),
    beamStrength: 0.15,
    dust: Color(0xFFFFEDE4),
    dustStrength: 0.7,
    shade: Color(0xFF2A1A22),
    shadeStrength: 0.45,
    skyTint: Palette.rose6,
    skyTintStrength: 0.1,
    townGlowStrength: 0.15,
    glassStrength: 0.8,
    // Softer in the morning mist.
    bird: Palette.dusk1,
    birdShare: 1,
    smoke: [Palette.dusk4, Palette.rose6],
    shimmer: 0.5,
    scene: SceneLight.sunrise,
    grade: Grade.sunrise,
    bloom: Bloom.sunrise,
  );

  /// Draft: no sun, a dark blue sky and the town's windows lit.
  static const night = Lighting(
    glow: Palette.dusk2,
    glowStrength: 0.08,
    beam: Color(0xFFB8C8FF),
    beamStrength: 0.04,
    dust: Color(0xFFD8E0FF),
    dustStrength: 0.35,
    shade: Color(0xFF0E0C22),
    shadeStrength: 0.85,
    skyTint: Color(0xFF1C1840),
    skyTintStrength: 0.7,
    townGlowStrength: 1,
    glassStrength: 0.5,
    bird: Palette.ink0,
    // Roosting. Stars could come out instead.
    birdShare: 0,
    // Fires lit for the evening: darker against the night sky.
    smoke: [Palette.dusk1, Palette.dusk2],
    shimmer: 0,
    scene: SceneLight.night,
    grade: Grade.night,
    bloom: Bloom.night,
  );

  static Lighting of(TimeOfDay time) => switch (time) {
    TimeOfDay.day => day,
    TimeOfDay.sunrise => sunrise,
    TimeOfDay.sunset => sunset,
    TimeOfDay.night => night,
  };

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  static Lighting lerp(Lighting a, Lighting b, double t) => Lighting(
    glow: Color.lerp(a.glow, b.glow, t)!,
    glowStrength: _mix(a.glowStrength, b.glowStrength, t),
    beam: Color.lerp(a.beam, b.beam, t)!,
    beamStrength: _mix(a.beamStrength, b.beamStrength, t),
    dust: Color.lerp(a.dust, b.dust, t)!,
    dustStrength: _mix(a.dustStrength, b.dustStrength, t),
    shade: Color.lerp(a.shade, b.shade, t)!,
    shadeStrength: _mix(a.shadeStrength, b.shadeStrength, t),
    skyTint: Color.lerp(a.skyTint, b.skyTint, t)!,
    skyTintStrength: _mix(a.skyTintStrength, b.skyTintStrength, t),
    townGlowStrength: _mix(a.townGlowStrength, b.townGlowStrength, t),
    glassStrength: _mix(a.glassStrength, b.glassStrength, t),
    bird: t < 0.5 ? a.bird : b.bird,
    birdShare: _mix(a.birdShare, b.birdShare, t),
    smoke: t < 0.5 ? a.smoke : b.smoke,
    shimmer: _mix(a.shimmer, b.shimmer, t),
    scene: SceneLight.lerp(a.scene, b.scene, t),
    grade: Grade.lerp(a.grade, b.grade, t),
    bloom: Bloom.lerp(a.bloom, b.bloom, t),
  );
}

/// The light right now, easing toward a new time of day when asked.
class LightingClock {
  LightingClock(TimeOfDay time) : _time = time, _from = Lighting.of(time);

  TimeOfDay _time;
  Lighting _from;
  double _t = 1;
  double _duration = 1;

  TimeOfDay get time => _time;

  Lighting get current => _t >= 1
      ? Lighting.of(_time)
      : Lighting.lerp(_from, Lighting.of(_time), _t);

  /// Eases to [time] over [seconds] (at once with 0).
  void change(TimeOfDay time, {double seconds = 4}) {
    _from = current;
    _time = time;
    _duration = seconds;
    _t = seconds <= 0 ? 1 : 0;
  }

  void update(double dt) {
    if (_t < 1) _t = (_t + dt / _duration).clamp(0, 1);
  }
}
