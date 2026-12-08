// Deep Universe & Cosmos shader for the Thaka Hua (Tired / Night)
// atmosphere (v4.4). A real-time GPU night sky rendered full-screen
// behind the center liquid orb — never a flat colour, never a
// cartoon icon.
//
// Uniforms (set from CosmosNight, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started.
//
// Layers, bottom to top:
//   1. Deep obsidian cosmos gradient: pitch obsidian black
//      (#04040A) at the top/edges, deep midnight indigo-violet
//      (#120E24, #1E173B) glowing behind the center orb.
//   2. Subtle volumetric nebula dust: multi-octave fbm noise
//      drifting slowly with uTime — faint violet + cosmic-blue
//      clouds, never flat solid colours.
//   3. Multi-depth starfield: 3 parallax layers of procedural
//      pinpoint stars (crisp white, soft ice-blue, warm gold)
//      twinkling with organic sinusoidal phase offsets and
//      drifting microscopically — 100% procedural, zero icons.
//   4. Periodic shooting star every ~4.2 s: a glowing meteor
//      with a fading luminous plasma tail, streaking diagonally
//      across the upper sky.
//
// Note on smoothstep: all ramps use the explicit
// (1.0 - smoothstep(lo, hi, x)) form — reversed edges are
// undefined behaviour in GLSL, so no edge0 > edge1 calls.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;

out vec4 fragColor;

// ---- hashing / value noise (for the nebula fbm) ----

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

// ---- one parallax star layer ----
//
// [scale] is cells across the screen height (square cells in
// screen space); [drift] is cells per second (nearer layers drift
// faster — parallax); [density] is the fraction of cells holding
// a star; [size] is the star core radius in cell units.
vec3 starLayer(vec2 sp, float scale, float drift, float density,
               float size, float t) {
  vec2 g = sp * scale + vec2(t * drift, t * drift * 0.6);
  vec2 id = floor(g);
  vec2 f = fract(g);
  float h = hash21(id);
  if (h > density) return vec3(0.0);
  vec2 pos = vec2(hash21(id + 11.1), hash21(id + 23.7)) * 0.7 + 0.15;
  float d = length(f - pos);
  // Organic twinkle: each star has its own rate + phase.
  float tw = 0.55 + 0.45 * sin(t * (0.7 + h * 2.4) + h * 43.0);
  float core = (1.0 - smoothstep(0.0, size, d)) * tw;
  float halo = (1.0 - smoothstep(0.0, size * 3.0, d)) * 0.30 * tw;
  // Star temperature: crisp white / soft ice-blue / warm gold.
  float temp = hash21(id + 57.3);
  vec3 tint = temp < 0.55
      ? vec3(1.0, 1.0, 1.0)
      : (temp < 0.82 ? vec3(0.75, 0.83, 1.0) : vec3(1.0, 0.89, 0.70));
  return tint * (core + halo);
}

// ---- periodic shooting star (Toot'tay Taray) ----
//
// One streak per 4.2 s cycle, visible for the first 0.9 s: a
// sleek glowing head with a fading luminous plasma tail,
// streaking diagonally down-left across the upper sky.
float meteor(vec2 p, float aspect, float t) {
  float cycle = mod(t, 4.2);
  float dur = 0.9;
  if (cycle > dur) return 0.0;
  float u = cycle / dur;
  vec2 dir = normalize(vec2(-0.88, 0.47));
  vec2 head = vec2(aspect * 0.95, 0.05) + dir * (u * 1.15);
  vec2 rel = p - head;
  float along = dot(rel, dir);
  float perp = abs(dot(rel, vec2(-dir.y, dir.x)));
  // The tail trails behind the head and decays exponentially.
  float tail = exp(along * 7.0) * step(along, 0.0);
  float core = 1.0 - smoothstep(0.0, 0.010, perp);
  float halo = (1.0 - smoothstep(0.0, 0.06, perp)) * 0.45;
  float env = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.75, 1.0, u));
  return (core + halo) * tail * env;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / uSize.y;
  // Square-pixel space: x in [0, aspect], y in [0, 1], so stars
  // stay round on tall mobile screens.
  vec2 sp = vec2(uv.x * aspect, uv.y);

  // 1. Deep obsidian cosmos: pitch black (#04040A) at the
  // top/edges, deep midnight indigo-violet (#120E24) below, and a
  // soft #1E173B glow behind the center liquid orb.
  vec3 col = mix(vec3(0.016, 0.016, 0.039),
                 vec3(0.071, 0.055, 0.141), uv.y);
  float r = distance(sp, vec2(0.5 * aspect, 0.34));
  col += vec3(0.118, 0.090, 0.231) *
      (1.0 - smoothstep(0.0, 0.55, r)) * 0.55;

  // 2. Subtle volumetric nebula dust: multi-octave fbm drifting
  // slowly with time — faint violet + cosmic-blue clouds.
  vec2 np = sp * 1.6 + vec2(uTime * 0.004, uTime * 0.002);
  float n = fbm(np);
  float n2 = fbm(np * 2.3 + vec2(31.7, 11.2));
  float neb = smoothstep(0.55, 0.85, n) * 0.5;
  vec3 nebTint =
      mix(vec3(0.42, 0.36, 0.62), vec3(0.23, 0.36, 0.55), n2);
  col += nebTint * neb * 0.14;

  // 3. Multi-depth starfield: far (tiny, slow), mid, near
  // (bigger, faster drift). 100% procedural, zero icons.
  col += starLayer(sp, 90.0, 0.02, 0.10, 0.10, uTime);
  col += starLayer(sp, 55.0, 0.05, 0.08, 0.11, uTime);
  col += starLayer(sp, 32.0, 0.10, 0.06, 0.13, uTime);

  // 4. Periodic shooting star across the upper sky.
  float m = meteor(sp, aspect, uTime);
  col += vec3(0.85, 0.92, 1.0) * m;

  fragColor = vec4(col, 1.0);
}
