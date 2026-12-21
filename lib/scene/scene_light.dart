import 'dart:math' as math;
import 'dart:ui';

import 'breeze.dart';
import 'layers/light_beams.dart';

/// The lights the light shader (`shaders/light.frag`) shines on anything with
/// a normal map: the lodge's art, its plants and critters.
///
/// Positions are art pixels (z toward the viewer). Colors are linear 0..1
/// triples, times their strength. Keep in step with the shader's uniforms
/// and `art/pipeline/light_model.py`, which previews the same light.
class SceneLight {
  const SceneLight({
    required this.sunPos,
    required this.sunColor,
    required this.sunStrength,
    required this.sunReach,
    required this.ambient,
    required this.rimColor,
    required this.rimStrength,
    required this.rimPower,
    required this.beamColor,
    required this.beamStrength,
    this.beamZ = 1.2,
    this.poolSteps = 1.2,
    this.poolRimSteps = 1.5,
    this.lightMin = 0.55,
    this.lightMax = 1.35,
    this.rampSpan = 5,
    this.tint = 0.35,
    this.shadeSteps = 3,
    required this.hazeColor,
    required this.hazeStrength,
    required this.hazeLift,
    required this.hazeFlatten,
    this.hazeSoften = 0.5,
    this.hazeTint = 1,
  });

  /// The warm sun, coming in through the window from the upper left.
  final (double, double, double) sunPos;
  final (double, double, double) sunColor;
  final double sunStrength;

  /// How far the sun reaches before it's half as bright.
  final double sunReach;

  /// The sky's soft fill, everywhere.
  final (double, double, double) ambient;

  /// The glow along edges turned up toward the bright window behind the jar.
  final (double, double, double) rimColor;
  final double rimStrength;

  /// Higher keeps the rim to the very edges.
  final double rimPower;

  /// The light is kept within this range of the painted colors.
  final double lightMin;
  final double lightMax;

  /// How many steps up or down its light ramp a color goes per unit of
  /// light (pixel art is shaded by stepping along palette colors, not by
  /// scaling them).
  final double rampSpan;

  /// How much the light's own color tints what it lights.
  final double tint;

  /// How many ramp steps darker a pixel is where the occlusion map
  /// (`terrarium_occlusion.png`) is white: the contact shadows where hills,
  /// rocks and pebbles meet the ground. Keep the default in step with
  /// `SHADE_MAX` in `lighting.py`, so the map means what it was built
  /// to.
  final double shadeSteps;

  /// Aerial perspective: the haze over the far side of the moss, by the
  /// depth map (`terrarium_depth.png`: 0 at the front hills, 1 at the
  /// furthest back). Its color, which tints far pixels in place of the
  /// light's own tint (only the hue counts, not how bright it is).
  final (double, double, double) hazeColor;

  /// How much haze the furthest ground gets (0 for none).
  final double hazeStrength;

  /// How many ramp steps lighter the haze makes the furthest ground...
  final double hazeLift;

  /// ...plus this many more per unit darker than [hazePivot] the painted
  /// color is (fewer, or down, for lighter ones), so far colors flatten
  /// together: lower contrast.
  final double hazeFlatten;

  /// The share of the light's steps (and the contact shadows') the haze
  /// takes away from the furthest ground: softer modelling far off.
  final double hazeSoften;

  /// How strongly [hazeColor] tints the furthest ground.
  final double hazeTint;

  /// The painted luminance (0..1) the haze flattens colors toward.
  static const hazePivot = 0.55;

  /// The ground rows mapped to depth 0 (the planter's front) and 1 (far
  /// beyond its back: the planter is close, so its top terrace gets only
  /// about a fifth), and how the rows between are eased. Keep in step with
  /// `DEPTH_FRONT`, `DEPTH_BACK` and `DEPTH_EASE` in `lighting.py`,
  /// which bakes the art's depth map with them.
  static const depthFront = 590.0;
  static const depthBack = -1160.0;
  static const depthEase = 1.0;

  /// How far back (0..1, for the haze) something standing on ground [row]
  /// is: the depth map's value for a hill whose `baseY` is [row].
  static double depthOfRow(double row) => math
      .pow(
        ((depthFront - row) / (depthFront - depthBack)).clamp(0.0, 1.0),
        depthEase,
      )
      .toDouble();

  /// The share of the haze's color sprites take ([forSprites]): the haze
  /// still lifts and softens a plant like the ground it stands on, but a
  /// full cool tint turns warm pinks magenta.
  static const spriteHazeTint = 0.4;

