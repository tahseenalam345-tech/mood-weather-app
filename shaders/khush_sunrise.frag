// Cinematic morning sunrise for Khush (v4.12.1 — definition pass).
// A real-time GPU dawn scene rendered full-screen behind the
// center liquid orb — every key element clearly visible, never
// washed out, never a flat solid peach.
//
// v4.12.1 changes (the v4.10.1 scene was too soft/washed out):
//   * the sun is now a clearly visible radiant golden-white
//     disc (radius 0.045 of screen width) at x = 0.25, y = 0.28
//     with a strong halo and DISTINCT bright golden god rays
//     fanning diagonally across the sky and behind the orb —
//     the sunlight is unmistakable;
//   * the two flat brown sine-wave ridges are replaced by 2–3
//     overlapping TEXTURED mountain silhouettes (multi-octave
//     jagged fbm ridge noise) in deep misty purple-mauve
//     (#5D4766 -> #85637A) along y = 0.34–0.42, with glowing
//     golden morning mist settled in the valley between them —
//     textured crests, never smooth waves, never cartoon
//     triangles;
//   * the lower 60% is no longer flat solid peach: rolling,
//     sun-dappled golden-amber and warm sage-olive meadow
//     hills (#D99B66 -> #B87D56 -> #8C5E47) with grass/terrain
//     texture and warm sunlight grazing the hilltops, while
//     dark charcoal text (#241B18) stays 100% crisp;
//   * the birds are 2.5x larger (18–24 px wingspan) with a
//     clear V-wing flapping animation — they read as birds,
//     not tiny dots.
//
// The mountains still sit high (horizon y 0.34–0.38, behind
// the bottom half of the center orb, NEVER below the weather
// pill or over the humidity text) and dissolve into golden
// mist below the ridge line — zero hard cutoff lines.
//
// Uniforms (set from KhushSunrise, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started.
//
// Layers, bottom to top:
//   1. Warm dawn sky: soft lavender-rose (#6B4E71) at the top
//      -> dusty rose (#B56E7A) -> warm apricot-gold (#F2A679)
//      -> glowing golden horizon light (#FAD2A8).
//   2. Radiant golden-white sun + strong halo + distinct
//      diagonal god rays + a wide diagonal sunbeam toward the
//      center orb.
//   3. Three layered textured mountain ridges (far/mid/near) in
//      deep misty purple-mauve, with glowing golden morning
//      mist settled in the valley between them.
//   4. Rolling sun-dappled meadow hills: golden-amber and warm
//      sage-olive (#D99B66 -> #B87D56 -> #8C5E47) with
//      grass/terrain texture and sunlit hilltops.
//   5. Golden morning dust motes: two slow parallax layers of
//      tiny glowing specks drifting upward through the light.
//   6. Large graceful birds: a flock of 6 V-wing flapping
//      silhouettes (#3D2B42) gliding high in the upper sky in a
//      continuous loop.
//
// Performance: the scene is built from cheap closed-form math
// (a few sines, one 2-octave fbm for the mist, one 3-octave
// ridged fbm for the mountains, two hash-cell mote layers, six
// bird shapes) — no ray marching, no heavy per-pixel loops —
// so it runs at full speed on a mid-range Android phone.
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

// ---- ridged multifractal (textured mountain crests) ----
//
// Three octaves of ridged noise: each octave folds the value
// noise into sharp crests (1 - |2n - 1|, squared so the peaks
// stay narrow) — the result reads as textured rock, never a
// smooth sine wave and never a V-shaped cartoon triangle.
// Returns roughly 0..0.9.
float ridgeFbm(float x, float seed) {
  float v = 0.0;
  float a = 0.5;
  float f = 1.0;
  for (int i = 0; i < 3; i++) {
    float n = vnoise(vec2(x * f * 2.2 + seed, seed * 1.3));
    float r = 1.0 - abs(2.0 * n - 1.0);
    v += a * r * r;
    f *= 2.13;
    a *= 0.5;
  }
  return v;
}

