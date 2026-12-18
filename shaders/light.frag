#version 460 core

// Lights pixel art with a normal map: a warm sun, the sky as ambient, a rim
// along edges turned up toward the bright window, and the sun through the
// window's panes (`LightBeams`): a pool of light on the floor per pane, the
// mullions' shadows between them, dimming as clouds pass. Drawn one fragment per art pixel (the
// image is lit at its own size, then scaled up crisp), so the light stays on
// the pixel grid.
//
// The art already has its painted shading, so the light is divided by what
// a flat surface in the planter's middle gets by day (uSun.w, the neutral):
// it changes the art around its painted colors rather than lighting it from
// black.
//
// Like pixel art is shaded by hand, light doesn't scale a color (that pushes
// saturated colors to neon): it steps the color up or down its light ramp of
// palette colors (uRamps, from art/pipeline/lighting.py), then tints
// it a little with the light's own color. The albedo is a palette *index*
// image (`PaletteIndex`: the index in red, made when the art loads), so the
// color's ramp is read straight from its column.
//
// Contact shadows and ambient occlusion come from the occlusion map
// (uOcclusion, from build_lodge.py): how many steps darker a
// pixel is where it sits against a hill, rock or pebble. They're added to
// the light's own steps, so shaded pixels stay on their ramps too.
//
// Aerial perspective (depth haze) comes from the depth map (uDepth,
// from build_lodge.py): how far back each pixel of the ground is.
// Far pixels step up their ramps (darker colors more, so they flatten
// toward the pivot, uHazeShape.z), their light and contact shadows soften,
// and the light's tint gives way to the haze's (uHazeTint), so the back hills read
// as further off while staying on their ramps.
//
// Batches (`SpriteBatch`, uBatch.z > 0): the image is a row of slots, one
// sprite each, uBatch.xy art pixels apiece. Each slot shows one cell of a
// sprite sheet (uSheet: its size; cells uBatch.xy, uBatch.w to a row) at its
// own place in the jar and haze depth (uSlots), so every sprite of a kind is
// lit in one pass. The depth map is then the sheet's haze map: each pixel's
// share of its sprite's haze.
//
// Keep in step with `SceneLight` (lib/scene/scene_light.dart), which sets
// the uniforms in this order, and `art/pipeline/light_model.py`.
//
// On Metal, Impeller gives every uniform declaration its own buffer slot,
// and there are only 31 (0..30): values are packed into vec4s, or the
// shader fails to build on iOS and the art isn't drawn (tests run on Skia
// and won't catch it). Arrays are vec4s and last: Impeller pads smaller
// array elements, which would shift what follows.

#include <flutter/runtime_effect.glsl>

uniform vec4 uFrame;      // the image's size in its own pixels (xy) and its top-left in the jar (zw), art pixels
uniform vec4 uSunPos;     // art pixels, z toward the viewer; w its reach
uniform vec4 uSun;        // color times strength; w the neutral light
uniform vec4 uAmbient;    // color; w the rim's power
uniform vec4 uRim;        // color times strength; w the least light
uniform vec4 uLightShape; // the most light, ramp steps per unit of light (zw unused)
// The breeze (`Breeze`): the leaves' sway clock (x), how much of a pool's
// light their shadows take (y), the gust's front along its way (z, far off
// between gusts) and how deep it is either side (w).
uniform vec4 uBreeze;
// The palette colors that rustle in a gust, first and last (xy), and the
// share of them in its middle that catch the light (z) (w unused).
uniform vec4 uBreezeShape;
uniform vec4 uRampShape;  // ramp steps each way, how much the light tints, the palette's size, shade steps
uniform vec4 uBeam;       // the window light's color times strength; w the floor's row under the window
uniform vec4 uBeamFrom;   // unit vector toward where the light comes from; w how many panes
uniform vec4 uBeamShape;  // how far right it lands per row past uBeam.w (x), the pools' soft edge (y), ramp steps up in a pool's full light (z), and on an edge turned up toward the window there (w)
// The haze: its tint where it's full (xyz), and how much haze the furthest
// ground gets (w).
uniform vec4 uHazeTint;
// Steps up where the haze is full (x), more steps per unit darker than the
// pivot (y), the painted luminance it flattens toward (z), and the share of
// the light's steps it takes away (w).
uniform vec4 uHazeShape;
// A batch: each slot's size (xy), how many slots (z, 0 for a single image),
// the sheet's cells to a row (w).
uniform vec4 uBatch;
// The sheet's size (xy), and the row of each cell its sprites stand on (z,
// -1 for sprites lying flat on the ground): an upright sprite takes the
// window's light where its feet are, not where its head is (w unused).
// Every image's pixels are the jar's.
uniform vec4 uSheet;
// Each pane: its middle across the window, half its width, how bright its
// light is now (0..1), unused.
uniform vec4 uBeams[8];
// How bright the pools are from back to front: (row, brightness) stops,
// two to a vec4, five in all.
uniform vec4 uBeamFade[3];
// Each slot of a batch: its sheet cell, its top-left in the jar (yz), its
// haze depth (w).
uniform vec4 uSlots[48];