  /// The share of the pools' extra steps sprites take ([forSprites]): they
  /// respond to the light in full already, so a pool's whole step on top
  /// washes a shell or a cap out.
  static const spritePoolShare = 0.5;

  /// This light for sprites (plants, later critters): the same, with
  /// [spriteHazeTint] of the haze's tint and [spritePoolShare] of the pools'
  /// steps. Only the uniforms' values change.
  SceneLight get forSprites => SceneLight(
    sunPos: sunPos,
    sunColor: sunColor,
    sunStrength: sunStrength,
    sunReach: sunReach,
    ambient: ambient,
    rimColor: rimColor,
    rimStrength: rimStrength,
    rimPower: rimPower,
    beamColor: beamColor,
    beamStrength: beamStrength,
    beamZ: beamZ,
    poolSteps: poolSteps * spritePoolShare,
    poolRimSteps: poolRimSteps * spritePoolShare,
    lightMin: lightMin,
    lightMax: lightMax,
    rampSpan: rampSpan,
    tint: tint,
    shadeSteps: shadeSteps,
    hazeColor: hazeColor,
    hazeStrength: hazeStrength,
    hazeLift: hazeLift,
    hazeFlatten: hazeFlatten,
    hazeSoften: hazeSoften,
    hazeTint: hazeTint * spriteHazeTint,
  );

  /// The tint the haze gives where it's full: [hazeColor] relative to its
  /// own brightness, by [hazeTint].
  (double, double, double) get hazeTintFull {
    final l = _lum(hazeColor);
    double f(double v) => 1 + (v / l - 1) * hazeTint;
    return (f(hazeColor.$1), f(hazeColor.$2), f(hazeColor.$3));
  }

  /// The sunbeams ([LightBeams]) as light on surfaces: brightest on what
  /// faces up the slant they come down, toward the window.
  final (double, double, double) beamColor;
  final double beamStrength;

  /// How much the beams come toward the viewer as well as down (higher
  /// lights flat ground more evenly).
  final double beamZ;

  /// How many ramp steps up a surface facing the window's light goes in a
  /// pool's full light, past the light's range ([lightMax]) and whatever
  /// its response: sun on the floor is a big change, not shading.
  final double poolSteps;

  /// How many more steps up an edge turned up toward the window goes in a
  /// pool (as much as the rim's shape gives it): a rim of sun, so a bug or
  /// plant standing in the light catches it along its top.
  final double poolRimSteps;

  /// How much [n] is turned to the side, for the rim (0..1).
  double _rimEdge((double, double, double) n) =>
      math.pow((1 - n.$3).clamp(0.0, 1.0), rimPower).toDouble();

  /// The extra steps up a surface facing [n] takes in a pool's full light
  /// for being an edge turned up toward the window ([poolRimSteps]).
  double poolRimAt((double, double, double) n) =>
      _rimEdge(n) * math.max(0.0, -n.$2) * poolRimSteps;

  /// How much a surface facing [n] faces the window's light (0..1).
  double facingBeams((double, double, double) n) {
    final from = beamFrom;
    return math.max(0.0, n.$1 * from.$1 + n.$2 * from.$2 + n.$3 * from.$3);
  }

  /// Unit vector toward where the beams come from.
  (double, double, double) get beamFrom {
    final d = LightBeams.direction;
    final l = math.sqrt(d.dx * d.dx + d.dy * d.dy + beamZ * beamZ);
    return (-d.dx / l, -d.dy / l, beamZ / l);
  }

  /// Steps each way in the light ramps (`light_ramps.png`'s rows are
  /// -rampSteps..rampSteps). Keep in step with `lighting.py`.
  static const rampSteps = 4;

  /// The painting's midday: a high warm-white sun from the upper left
  /// (through the window), a bright, slightly cool sky light, a soft rim,
  /// and clear air with only a little haze far back.
  static const day = SceneLight(
    sunPos: (-40, -40, 220),
    sunColor: (1, 0.95, 0.84),
    sunStrength: 0.7,
    sunReach: 700,
    ambient: (0.80, 0.82, 0.86),
    rimColor: (1, 0.94, 0.82),
    rimStrength: 0.35,
    rimPower: 1.6,
    beamColor: (1, 0.94, 0.80),
    beamStrength: 0.6,
    // Clear midday air: a touch bluer and paler far back.
    hazeColor: (0.9, 0.96, 1.15),
    hazeStrength: 1,
    hazeLift: 0.7,
    hazeFlatten: 2,
  );

