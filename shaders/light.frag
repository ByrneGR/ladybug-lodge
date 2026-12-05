#version 460 core

// Lights pixel art with a normal map: a warm sun, the cool sky as ambient,
// a rim along edges turned up toward the bright window, and the town's lit
// windows as small warm fills. Drawn one fragment per art pixel (the image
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
// The town's windows, two to a vec4 (xy, then zw). Last, and vec4s, because
// Impeller pads smaller array elements and would shift what follows.
uniform vec4 uTownAt[5];

uniform sampler2D uAlbedo;
uniform sampler2D uNormal;
uniform sampler2D uRamps;   // column: palette color; row: steps of light

out vec4 fragColor;

void main() {
  vec2 pixel = floor(FlutterFragCoord().xy);
  vec2 uv = (pixel + 0.5) / uSize;
  vec4 albedo = texture(uAlbedo, uv);
  vec4 map = texture(uNormal, uv);
  float response = map.b;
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
  for (int i = 0; i < 10; i++) {
    if (float(i) >= uTownCount) break;
    vec4 pair = uTownAt[i / 2];
    vec2 at = (i - (i / 2) * 2) == 0 ? pair.xy : pair.zw;
    vec3 to = vec3(at - p, uTownZ);
    float d = length(to.xy) / uTownReach;
    town += max(dot(n, normalize(to)), 0.0) / (1.0 + d * d);
  }
  light += uTown * town;

  light = clamp(light / uNeutral, uLightMin, uLightMax);
  float bright = dot(light, vec3(0.2126, 0.7152, 0.0722));
  vec3 tint = 1.0 + (light / bright - 1.0) * (uTint * response);

  // Which palette color this is (opaque pixels only: premultiplied).
  float rows = 2.0 * uRampSteps + 1.0;
  float found = -1.0;
  if (albedo.a == 1.0) {
    for (int i = 0; i < 64; i++) {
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
    float shift = clamp(floor((bright - 1.0) * uRampSpan * response + 0.5),
                        -uRampSteps, uRampSteps);
    vec2 at = vec2((found + 0.5) / uPaletteSize,
                   (uRampSteps + shift + 0.5) / rows);
    rgb = texture(uRamps, at).rgb;
  } else {
    rgb = albedo.rgb * (1.0 + (light - 1.0) * response);
  }

  // Premultiplied in, premultiplied out.
  fragColor = vec4(clamp(rgb * tint, 0.0, 1.0) * albedo.a, albedo.a);
}
