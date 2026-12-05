#version 460 core

// Lights pixel art with a normal map: a warm sun, the cool sky as ambient,
// a rim along edges turned up toward the bright window, the town's lit
// windows as small warm fills, and the sunbeams (`LightBeams`) as slanted
// bands of light that drift and pulse. Drawn one fragment per art pixel (the image
// is lit at its own size, then scaled up crisp), so the light stays on the
// pixel grid.
//
// The art already has its painted shading, so the light is divided by what
// a flat surface in the jar's middle gets at sunset (uNeutral): it changes
// the art around its painted colors rather than lighting it from black.
//
// Like pixel art is shaded by hand, light doesn't scale a color (that pushes
// saturated colors to neon): it steps the color up or down its light ramp of
// palette colors (uRamps, from art/pipeline/build_lighting.py), then tints
// it a little with the light's own color. Colors not on the palette are
// scaled instead.
//
// Contact shadows and ambient occlusion come from the occlusion map
// (uOcclusion, `occlusion` in build_lighting.py): how many steps darker a
// pixel is where it sits against a hill, rock or pebble. They're added to
// the light's own steps, so shaded pixels stay on their ramps too.
//
// Aerial perspective (depth haze) comes from the depth map (uDepth,
// `depth` in build_lighting.py): how far back each pixel of the ground is.
// Far pixels step up their ramps (darker colors more, so they flatten
// toward the pivot, uHazeShape.z), their light and contact shadows soften,
// and the light's tint gives way to the haze's (uHazeTint), so the back hills read
// as further off while staying on their ramps.
//
// Keep in step with `SceneLight` (lib/scene/scene_light.dart), which sets
// the uniforms in this order, and `art/pipeline/light_model.py`.

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;      // the image's size, in art pixels
uniform vec2 uOffset;    // where its top-left sits in the jar, in art pixels
uniform vec3 uSunPos;    // art pixels; z is toward the viewer
uniform vec3 uSun;       // color times strength
uniform float uSunReach;
uniform vec3 uAmbient;
uniform vec3 uRim;       // color times strength
uniform float uRimPower;
uniform vec3 uTown;      // color times strength, shared by every window
uniform float uTownReach;
uniform float uTownZ;
uniform float uTownCount;
uniform float uNeutral;
uniform float uLightMin;
uniform float uLightMax;
uniform float uRampSpan;    // ramp steps per unit of light
uniform float uRampSteps;   // steps each way in uRamps
uniform float uTint;        // how much the light's color tints
uniform float uPaletteSize; // uRamps' width
uniform float uShadeSteps;  // steps darker where the occlusion map is white
uniform vec3 uBeam;         // the beams' color times strength
uniform vec3 uBeamFrom;     // unit vector toward where the beams come from
uniform vec2 uBeamAcross;   // unit vector across the beams
uniform float uBeamTop;     // the row the beams' x is measured on
uniform float uBeamCount;
// On Metal, Impeller gives every uniform declaration its own buffer slot,
// and there are only 31 (0..30): pack new values into vec4s rather than
// adding loose floats, or the shader fails to build on iOS and the art
// isn't drawn (tests run on Skia and won't catch it).
// The haze: its tint where it's full (xyz), and how much haze the furthest
// ground gets (w).
uniform vec4 uHazeTint;
// Steps up where the haze is full (x), more steps per unit darker than the
// pivot (y), the painted luminance it flattens toward (z), and the share of
// the light's steps it takes away (w).
uniform vec4 uHazeShape;
// The town's windows, two to a vec4 (xy, then zw). Last, and vec4s, because
// Impeller pads smaller array elements and would shift what follows.
uniform vec4 uTownAt[6];
// Each beam: x where its middle crosses uBeamTop, half its width, how
// bright it is now (0..1), unused.
uniform vec4 uBeams[8];
// How bright the beams are along their length: (row, brightness) stops,
// two to a vec4, five in all.
uniform vec4 uBeamFade[3];

uniform sampler2D uAlbedo;
uniform sampler2D uNormal;
uniform sampler2D uRamps;   // column: palette color; row: steps of light
uniform sampler2D uOcclusion; // gray: share of uShadeSteps darker
uniform sampler2D uDepth;     // gray: how far back, 0 front .. 1 back

out vec4 fragColor;

// One stretch of the beams' fade: its share of y if y is in (ya, yb].
float fadeSegment(float y, vec2 a, vec2 b) {
  return (y > a.x && y <= b.x) ? mix(a.y, b.y, (y - a.x) / (b.x - a.x)) : 0.0;
}

