// Cinematic morning sunrise for Khush (v4.10.1 — horizon fix).
// A real-time GPU dawn scene rendered full-screen behind the
// center liquid orb — warm, uplifting morning light, never a
// flat pale peach, never a static cutout.
//
// v4.9 BUG (fixed here): the mountain mask was INVERTED — it
// painted mountain ABOVE the ridge line, so the whole top of
// the screen was solid dark purple, and the ridge function
// (|sin|^0.8) made sharp V-shaped cartoon triangles; the halo
// reached 0.45 of screen height at 0.55 intensity, so the sun
// was a giant hard yellow blob behind the quote. This version:
//   * mountains are painted BELOW the ridge line only, as
//     gentle low-amplitude fbm rolling hills (horizon y
//     0.34–0.38, behind the bottom half of the orb, never
//     below the weather pill or over the humidity text);
//   * the sun is a small distant disc (radius 0.04 of screen
//     width) in the valley at y ~0.35, with an ultra-soft
//     exp(-dist * 4.0) halo and delicate rays fanning UPWARD
//     only, behind the orb;
//   * the sky is warm dawn (#6B4E71 -> #B56E7A -> #F2A679 ->
//     #FAD2A8), the mountain bases dissolve into golden-peach
//     morning mist (#F7C5A8 -> #FDE4D2) with zero hard cutoffs;
//   * birds are tiny (10–14 px) and high in the sky (y 0.16–0.24).
//
// Uniforms (set from KhushSunrise, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started.
//
// Layers, bottom to top:
//   1. Warm dawn sky: soft lavender-rose (#6B4E71) at the top
//      -> dusty rose (#B56E7A) -> warm apricot-gold (#F2A679)
//      -> glowing golden horizon light (#FAD2A8) -> soft
//      golden-peach mist (#F7C5A8) -> creamy peach (#FDE4D2)
//      at the bottom, so frosted glass cards and dark text
//      stay readable.
//   2. Ultra-soft sun halo + delicate upward sunbeams.
//   3. Two layered distant rolling ridges: far ridge in hazy
//      mauve-rose, near ridge in deeper mauve-rose, both with
//      a wide central valley dip where the sun sits, fading
//      into mist below the ridge line.
//   4. The small distant rising sun: a glowing disc nestled in
//      the valley between the ridges, with a subtle vertical
//      bob and a warm breathing glow.
//   5. Morning mist: a smoothstep vertical gradient dissolving
//      the mountain bases into creamy peach — zero hard cutoff.
//   6. Golden morning dust motes: two slow parallax layers of
//      tiny glowing specks drifting upward through the light.
//   7. Distant birds: a flock of 5 tiny, softly blurred
//      wing-flapping silhouettes (#3D2B42) gliding high in the
//      upper sky in a continuous loop.
//
// Performance: the scene is built from cheap closed-form math
// (a few sines, one 2-octave fbm for the mist, two hash-cell
// mote layers, five tiny bird shapes) — no ray marching, no
// heavy per-pixel loops — so it runs at full speed on a
// mid-range Android phone.
//
// Note on smoothstep: all ramps use the explicit
// (1.0 - smoothstep(lo, hi, x)) form — reversed edges are
// undefined behaviour in GLSL, so no edge0 > edge1 calls.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;

out vec4 fragColor;

// ---- hashing / value noise (mist wobble + ridge wobble) ----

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

float fbm2(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 2; i++) {
    v += a * vnoise(p);
    p = p * 2.03 + vec2(17.3, 9.1);
    a *= 0.5;
  }
  return v;
}

// ---- one mountain ridge ----
//
// Ridge-top y for one distant range: gentle rolling hills from
// soft fbm — two slow undulations plus a touch of value noise,
// amplitude 0.04–0.07 of screen height, NEVER a sharp V.
// [base] is the mean horizon y (0.34–0.38: high up, behind the
// bottom half of the center orb, never below the weather pill),
// [amp] the rolling height, [seed] varies the phase and shape.
// A wide central valley dip drops the ridge near x = 0.5 so the
// small sun sits in the notch between the peaks.
float ridgeY(float x, float base, float amp, float seed) {
  float roll = 0.5 + 0.5 * sin(x * 6.28318 + seed);
  roll = roll * 0.65 + 0.35 * vnoise(vec2(x * 2.5 + seed, seed * 1.7));
  float dip = exp(-pow((x - 0.5) / 0.20, 2.0));
  return base - amp * roll + 0.035 * dip;
}