  /// A clear night: moonlight through the window, cool and soft, a dim
  /// blue sky light, a cool rim along edges turned up toward the window and
  /// pale moon pools on the moss. It's darker than [day] (the light is
  /// relative to the day's [neutral]), so the room steps down its ramps,
  /// and the far side sinks into a deep blue rather than lifting pale.
  static const night = SceneLight(
    sunPos: (-40, -60, 200),
    sunColor: (0.70, 0.80, 1.0),
    sunStrength: 0.42,
    sunReach: 640,
    ambient: (0.30, 0.36, 0.56),
    rimColor: (0.66, 0.80, 1.0),
    rimStrength: 0.5,
    rimPower: 1.6,
    beamColor: (0.68, 0.80, 1.0),
    beamStrength: 0.55,
    poolSteps: 1.4,
    poolRimSteps: 1.8,
    lightMin: 0.3,
    tint: 0.45,
    hazeColor: (0.62, 0.72, 1.2),
    hazeStrength: 1,
    hazeLift: 0.1,
    hazeFlatten: 1.2,
  );

  /// [a] blended toward [b] by [t] (0..1), for a day dissolving into one
  /// lit otherwise ([Lighting.lerp]).
  static SceneLight lerp(SceneLight a, SceneLight b, double t) {
    double f(double x, double y) => x + (y - x) * t;
    (double, double, double) v(
      (double, double, double) x,
      (double, double, double) y,
    ) => (f(x.$1, y.$1), f(x.$2, y.$2), f(x.$3, y.$3));
    return SceneLight(
      sunPos: v(a.sunPos, b.sunPos),
      sunColor: v(a.sunColor, b.sunColor),
      sunStrength: f(a.sunStrength, b.sunStrength),
      sunReach: f(a.sunReach, b.sunReach),
      ambient: v(a.ambient, b.ambient),
      rimColor: v(a.rimColor, b.rimColor),
      rimStrength: f(a.rimStrength, b.rimStrength),
      rimPower: f(a.rimPower, b.rimPower),
      beamColor: v(a.beamColor, b.beamColor),
      beamStrength: f(a.beamStrength, b.beamStrength),
      beamZ: f(a.beamZ, b.beamZ),
      poolSteps: f(a.poolSteps, b.poolSteps),
      poolRimSteps: f(a.poolRimSteps, b.poolRimSteps),
      lightMin: f(a.lightMin, b.lightMin),
      lightMax: f(a.lightMax, b.lightMax),
      rampSpan: f(a.rampSpan, b.rampSpan),
      tint: f(a.tint, b.tint),
      shadeSteps: f(a.shadeSteps, b.shadeSteps),
      hazeColor: v(a.hazeColor, b.hazeColor),
      hazeStrength: f(a.hazeStrength, b.hazeStrength),
      hazeLift: f(a.hazeLift, b.hazeLift),
      hazeFlatten: f(a.hazeFlatten, b.hazeFlatten),
      hazeSoften: f(a.hazeSoften, b.hazeSoften),
      hazeTint: f(a.hazeTint, b.hazeTint),
    );
  }

  /// What a flat surface facing the viewer in the planter's middle gets by
  /// day, as the art was painted, so the painted colors there stay as
  /// painted then. Every light is divided by it.
  static const neutralAt = Offset(176, 384);

  static double _lum((double, double, double) c) =>
      0.2126 * c.$1 + 0.7152 * c.$2 + 0.0722 * c.$3;

  /// The light reaching a surface facing [n] (a unit vector) at [p], with
  /// [beam] of the sunbeams' light falling there (`LightBeams.intensityAt`),
  /// before it's divided by [neutral] and kept in range: the shader's sum.
  (double, double, double) at(
    Offset p,
    (double, double, double) n, {
    double beam = 0,
  }) {
    var (r, g, b) = ambient;
    final sx = sunPos.$1 - p.dx, sy = sunPos.$2 - p.dy, sz = sunPos.$3;
    final sl = math.sqrt(sx * sx + sy * sy + sz * sz);
    final diffuse = math.max(0.0, (n.$1 * sx + n.$2 * sy + n.$3 * sz) / sl);
    final d = math.sqrt(sx * sx + sy * sy) / sunReach;
    final sun = sunStrength * diffuse / (1 + d * d);
    r += sunColor.$1 * sun;
    g += sunColor.$2 * sun;
    b += sunColor.$3 * sun;

    final rim = rimStrength * _rimEdge(n) * math.max(0.0, -n.$2);
    r += rimColor.$1 * rim;
    g += rimColor.$2 * rim;
    b += rimColor.$3 * rim;

    final k = beamStrength * beam * facingBeams(n);
    return (r + beamColor.$1 * k, g + beamColor.$2 * k, b + beamColor.$3 * k);
  }