// ---- one textured mountain ridge ----
//
// Ridge-top y for one distant range: jagged multi-octave
// crests, amplitude 0.04–0.07 of screen height. [base] is the
// mean horizon y (0.34–0.38: high up, behind the bottom half
// of the center orb, never below the weather pill), [amp] the
// crest height, [seed] varies the phase and shape.
float ridgeY(float x, float base, float amp, float seed) {
  return base - amp * ridgeFbm(x, seed);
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
  // rose, warm apricot-gold, glowing golden horizon light —
  // uplifting morning light, never dark muddy purple.
  vec3 col = mix(vec3(0.420, 0.306, 0.443), vec3(0.710, 0.431, 0.478),
                 smoothstep(0.00, 0.18, uv.y));
  col = mix(col, vec3(0.949, 0.651, 0.475), smoothstep(0.18, 0.34, uv.y));
  col = mix(col, vec3(0.980, 0.824, 0.659), smoothstep(0.34, 0.46, uv.y));

  // Sun position: upper-left / center-left sky (x = 0.25,
  // y = 0.28), clearly visible and radiant — no longer a
  // small washed-out disc hiding in a valley. Radius 0.045
  // of screen width, with a slow vertical bob and a warm
  // breathing glow.
  float breathe = 0.85 + 0.15 * sin(uTime * 0.8);
  vec2 sunC = vec2(0.25 * aspect, 0.28 + 0.006 * sin(uTime * 0.12));
  vec2 dSun = sp - sunC;
  float rSun = length(dSun);
  float rDisc = 0.045 * aspect;

  // 2. Strong sun halo + DISTINCT bright golden god rays.
  // The halo is exp(-dist * 3.0) with dist in screen-width
  // units — wide, warm and unmistakable — and the rays are
  // sharp angular bands fanning diagonally across the sky and
  // behind the center liquid orb, plus one wide diagonal
  // sunbeam streaming from the sun toward the orb. Drawn
  // before the mountains, so the ridges occlude their lower
  // ends naturally.
  float distW = rSun / aspect;
  col += vec3(1.0, 0.82, 0.50) * exp(-distW * 3.0) * 0.70 * breathe;
  col += vec3(1.0, 0.85, 0.55) * exp(-distW * 2.0) * 0.25 * breathe;
  float ang = atan(dSun.y, dSun.x);
  float rays = pow(0.5 + 0.5 * sin(ang * 7.0 + uTime * 0.05), 4.0);
  float rayFall = 1.0 - smoothstep(0.05, 0.55, rSun);
  col += vec3(1.0, 0.86, 0.55) * rays * rayFall * 0.30;
  // Wide diagonal beam toward the center orb (down-right).
  vec2 beamDir = normalize(vec2(0.75, 0.55));
  float beam = pow(max(0.0, dot(normalize(dSun + 1e-5), beamDir)), 8.0) *
      exp(-rSun * 2.0);
  col += vec3(1.0, 0.88, 0.60) * beam * 0.35;

  // The radiant golden-white sun disc itself: a bright core
  // fading to warm gold at the rim, soft-edged.
  float disc = 1.0 - smoothstep(rDisc * 0.85, rDisc, rSun);
  vec3 sunCol = mix(vec3(1.0, 0.985, 0.940), vec3(1.0, 0.840, 0.520),
                    smoothstep(0.0, rDisc, rSun));
  col = mix(col, sunCol, disc);

  // 3a. Far textured ridge (misty purple-mauve #85637A):
  // painted BELOW the ridge line only — the sky stays above
  // it — and faded out within 0.06 below the ridge, so the
  // range is a soft distant band, never a solid block.
  // Horizon y ~0.34.
  float farR = ridgeY(uv.x, 0.34, 0.040, 3.1);
  float farM = smoothstep(farR, farR + 0.004, uv.y);
  float farFade = 1.0 - smoothstep(0.0, 0.06, uv.y - farR);
  vec3 farCol = vec3(0.522, 0.388, 0.478);
  farCol *= 0.88 + 0.24 * fbm2(vec2(sp.x * 5.0, sp.y * 12.0));
  col = mix(col, farCol, farM * farFade * 0.95);

  // 3b. Glowing golden morning mist settled in the valley
  // between the far and mid ridges — warm light pooling in
  // the dip, drifting slowly left to right.
  float valleyMist = smoothstep(0.35, 0.40, uv.y) *
      (1.0 - smoothstep(0.44, 0.52, uv.y));
  float valleyWisp = fbm2(vec2(uv.x * 3.0 - uTime * 0.015, uv.y * 8.0));
  col = mix(col, vec3(0.980, 0.824, 0.659),
            valleyMist * (0.35 + 0.35 * valleyWisp));

  // 3c. Mid textured ridge (mid purple-mauve): same jagged
  // crest shape, peaks shifted so the ridges never align.
  // Horizon y ~0.37.
  float midR = ridgeY(uv.x, 0.37, 0.052, 7.7);
  float midM = smoothstep(midR, midR + 0.004, uv.y);
  float midFade = 1.0 - smoothstep(0.0, 0.06, uv.y - midR);
  vec3 midCol = vec3(0.431, 0.329, 0.408);
  midCol *= 0.88 + 0.24 * fbm2(vec2(sp.x * 6.0 + 4.0, sp.y * 14.0));
  col = mix(col, midCol, midM * midFade * 0.95);

  // 3d. Near textured ridge (deep misty purple-mauve
  // #5D4766): the closest range, still high — horizon y
  // ~0.38, its base dissolving into golden mist well above
  // the weather pill.
  float nearR = ridgeY(uv.x, 0.38, 0.058, 12.3);
  float nearM = smoothstep(nearR, nearR + 0.004, uv.y);
  float nearFade = 1.0 - smoothstep(0.0, 0.06, uv.y - nearR);
  vec3 nearCol = vec3(0.365, 0.278, 0.400);
  nearCol *= 0.88 + 0.24 * fbm2(vec2(sp.x * 7.0 + 9.0, sp.y * 16.0));
  col = mix(col, nearCol, nearM * nearFade * 0.95);

  // 3e. Morning mist dissolving the mountain bases into the
  // meadow: a smoothstep vertical gradient with fbm wisp, so
  // the ridges melt into golden light with zero hard cutoff
  // lines before the meadow hills begin.
  float mist = smoothstep(0.40, 0.48, uv.y);
  float mistWisp = fbm2(vec2(uv.x * 4.0 + uTime * 0.012, uv.y * 9.0));
  vec3 mistCol = vec3(0.980, 0.824, 0.659);
  col = mix(col, mistCol, mist * (0.45 + 0.25 * mistWisp) *
      (1.0 - smoothstep(0.50, 0.62, uv.y)));

  // 4. Rolling sun-dappled meadow hills (no flat solid peach):
  // two overlapping hill bands in golden-amber and warm
  // sage-olive (#D99B66 -> #B87D56 -> #8C5E47) with
  // grass/terrain texture and warm sunlight grazing the
  // hilltops. The darkest shade lives only in shaded creases,
  // so dark charcoal text stays crisp over the meadow.
  float hill1R = ridgeY(uv.x, 0.52, 0.050, 21.5);
  float hill1M = smoothstep(hill1R, hill1R + 0.006, uv.y);
  vec3 hill1Col = mix(vec3(0.851, 0.608, 0.400),
                      vec3(0.722, 0.490, 0.337),
                      smoothstep(hill1R, hill1R + 0.10, uv.y));
  float grass1 = vnoise(sp * vec2(9.0, 26.0));
  hill1Col *= 0.90 + 0.20 * grass1;
  // Sunlight grazing the hilltop crest.
  float crest1 = (1.0 - smoothstep(0.0, 0.035, uv.y - hill1R)) * hill1M;
  hill1Col += vec3(1.0, 0.85, 0.60) * crest1 * 0.16;
  col = mix(col, hill1Col, hill1M);

  float hill2R = ridgeY(uv.x, 0.66, 0.060, 33.9);
  float hill2M = smoothstep(hill2R, hill2R + 0.006, uv.y);
  vec3 hill2Col = mix(vec3(0.722, 0.490, 0.337),
                      vec3(0.549, 0.369, 0.278),
                      smoothstep(hill2R, hill2R + 0.12, uv.y));
  float grass2 = vnoise(sp * vec2(11.0, 30.0) + 5.0);
  hill2Col *= 0.90 + 0.20 * grass2;
  float crest2 = (1.0 - smoothstep(0.0, 0.035, uv.y - hill2R)) * hill2M;
  hill2Col += vec3(1.0, 0.85, 0.60) * crest2 * 0.14;
  // Warm light falling off from the sun across the meadow.
  float sunLight = exp(-distance(sp, sunC) * 1.2);
  hill2Col += vec3(1.0, 0.85, 0.60) * sunLight * 0.10;
  col = mix(col, hill2Col, hill2M);

  // 5. Golden morning dust motes drifting upward through the
  // light: far (tiny, slow, dense) and near (bigger, slower).
  col += moteLayer(sp, uv, 22.0, 0.10, 0.08, 0.035, uTime);
  col += moteLayer(sp, uv, 12.0, 0.06, 0.05, 0.05, uTime);

  // 6. Large graceful birds: 6 V-wing flapping silhouettes
  // (#3D2B42) gliding high in the upper sky (y 0.16–0.24),
  // 2.5x larger than before (18–24 px wingspan) with a clear
  // deep V-wing flap, in a continuous loop — each bird enters
  // at the left edge, rises slightly as it crosses, and exits
  // at the right.
  float birdMask = 0.0;
  for (int i = 0; i < 6; i++) {
    float fi = float(i);
    float speed = 0.014 + 0.003 * fi;
    float prog = fract(uTime * speed + fi * 0.19);
    float bx = -0.10 + prog * 1.20;
    float by = 0.19 + 0.04 * fract(fi * 0.61) - prog * 0.03;
    float size = 0.0088 + 0.0037 * fract(fi * 0.43);
    float flap = sin(uTime * 6.28318 * (1.8 + 0.3 * fi) + fi * 2.0);
    vec2 p = vec2((sp.x - bx * aspect) / size, (sp.y - by) / size);
    // Two wing arcs meeting at the body in a deep V: the tips
    // rise high with the flap (negative y is up), so the
    // silhouette reads as a flapping bird, not a dot. The
    // narrow smoothstep keeps the wings crisp and visible.
    float wingY = -flap * 0.70 * (1.0 - abs(p.x));
    float wingD = abs(p.y - wingY);
    float wing = (1.0 - smoothstep(0.0, 0.12, wingD)) *
        (1.0 - smoothstep(0.85, 1.0, abs(p.x)));
    float body = 1.0 - smoothstep(0.0, 0.30, length(p - vec2(0.06, 0.0)));
    birdMask = max(birdMask, max(wing, body));
  }
  col = mix(col, vec3(0.239, 0.169, 0.259), birdMask * 0.75);

  fragColor = vec4(col, 1.0);
}
