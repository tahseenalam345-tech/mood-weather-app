// Dramatic dark volcanic storm for Ghussa (v4.5). A real-time GPU
// storm sky rendered full-screen behind the center liquid orb —
// never a flat pastel, never a static flame cutout.
//
// Uniforms (set from GhussaStorm, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started.
//
// Layers, bottom to top:
//   1. Dark smoldering storm background: deep crimson-charcoal
//      (#140709 at the top/edges -> #2B0C10 -> #591618 glowing
//      behind the center liquid orb).
//   2. Fast swirling storm wind & smoke: multi-octave fbm
//      turbulence in sheared, fast-moving coordinates
//      (uTime * 1.8) — dark-crimson/ash clouds sweeping
//      diagonally across the screen, so the storm feels alive.
//   3. Volumetric molten fire glow rising from the bottom edge:
//      a licking, uneven band whose top edge dances with fast
//      fbm, glowing gold at the very bottom — it rises behind
//      the solid frosted-glass bottom nav, never over the icons.
//   4. Procedural embers: two parallax layers of glowing
//      golden-orange sparks (smoothstep cores + halos) whipping
//      diagonally upward with the storm wind across the whole
//      screen — 100% procedural, zero static PNGs.
//
// Note on smoothstep: all ramps use the explicit
// (1.0 - smoothstep(lo, hi, x)) form — reversed edges are
// undefined behaviour in GLSL, so no edge0 > edge1 calls.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;

out vec4 fragColor;

// ---- hashing / value noise (for the smoke fbm) ----

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
      mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
      mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
      u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    v += a * vnoise(p);
    p = p * 2.03 + vec2(17.3, 9.1);
    a *= 0.5;
  }
  return v;
}

// ---- one parallax ember layer ----
//
// [scale] is cells across the screen height (square cells in
// screen space); [speed] is cells per second of diagonal drift
// (up-right with the storm wind); [density] is the fraction of
// cells holding an ember; [size] is the ember core radius in
// cell units. The whole cell field scrolls diagonally, so the
// embers whip upward across the screen; each ember flares and
// dims with its own sinusoidal phase as it burns.
vec3 emberLayer(vec2 sp, vec2 uv, float scale, float speed,
                float density, float size, float t) {
  vec2 g = sp * scale + vec2(-t * speed * 0.8, t * speed);
  vec2 id = floor(g);
  vec2 f = fract(g);
  float h = hash21(id);
  if (h > density) return vec3(0.0);
  vec2 pos = vec2(hash21(id + 11.1), hash21(id + 23.7)) * 0.7 + 0.15;
  float d = length(f - pos);
  // Flare and dim: each ember has its own rate + phase.
  float tw = 0.45 + 0.55 * sin(t * (2.0 + h * 4.0) + h * 40.0);
  // Embers burn out as they climb: fade near the top of the
  // screen, and fade at the left/right edges where cells pop
  // in and out of view.
  float edge = smoothstep(0.0, 0.18, uv.y) *
      smoothstep(0.0, 0.04, uv.x) *
      (1.0 - smoothstep(0.96, 1.0, uv.x));
  float core = (1.0 - smoothstep(0.0, size, d)) * tw * edge;
  float halo = (1.0 - smoothstep(0.0, size * 3.5, d)) * 0.35 * tw * edge;
  // Ember temperature: deep molten orange to bright gold.
  vec3 tint = mix(vec3(1.0, 0.42, 0.08), vec3(1.0, 0.78, 0.32),
                  hash21(id + 57.3));
  return tint * (core + halo);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / uSize.y;
  // Square-pixel space: x in [0, aspect], y in [0, 1], so embers
  // stay round on tall mobile screens.
  vec2 sp = vec2(uv.x * aspect, uv.y);

  // 1. Dark smoldering storm: pitch crimson-charcoal (#140709)
  // at the top/edges, #2B0C10 below, and a soft #591618 glow
  // behind the center liquid orb.
  vec3 col = mix(vec3(0.078, 0.027, 0.035),
                 vec3(0.169, 0.047, 0.063), uv.y);
  float r = distance(sp, vec2(0.5 * aspect, 0.34));
  col += vec3(0.349, 0.086, 0.094) *
      (1.0 - smoothstep(0.0, 0.55, r)) * 0.6;

  // 2. Fast swirling storm wind & smoke: multi-octave fbm in
  // sheared, fast-moving coordinates (uTime * 1.8) — the smoke
  // sweeps diagonally, dark-crimson and ash, never flat.
  float wt = uTime * 1.8;
  vec2 wp = vec2(sp.x * 1.1 + sp.y * 0.55 - wt * 0.25,
                 sp.y * 2.4 + wt * 0.07);
  float smoke = fbm(wp);
  float smoke2 = fbm(wp * 2.1 + vec2(13.7, 7.3));
  float smokeAmt = smoothstep(0.45, 0.85, smoke);
  float smoke2Amt = smoothstep(0.5, 0.9, smoke2);
  col += vec3(0.10, 0.03, 0.03) * smokeAmt * 0.30;
  col += vec3(0.08, 0.06, 0.05) * smoke2Amt * 0.20;

  // 3. Volumetric molten fire glow rising from the bottom edge:
  // a licking, uneven band whose top edge dances with fast fbm
  // — deep red at its top, molten orange through the middle,
  // glowing gold at the very bottom.
  float flick = fbm(vec2(sp.x * 2.5, sp.y * 3.0 - uTime * 0.9));
  float fireH = 0.30 + 0.18 * flick;
  float fire = smoothstep(1.0 - fireH, 1.0, uv.y);
  vec3 fireCol = mix(vec3(0.85, 0.16, 0.05),
                     vec3(1.0, 0.55, 0.12), fire);
  fireCol = mix(fireCol, vec3(1.0, 0.80, 0.30),
                smoothstep(0.85, 1.0, uv.y) * 0.7);
  col += fireCol * fire * 0.55;

  // 4. Procedural embers whipping diagonally upward with the
  // wind: far (tiny, slow, dense) and near (bigger, faster).
  col += emberLayer(sp, uv, 26.0, 0.55, 0.10, 0.05, uTime);
  col += emberLayer(sp, uv, 15.0, 0.85, 0.06, 0.07, uTime);

  fragColor = vec4(col, 1.0);
}