  /// See [neutralAt].
  static final double neutral = _lum(day.at(neutralAt, (0, 0, 1)));

  /// The light on a surface facing [n] at [p] relative to the painted
  /// colors (1 leaves them as painted), kept in range: the shader's light.
  (double, double, double) relativeAt(
    Offset p,
    (double, double, double) n, {
    double beam = 0,
  }) {
    final (r, g, b) = at(p, n, beam: beam);
    double f(double v) => (v / neutral).clamp(lightMin, lightMax);
    return (f(r), f(g), f(b));
  }

  /// How many steps along its light ramp a palette color facing [n] at [p]
  /// goes, with [response] (the normal map's blue) scaling it, [shade]
  /// (the occlusion map's gray, 0..1) stepping it darker, and [depth] (the
  /// depth map's gray, 0..1) hazing it: [painted] is the painted color's
  /// luminance (0..1).
  int rampShiftAt(
    Offset p,
    (double, double, double) n, {
    double response = 1,
    double beam = 0,
    double shade = 0,
    double depth = 0,
    double painted = hazePivot,
  }) {
    final light = _lum(relativeAt(p, n, beam: beam));
    final haze = depth * hazeStrength;
    final pool = beam * facingBeams(n) * poolSteps + beam * poolRimAt(n);
    final steps =
        ((light - 1) * rampSpan * response + pool - shade * shadeSteps) *
            (1 - haze * hazeSoften) +
        hazeStepsAt(depth, painted);
    final shift = (steps + 0.5).floor();
    return shift.clamp(-rampSteps, rampSteps);
  }

  /// How many ramp steps the haze alone moves a color of [painted]
  /// luminance at [depth] (both 0..1): up far off, more for dark colors.
  double hazeStepsAt(double depth, double painted) =>
      depth * hazeStrength * (hazeLift + hazeFlatten * (hazePivot - painted));

  /// The tint the light's own color gives a surface facing [n] at [p],
  /// giving way to the haze's ([hazeTintFull]) with [depth].
  (double, double, double) tintAt(
    Offset p,
    (double, double, double) n, {
    double response = 1,
    double beam = 0,
    double depth = 0,
  }) {
    final l = relativeAt(p, n, beam: beam);
    final bright = _lum(l);
    final haze = depth * hazeStrength;
    final h = hazeTintFull;
    double f(double v, double hv) {
      final t = 1 + (v / bright - 1) * tint * response;
      return t + (hv - t) * haze;
    }

    return (f(l.$1, h.$1), f(l.$2, h.$2), f(l.$3, h.$3));
  }