// ---- one slow parallax layer of golden dust motes ----
//
// [scale] is cells across the screen height (square cells in
// screen space); [speed] is cells per second of slow upward
// drift; [density] is the fraction of cells holding a mote;
// [size] is the mote core radius in cell units. Each mote
// twinkles with its own phase and fades near the screen edges
// so nothing pops in or out.
vec3 moteLayer(vec2 sp, vec2 uv, float scale, float speed,
               float density, float size, float t) {
  vec2 g = sp * scale + vec2(t * speed * 0.3, t * speed);
  vec2 id = floor(g);
  vec2 f = fract(g);
  float h = hash21(id);
  if (h > density) return vec3(0.0);
  vec2 pos = vec2(hash21(id + 11.1), hash21(id + 23.7)) * 0.7 + 0.15;
  float d = length(f - pos);
  float tw = 0.4 + 0.6 * (0.5 + 0.5 * sin(t * (1.0 + h * 2.0) + h * 40.0));
  float edge = smoothstep(0.0, 0.10, uv.y) *
      (1.0 - smoothstep(0.90, 1.0, uv.y)) *
      smoothstep(0.0, 0.03, uv.x) *
      (1.0 - smoothstep(0.97, 1.0, uv.x));
  float core = (1.0 - smoothstep(0.0, size, d)) * tw * edge;
  float halo = (1.0 - smoothstep(0.0, size * 3.0, d)) * 0.30 * tw * edge;
  return vec3(1.0, 0.82, 0.45) * (core + halo);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / uSize.y;
  // Square-pixel space: x in [0, aspect], y in [0, 1], so the
  // sun, the motes and the birds stay round on tall screens.
  vec2 sp = vec2(uv.x * aspect, uv.y);

  // 1. Warm dawn sky: soft lavender-rose at the top, dusty
  // rose, warm apricot-gold, glowing golden horizon light,
  // then soft golden-peach mist and creamy peach toward the
  // bottom — uplifting morning light, never dark muddy purple.
  vec3 col = mix(vec3(0.420, 0.306, 0.443), vec3(0.710, 0.431, 0.478),
                 smoothstep(0.00, 0.18, uv.y));
  col = mix(col, vec3(0.949, 0.651, 0.475), smoothstep(0.18, 0.34, uv.y));
  col = mix(col, vec3(0.980, 0.824, 0.659), smoothstep(0.34, 0.46, uv.y));
  col = mix(col, vec3(0.969, 0.773, 0.659), smoothstep(0.46, 0.64, uv.y));
  col = mix(col, vec3(0.992, 0.894, 0.824), smoothstep(0.64, 1.0, uv.y));

  // Sun position: a small distant sun nestled in the valley
  // between the ridges (y ~0.35), with a slow vertical bob and
  // a warm breathing glow. Its radius is 0.04 of screen width,
  // so it reads as far away — never a giant hard circle.
  float breathe = 0.85 + 0.15 * sin(uTime * 0.8);
  vec2 sunC = vec2(0.5 * aspect, 0.35 + 0.006 * sin(uTime * 0.12));
  vec2 dSun = sp - sunC;
  float rSun = length(dSun);
  float rDisc = 0.04 * aspect;

  // 2. Ultra-soft sun halo + delicate upward sunbeams. The
  // halo is exp(-dist * 4.0) with dist in screen-width units —
  // wide and soft, no hard edge — and the rays fan gently
  // UPWARD into the sky behind the center liquid orb only
  // (they never spill down over the quote or the buttons).
  // Drawn before the mountains, so the ridges occlude their
  // lower ends naturally.
  float distW = rSun / aspect;
  col += vec3(1.0, 0.78, 0.48) * exp(-distW * 4.0) * 0.45 * breathe;
  float ang = atan(dSun.y, dSun.x);
  float rays = pow(0.5 + 0.5 * sin(ang * 6.0 + uTime * 0.05), 3.0);
  float up = 1.0 - smoothstep(-0.02, 0.06, dSun.y);
  float rayFall = 1.0 - smoothstep(0.03, 0.24, rSun);
  col += vec3(1.0, 0.88, 0.66) * rays * rayFall * up * 0.14;

  // 3a. Far rolling ridge (hazy mauve-rose): painted BELOW
  // the ridge line only — the sky stays above it — and faded
  // out within 0.08 below the ridge, so the range is a soft
  // distant band, never a solid block. Horizon y ~0.35.
  float farR = ridgeY(uv.x, 0.35, 0.045, 3.1);
  float farM = smoothstep(farR, farR + 0.004, uv.y);
  float farFade = 1.0 - smoothstep(0.0, 0.08, uv.y - farR);
  vec3 farCol = mix(vec3(0.600, 0.470, 0.540), vec3(0.560, 0.430, 0.500),
                    smoothstep(farR, farR + 0.06, uv.y));
  col = mix(col, farCol, farM * farFade * 0.95);

  // 4. The small distant sun disc, glowing in the valley
  // between the far ridges — drawn after the far ridge so it
  // sits in the notch, before the near ridge so the near
  // peaks frame it. The disc is small and soft-edged.
  float disc = 1.0 - smoothstep(rDisc * 0.85, rDisc, rSun);
  vec3 sunCol = mix(vec3(1.0, 0.970, 0.880), vec3(1.0, 0.850, 0.550),
                    smoothstep(0.0, rDisc, rSun));
  col = mix(col, sunCol, disc);

  // 3b. Near rolling ridge (deeper mauve-rose): same soft
  // rolling shape, peaks shifted so the two ridges never
  // align. Horizon y ~0.37 — still high, behind the orb.
  float nearR = ridgeY(uv.x, 0.37, 0.055, 7.7);
  float nearM = smoothstep(nearR, nearR + 0.004, uv.y);
  float nearFade = 1.0 - smoothstep(0.0, 0.08, uv.y - nearR);
  vec3 nearCol = mix(vec3(0.500, 0.380, 0.460), vec3(0.450, 0.330, 0.410),
                     smoothstep(nearR, nearR + 0.06, uv.y));
  col = mix(col, nearCol, nearM * nearFade * 0.95);

  // 5. Morning mist: a smoothstep vertical gradient that
  // dissolves the mountain bases into soft golden-peach mist
  // (#F7C5A8 -> #FDE4D2) — the mountains melt into the lower
  // creamy-peach background with zero hard cutoff lines, so
  // the humidity text and the quote sit on calm light peach.
  float mist = smoothstep(0.35, 0.45, uv.y);
  float mistWisp = fbm2(vec2(uv.x * 4.0 + uTime * 0.012, uv.y * 9.0));
  vec3 mistCol = mix(vec3(0.969, 0.773, 0.659), vec3(0.992, 0.894, 0.824),
                     smoothstep(0.45, 1.0, uv.y));
  col = mix(col, mistCol, mist * (0.65 + 0.25 * mistWisp));

  // 6. Golden morning dust motes drifting upward through the
  // light: far (tiny, slow, dense) and near (bigger, slower).
  col += moteLayer(sp, uv, 22.0, 0.10, 0.08, 0.035, uTime);
  col += moteLayer(sp, uv, 12.0, 0.06, 0.05, 0.05, uTime);

  // 7. Distant birds: 5 tiny, softly blurred wing-flapping
  // silhouettes (#3D2B42) gliding high in the upper sky
  // (y 0.16–0.24), 10–14 px wide so they read as far away,
  // in a continuous loop — each bird enters at the left edge,
  // rises slightly as it crosses, and exits at the right.
  float birdMask = 0.0;
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    float speed = 0.014 + 0.003 * fi;
    float prog = fract(uTime * speed + fi * 0.23);
    float bx = -0.08 + prog * 1.16;
    float by = 0.19 + 0.04 * fract(fi * 0.61) - prog * 0.03;
    float size = 0.0035 + 0.0015 * fract(fi * 0.43);
    float flap = sin(uTime * 6.28318 * (1.8 + 0.3 * fi) + fi * 2.0);
    vec2 p = vec2((sp.x - bx * aspect) / size, (sp.y - by) / size);
    // Two wing arcs meeting at the body: the tips rise with the
    // flap (negative y is up), so the silhouette flaps. The
    // wider smoothstep keeps the tiny birds softly blurred.
    float wingY = -flap * 0.45 * (1.0 - abs(p.x));
    float wingD = abs(p.y - wingY);
    float wing = (1.0 - smoothstep(0.0, 0.18, wingD)) *
        (1.0 - smoothstep(0.85, 1.0, abs(p.x)));
    float body = 1.0 - smoothstep(0.0, 0.28, length(p - vec2(0.06, 0.0)));
    birdMask = max(birdMask, max(wing, body));
  }
  col = mix(col, vec3(0.239, 0.169, 0.259), birdMask * 0.70);

  fragColor = vec4(col, 1.0);
}