uniform sampler2D uAlbedo;    // palette index (r); a clear pixel is clear
uniform sampler2D uNormal;
uniform sampler2D uRamps;     // column: palette color; row: steps of light
uniform sampler2D uOcclusion; // gray: share of uRampShape.w darker
uniform sampler2D uDepth;     // gray: how far back, 0 front .. 1 back

out vec4 fragColor;

// The 4 x 4 ordered dither (a Bayer matrix, the 2 x 2 one, 0 2 / 3 1, at
// each scale) at p's pixel: `LightBeams.ditherAt`.
float ditherAt(vec2 p) {
  vec2 fine = mod(floor(p), 2.0);
  vec2 coarse = mod(floor(floor(p) / 2.0), 2.0);
  float f = fine.y == 0.0 ? fine.x * 2.0 : 3.0 - fine.x * 2.0;
  float c = coarse.y == 0.0 ? coarse.x * 2.0 : 3.0 - coarse.x * 2.0;
  return (4.0 * f + c + 0.5) / 16.0;
}

// Whether p is in a leaf's shadow (1) or not (0): the tree outside the
// window, its boughs swaying (`Breeze.leafAt`). Its edges are dithered.
float leafAt(vec2 p) {
  vec2 q = floor(p) + 0.5;
  float t = uBreeze.x;
  float sx = 2.4 * sin(t * 1.5 + q.y * 0.045) + 1.2 * sin(t * 0.55 + 1.3);
  float sy = 1.0 * sin(t * 1.1 + q.x * 0.04);
  float x = q.x + sx;
  float y = (q.y + sy) / 1.5;
  float s = sin(x * 0.17 + 1.3 * sin(y * 0.11)) * sin(y * 0.23 + 1.1 * sin(x * 0.09)) +
            0.45 * sin(x * 0.37 + y * 0.21) * sin(y * 0.41 - x * 0.13);
  float cover = clamp((s - 0.3) / 0.3 + 0.5, 0.0, 1.0);
  return cover > ditherAt(p) ? 1.0 : 0.0;
}

// Whether the pixel at p, of palette color [index], rustles in the gust
// (1) or not (0): `Breeze.rustleAt`. Pairs of rows rustle together, so
// the blades are two pixels tall.
float rustleAt(vec2 p, float index) {
  if (index < uBreezeShape.x || index > uBreezeShape.y) return 0.0;
  float along = p.x * 0.42 + p.y * 0.907;
  float d = abs(along - uBreeze.z) / uBreeze.w;
  if (d >= 1.0) return 0.0;
  float w = 1.0 - d;
  w = w * w * (3.0 - 2.0 * w);
  vec2 cell = vec2(floor(p.x), floor(floor(p.y) / 2.0));
  float h = fract(sin(cell.x * 12.9898 + cell.y * 78.233) * 43758.5453);
  return h < w * uBreezeShape.z ? 1.0 : 0.0;
}

// One stretch of the pools' fade: its share of y if y is in (ya, yb].
float fadeSegment(float y, vec2 a, vec2 b) {
  return (y > a.x && y <= b.x) ? mix(a.y, b.y, (y - a.x) / (b.x - a.x)) : 0.0;
}

// How much of the window's light falls on p: 0 to 1
// (`LightBeams.poolAt`). Each pane's pool: where p's light came in across
// the window, inside the pane. A pixel is in a pool or not: its soft edges
// are dithered (a 4 x 4 ordered dither on p's pixel), as a pixel artist
// would draw them.
float beamAt(vec2 p) {
  // SkSL only indexes arrays with constants or loop counters.
  vec4 f0 = uBeamFade[0];
  vec4 f1 = uBeamFade[1];
  vec4 f2 = uBeamFade[2];
  float fade = fadeSegment(p.y, f0.xy, f0.zw) + fadeSegment(p.y, f0.zw, f1.xy) +
               fadeSegment(p.y, f1.xy, f1.zw) + fadeSegment(p.y, f1.zw, f2.xy);
  float threshold = ditherAt(p);
  float x = p.x - uBeamShape.x * (p.y - uBeam.w);
  float sum = 0.0;
  for (int i = 0; i < 8; i++) {
    if (float(i) >= uBeamFrom.w) break;
    vec4 b = uBeams[i];
    float inside = b.y - abs(x - b.x);
    float cover = clamp(inside / uBeamShape.y + 0.5, 0.0, 1.0) * fade;
    if (cover > threshold) sum += b.z;
  }
  return clamp(sum, 0.0, 1.0);
}