// How much beam light falls on p: 0 to 1 (`LightBeams.intensityAt`).
float beamAt(vec2 p) {
  float sum = 0.0;
  for (int i = 0; i < 8; i++) {
    if (float(i) >= uBeamCount) break;
    vec4 b = uBeams[i];
    float across = abs(dot(p - vec2(b.x, uBeamTop), uBeamAcross));
    if (across < b.y) sum += b.z * (1.0 - across / b.y);
  }
  // SkSL only indexes arrays with constants or loop counters.
  vec4 f0 = uBeamFade[0];
  vec4 f1 = uBeamFade[1];
  vec4 f2 = uBeamFade[2];
  float fade = fadeSegment(p.y, f0.xy, f0.zw) + fadeSegment(p.y, f0.zw, f1.xy) +
               fadeSegment(p.y, f1.xy, f1.zw) + fadeSegment(p.y, f1.zw, f2.xy);
  return clamp(sum * fade, 0.0, 1.0);
}

void main() {
  vec2 pixel = floor(FlutterFragCoord().xy);
  vec2 uv = (pixel + 0.5) / uSize;
  vec4 albedo = texture(uAlbedo, uv);
  vec4 map = texture(uNormal, uv);
  float response = map.b;
  float shade = texture(uOcclusion, uv).r * uShadeSteps;
  float haze = texture(uDepth, uv).r * uHazeTint.w;
  if (albedo.a == 0.0 || response == 0.0) {
    fragColor = albedo;
    return;
  }

  vec2 nxy = map.rg * 2.0 - 1.0;
  vec3 n = vec3(nxy, sqrt(max(0.0, 1.0 - dot(nxy, nxy))));
  vec2 p = uOffset + pixel + 0.5;

  vec3 toSun = uSunPos - vec3(p, 0.0);
  float sunDist = length(toSun.xy);
  float diffuse = max(dot(n, normalize(toSun)), 0.0);
  float fall = 1.0 / (1.0 + (sunDist / uSunReach) * (sunDist / uSunReach));
  vec3 light = uAmbient + uSun * diffuse * fall;

  float edge = pow(clamp(1.0 - n.z, 0.0, 1.0), uRimPower);
  light += uRim * edge * max(-n.y, 0.0);

  vec3 town = vec3(0.0);
  for (int i = 0; i < 12; i++) {  // SceneLight.maxTownWindows
    if (float(i) >= uTownCount) break;
    vec4 pair = uTownAt[i / 2];
    vec2 at = (i - (i / 2) * 2) == 0 ? pair.xy : pair.zw;
    vec3 to = vec3(at - p, uTownZ);
    float d = length(to.xy) / uTownReach;
    town += max(dot(n, normalize(to)), 0.0) / (1.0 + d * d);
  }
  light += uTown * town;

  light += uBeam * beamAt(p) * max(dot(n, uBeamFrom), 0.0);

  light = clamp(light / uNeutral, uLightMin, uLightMax);
  float bright = dot(light, vec3(0.2126, 0.7152, 0.0722));
  vec3 tint = 1.0 + (light / bright - 1.0) * (uTint * response);
  tint = mix(tint, uHazeTint.xyz, haze);
  float painted = dot(albedo.rgb, vec3(0.2126, 0.7152, 0.0722));
  float hazeSteps = haze * (uHazeShape.x + uHazeShape.y * (uHazeShape.z - painted));
  float steps = ((bright - 1.0) * uRampSpan * response - shade) *
                    (1.0 - haze * uHazeShape.w) + hazeSteps;

  // Which palette color this is (opaque pixels only: premultiplied).
  float rows = 2.0 * uRampSteps + 1.0;
  float found = -1.0;
  if (albedo.a == 1.0) {
    for (int i = 0; i < 128; i++) {  // SceneLight.maxPaletteSize
      if (float(i) >= uPaletteSize) break;
      vec2 at = vec2((float(i) + 0.5) / uPaletteSize, (uRampSteps + 0.5) / rows);
      vec3 c = texture(uRamps, at).rgb;
      if (dot(abs(c - albedo.rgb), vec3(1.0)) < 2.0 / 255.0) {
        found = float(i);
        break;
      }
    }
  }

  vec3 rgb;
  if (found >= 0.0) {
    float shift = clamp(floor(steps + 0.5), -uRampSteps, uRampSteps);
    vec2 at = vec2((found + 0.5) / uPaletteSize,
                   (uRampSteps + shift + 0.5) / rows);
    rgb = texture(uRamps, at).rgb;
  } else {
    rgb = albedo.rgb * (1.0 + (light - 1.0) * response) *
          (1.0 + (hazeSteps - shade) / uRampSpan);
  }

  // Premultiplied in, premultiplied out.
  fragColor = vec4(clamp(rgb * tint, 0.0, 1.0) * albedo.a, albedo.a);
}