  /// Sets the shader's uniforms (in its order) for an image of [size] (its
  /// own pixels, a pixel of the jar each) whose top-left sits at
  /// [offset] in the jar, through its normal, occlusion and depth maps,
  /// with the sunbeams as they are now ([LightBeams.lights]). [albedo] is a
  /// palette index image ([PaletteIndex]).
  ///
  /// With a [batch], the image is a row of its slots instead, each a cell
  /// of the sheet the maps are ([SpriteBatchLayout]).
  void apply(
    FragmentShader shader, {
    required Size size,
    Offset offset = Offset.zero,
    required Image albedo,
    required Image normal,
    required Image ramps,
    required Image occlusion,
    required Image depth,
    List<BeamLight> beams = const [],
    BreezeLight breeze = BreezeLight.still,
    SpriteBatchLayout? batch,
  }) {
    var i = 0;
    void put(double v) => shader.setFloat(i++, v);
    void put3((double, double, double) v, [double k = 1]) {
      put(v.$1 * k);
      put(v.$2 * k);
      put(v.$3 * k);
    }

    final shown = beams.take(maxBeams).toList();
    // uFrame
    put(size.width);
    put(size.height);
    put(offset.dx);
    put(offset.dy);
    // uSunPos
    put3(sunPos);
    put(sunReach);
    // uSun
    put3(sunColor, sunStrength);
    put(neutral);
    // uAmbient
    put3(ambient);
    put(rimPower);
    // uRim
    put3(rimColor, rimStrength);
    put(lightMin);
    // uLightShape
    put(lightMax);
    put(rampSpan);
    put(0);
    put(0);
    // uBreeze: the leaves' clock, how much light their shadows take, the
    // gust's front (far off between gusts) and its reach; uBreezeShape: the
    // palette colors that rustle, first and last, and the share that do.
    put(breeze.leafClock);
    put(Breeze.leafShade);
    put(breeze.front ?? -1e4);
    put(Breeze.gustReach);
    put(Breeze.rustling.$1.toDouble());
    put(Breeze.rustling.$2.toDouble());
    put(Breeze.rustleShare);
    put(0);
    // uRampShape
    put(rampSteps.toDouble());
    put(tint);
    put(ramps.width.toDouble());
    put(shadeSteps);
    // uBeam
    put3(beamColor, beamStrength);
    put(LightBeams.wallRow);
    // uBeamFrom
    put3(beamFrom);
    put(shown.length.toDouble());
    // uBeamShape
    put(LightBeams.skew);
    put(LightBeams.soft);
    put(poolSteps);
    put(poolRimSteps);
    // uHazeTint (the tint, then the strength) and uHazeShape (lift,
    // flatten, pivot, soften).
    put3(hazeTintFull);
    put(hazeStrength);
    put(hazeLift);
    put(hazeFlatten);
    put(hazePivot);
    put(hazeSoften);
    // uBatch and uSheet
    put(batch?.cell.width ?? 0);
    put(batch?.cell.height ?? 0);
    put(batch?.slots.length.toDouble() ?? 0);
    put(batch?.columns.toDouble() ?? 1);
    put(batch?.sheet.width ?? 0);
    put(batch?.sheet.height ?? 0);
    put(batch?.footRow ?? -1);
    put(0);
    for (var k = 0; k < maxBeams; k++) {
      final b = k < shown.length ? shown[k] : const BeamLight(0, 1, 0);
      put(b.x);
      put(b.halfWidth);
      put(b.brightness);
      put(0);
    }
    final fade = LightBeams.fadeStops;
    for (var k = 0; k < 6; k++) {
      final (y, a) = k < fade.length ? fade[k] : (0.0, 0.0);
      put(y);
      put(a);
    }
    final slots = batch?.slots ?? const [];
    assert(slots.length <= maxSlots);
    for (var k = 0; k < maxSlots; k++) {
      final s = k < slots.length ? slots[k] : null;
      put(s?.cell.toDouble() ?? 0);
      put(s?.offset.dx ?? 0);
      put(s?.offset.dy ?? 0);
      put(s?.depth ?? 0);
    }
    shader
      ..setImageSampler(0, albedo)
      ..setImageSampler(1, normal)
      ..setImageSampler(2, ramps)
      ..setImageSampler(3, occlusion)
      ..setImageSampler(4, depth);
  }

  /// The most palette colors the shader can step: the index image's red
  /// channel holds 0 to 255.
  static const maxPaletteSize = 256;

  /// The most sprites one batch lights in one pass (uSlots[48] in
  /// light.frag).
  static const maxSlots = 48;

  /// The shader's room for beams (uBeams[8] in light.frag).
  static const maxBeams = 8;
}

/// The sun through one window pane as the light shader sees it: the pane's
/// middle across the window, half its width and how bright its light is
/// now (0..1).
class BeamLight {
  const BeamLight(this.x, this.halfWidth, this.brightness);
  final double x;
  final double halfWidth;
  final double brightness;

  @override
  bool operator ==(Object other) =>
      other is BeamLight &&
      other.x == x &&
      other.halfWidth == halfWidth &&
      other.brightness == brightness;

  @override
  int get hashCode => Object.hash(x, halfWidth, brightness);
}

/// How a batch of sprites is laid out for the light shader: a row of
/// [slots], each [cell] art pixels, showing a cell of a sheet of [sheet]
/// size with [columns] cells to a row.
class SpriteBatchLayout {
  const SpriteBatchLayout({
    required this.cell,
    required this.columns,
    required this.sheet,
    required this.slots,
    this.footRow,
  });

  /// The row of each cell its sprites stand on, for sprites standing up
  /// (plants, critters): they take the window's light where their feet
  /// are. Null for ones lying flat on the ground, lit where each pixel is.
  final double? footRow;

  /// Each cell's size and the sheet's, in the sheet's own pixels.
  final Size cell;
  final int columns;
  final Size sheet;
  final List<SlotLight> slots;
}

/// One slot of a batch: which cell of the sheet it shows (row by row), where
/// its top-left is in the jar, and how far back it is for the haze.
class SlotLight {
  const SlotLight(this.cell, this.offset, this.depth);
  final int cell;
  final Offset offset;
  final double depth;

  @override
  bool operator ==(Object other) =>
      other is SlotLight &&
      other.cell == cell &&
      other.offset == offset &&
      other.depth == depth;

  @override
  int get hashCode => Object.hash(cell, offset, depth);
}