// Palette color [index] stepped [shift] steps along its ramp.
vec3 rampColor(float index, float shift) {
  float rows = 2.0 * uRampShape.x + 1.0;
  vec2 at = vec2((index + 0.5) / uRampShape.z,
                 (uRampShape.x + shift + 0.5) / rows);
  return texture(uRamps, at).rgb;
}

void main() {
  vec2 pixel = floor(FlutterFragCoord().xy);
  // Where to read the maps, where the pixel is in the jar, and how much of
  // the depth map's haze it takes.
  vec2 uv = (pixel + 0.5) / uFrame.xy;
  vec2 p = uFrame.zw + pixel + 0.5;
  float hazeScale = 1.0;
  vec2 lightAt = p;
  if (uBatch.z > 0.0) {
    // Whole numbers over whole numbers, half a pixel in: a GPU's quick
    // division can come out a hair under a whole answer (66 / 66 as
    // 0.9999999), which floors a row or a slot short, off its cell.
    float slot = floor((pixel.x + 0.5) / uBatch.x);
    vec2 local = vec2(pixel.x - slot * uBatch.x, pixel.y);
    vec4 s = vec4(0.0);
    // SkSL only indexes arrays with constants or loop counters.
    for (int i = 0; i < 48; i++) {
      if (float(i) == slot) {
        s = uSlots[i];
        break;
      }
    }
    float row = floor((s.x + 0.5) / uBatch.w);
    vec2 cell = vec2(s.x - row * uBatch.w, row) * uBatch.xy;
    uv = (cell + local + 0.5) / uSheet.xy;
    p = s.yz + local + 0.5;
    lightAt = uSheet.z < 0.0 ? p : vec2(p.x, s.z + uSheet.z - 0.5);
    hazeScale = s.w;
  }

  vec4 albedo = texture(uAlbedo, uv);
  if (albedo.a == 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float index = floor(albedo.r * 255.0 + 0.5);
  vec3 painted = rampColor(index, 0.0);
  vec4 map = texture(uNormal, uv);
  float response = map.b;
  if (response == 0.0) {
    fragColor = vec4(painted, 1.0);
    return;
  }
  float shade = texture(uOcclusion, uv).r * uRampShape.w;
  float haze = texture(uDepth, uv).r * hazeScale * uHazeTint.w;

  vec2 nxy = map.rg * 2.0 - 1.0;
  vec3 n = vec3(nxy, sqrt(max(0.0, 1.0 - dot(nxy, nxy))));

  vec3 toSun = uSunPos.xyz - vec3(p, 0.0);
  float sunDist = length(toSun.xy);
  float diffuse = max(dot(n, normalize(toSun)), 0.0);
  float fall = 1.0 / (1.0 + (sunDist / uSunPos.w) * (sunDist / uSunPos.w));
  vec3 light = uAmbient.rgb + uSun.rgb * diffuse * fall;

  float edge = pow(clamp(1.0 - n.z, 0.0, 1.0), uAmbient.w);
  light += uRim.rgb * edge * max(-n.y, 0.0);

  // The tree's leaves shade the pools where they fall on this pixel.
  float inPool = beamAt(lightAt);
  if (inPool > 0.0) inPool *= 1.0 - uBreeze.y * leafAt(p);
  float pool = inPool * max(dot(n, uBeamFrom.xyz), 0.0);
  light += uBeam.rgb * pool;
  // In a pool, edges turned up toward the window catch it: a rim of sun.
  float poolRim = inPool * edge * max(-n.y, 0.0) * uBeamShape.w;

  light = clamp(light / uSun.w, uRim.w, uLightShape.x);
  float bright = dot(light, vec3(0.2126, 0.7152, 0.0722));
  vec3 tint = 1.0 + (light / bright - 1.0) * (uRampShape.y * response);
  tint = mix(tint, uHazeTint.xyz, haze);
  float lum = dot(painted, vec3(0.2126, 0.7152, 0.0722));
  float hazeSteps = haze * (uHazeShape.x + uHazeShape.y * (uHazeShape.z - lum));
  // The window's pools step everything they fall on up the same, past the
  // light's range and whatever the surface's response: sunlight on the
  // floor is a big change, not shading.
  float steps = ((bright - 1.0) * uLightShape.y * response +
                 pool * uBeamShape.z + poolRim - shade) *
                    (1.0 - haze * uHazeShape.w) + hazeSteps +
                rustleAt(p, index);

  float shift = clamp(floor(steps + 0.5), -uRampShape.x, uRampShape.x);
  vec3 rgb = rampColor(index, shift);
  fragColor = vec4(clamp(rgb * tint, 0.0, 1.0), 1.0);
}
