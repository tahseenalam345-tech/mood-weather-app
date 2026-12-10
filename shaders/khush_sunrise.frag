// Golden Misty Meadow Sunrise for Khush (v4.11 — full scene
// replacement, the v4.10.1 mountain scene is gone).
//
// A real-time GPU dawn scene rendered full-screen behind the
// center liquid orb — dreamy, photorealistic morning light over
// a misty meadow, never a flat peach, never a static cutout,
// never a sharp cartoon triangle.
//
// Layers, bottom to top:
//   1. Dawn sky: deep serene morning slate-blue (#2C4466) at the
//      top -> steel blue (#4E6E8E) -> warm golden-amber
//      (#E89B5A) -> radiant peach-gold (#FBD197) at the horizon.
//   2. Radiant rising sun (x ~0.28, y ~0.34): a small, intensely
//      luminous white-gold disc (#FFFDF5) with an ultra-soft,
//      wide exponential golden bloom (#FFAE52) that gently
//      pulses, plus soft angled god rays streaming diagonally
//      across the sky and valley mist.
//   3. Drifting dawn clouds (upper 40%): soft, realistic layered
//      fbm clouds drifting slowly right across the upper-right
//      sky (uTime * 0.12), deep cool slate-blue interiors
//      (#3E5066) and warm glowing golden-orange edges catching
//      the rising sunlight.
//   4. Distant low hazy ridge (y ~0.36–0.48): a very low,
//      distant ridge line submerged in thick, glowing
//      golden-orange morning mist (fbm drifting left-to-right
//      with uTime * 0.20) so the valley looks bathed in warm,
//      living morning fog.
//   5. Gentle rolling meadow (y > 0.48): a softly out-of-focus
//      golden-olive slope (#6B5B3E -> #3D3626 -> #24211A) with
//      warm golden sunlight grazing the grass ridges.
//   6. Swaying trees (v4.11.1): natural jagged layered
//      evergreen pines and organic multi-tuft foliage along
//      the distant misty ridge and the foreground slope,
//      swaying in a light morning breeze (sin(uTime * 1.2)) —
//      hazy on the ridge, dark in front — plus wispy grass
//      blades along the ridge. Never round blobs on sticks.
//   7. Distant birds: 5 tiny, graceful wing-flapping
//      silhouettes gliding across the warm dawn sky near the
//      sunbeams in a continuous loop.
//
// The lower half is a DARK golden-olive meadow, so the Khush
// theme pairs this scene with warm-ivory text (#FFF9F0, drop
// shadows) and dark-tinted frosted glass (black 0.28 + 1px
// white 0.25 border) for the bottom pill and nav — see
// lib/theme/mood_theme.dart.
//
// Uniforms (set from KhushSunrise, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started.
//
// Performance: the scene is built from cheap closed-form math
// (three 2-octave fbm calls — clouds, mist, meadow — plus a few
// sines and four tiny procedural tree shapes) — no ray marching,
// no heavy per-pixel loops — so it runs at full speed on a
// mid-range Android phone.
//
// Note on smoothstep: all ramps use the explicit
// (1.0 - smoothstep(lo, hi, x)) form — reversed edges are
// undefined behaviour in GLSL, so no edge0 > edge1 calls.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;

out vec4 fragColor;

// ---- hashing / value noise (clouds + mist + meadow) ----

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

// ---- one pine silhouette (v4.11.1) ----
//
// A natural, jagged, layered evergreen pine: three stacked
// triangular tiers, each tier's edge broken up by value noise
// so no edge is a straight cartoon line. [q.x] in [-1, 1] across
// the tree width, [q.y] in [0, 1] from the base to the tip.
// [sway] bends the tree toward the tip (the breeze moves the
// top, not the base). [seed] decorrelates the noise between
// trees. The edge is wide and soft (atmospheric haze) so the
// pine never reads as a solid cutout behind the mood orbs.
float pine(vec2 q, float sway, float seed) {
  float x = q.x + sway * q.y;
  // Three tiers: within each tier the width grows from ~55% to
  // 100% of the tier's max, then steps back in at the next tier
  // boundary — the stacked-triangle pine silhouette.
  float tier = fract(q.y * 3.0);
  float w = (0.62 * (1.0 - q.y) + 0.06) * (0.55 + 0.45 * tier);
  // Jagged edge: noise breaks the straight triangle sides.
  w *= 0.82 + 0.36 * vnoise(vec2(q.y * 26.0 + seed, 7.0));
  float d = abs(x) - w;
  float shape = 1.0 - smoothstep(0.0, 0.10, d);
  // The silhouette exists only between base (q.y = 0) and tip
  // (q.y = 1) — without this the widening triangle would bleed
  // below the base.
  shape *= smoothstep(-0.02, 0.0, q.y) * (1.0 - smoothstep(1.0, 1.02, q.y));
  return shape;
}

// ---- one noise-lumped tuft ----
//
// A disc at (cx, cy) with radius r whose rim is broken up by
// angular value noise, so the outline is organic, never a
// perfect circle. Helper for [foliage].
float tuftBlob(float x, float y, float cx, float cy, float r, float seed) {
  vec2 d = vec2(x - cx, (y - cy) * 1.15);
  float ang = atan(d.y, d.x);
  float rr = r * (0.78 + 0.44 * vnoise(vec2(ang * 1.5 + seed, seed * 0.7)));
  float dist = length(d) - rr;
  return 1.0 - smoothstep(0.0, 0.10, dist);
}

// ---- one organic foliage silhouette (v4.11.1) ----
//
// NOT a lollipop: no round canopy on a stick. Three overlapping
// noise-lumped tufts cluster into one organic multi-tuft crown,
// with only a short trunk stub hidden inside the crown. Same
// coordinate space and sway convention as [pine].
float foliage(vec2 q, float sway, float seed) {
  float x = q.x + sway * q.y;
  float crown = 0.0;
  crown = max(crown, tuftBlob(x, q.y, -0.20, 0.60, 0.24, seed + 1.0));
  crown = max(crown, tuftBlob(x, q.y, 0.18, 0.70, 0.27, seed + 2.0));
  crown = max(crown, tuftBlob(x, q.y, 0.00, 0.82, 0.22, seed + 3.0));
  // Short trunk stub, hidden inside the crown — never a stick.
  float trunk = (1.0 - smoothstep(0.0, 0.035, abs(x))) *
      (1.0 - smoothstep(0.30, 0.50, q.y));
  float shape = max(crown, trunk * 0.8);
  // The silhouette exists only between base (q.y = 0) and top
  // (q.y = 1) — without this the trunk would bleed below the base.
  shape *= smoothstep(-0.02, 0.0, q.y) * (1.0 - smoothstep(1.0, 1.02, q.y));
  return shape;
}

// ---- wispy grass blades along the ridge (v4.11.1) ----
//
// Thin vertical blades rooted on the ridge line, each a
// different height (hashed per blade) and swaying in the
// breeze. They read as meadow grass catching the morning
// light — never solid shapes. [ridgeY] is the ridge line in
// uv.y; blades point upward from it into the mist.
float grassBlades(vec2 sp, float ridgeY) {
  float gx = sp.x * 260.0;
  float id = floor(gx);
  float fx = fract(gx);
  float h = hash21(vec2(id, 3.7));
  // Only ~1 blade in 3 cells, so the ridge is wispy, not a fence.
  if (h < 0.62) return 0.0;
  float bh = 0.006 + 0.016 * fract(h * 7.31);
  float sway = 0.004 * sin(uTime * 1.2 + h * 6.28318);
  float tip = ridgeY - bh;
  float blade = 1.0 - smoothstep(0.0, 0.16, abs(fx - 0.5 + sway * 8.0) * 2.0);
  float inY = smoothstep(tip, tip + 0.003, sp.y) *
      (1.0 - smoothstep(ridgeY - 0.001, ridgeY, sp.y));
  return blade * inY;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / uSize.y;
  // Square-pixel space: x in [0, aspect], y in [0, 1], so the
  // sun, the trees and the birds stay round on tall screens.
  vec2 sp = vec2(uv.x * aspect, uv.y);

  // 1. Dawn sky: deep serene morning slate-blue at the top,
  // steel blue, warm golden-amber, radiant peach-gold at the
  // horizon — uplifting morning light, never muddy purple.
  vec3 col = mix(vec3(0.173, 0.267, 0.400), vec3(0.306, 0.431, 0.557),
                 smoothstep(0.00, 0.14, uv.y));
  col = mix(col, vec3(0.910, 0.608, 0.353), smoothstep(0.14, 0.30, uv.y));
  col = mix(col, vec3(0.984, 0.820, 0.592), smoothstep(0.30, 0.40, uv.y));

  // Sun position: a small luminous sun in the upper-left sky
  // (x ~0.28, y ~0.34), with a slow vertical bob and a warm
  // breathing pulse. Its disc radius is ~0.028 in square-pixel
  // units (~48 px diameter on his phone) — far away, never a
  // giant hard circle.
  float breathe = 0.90 + 0.10 * sin(uTime * 0.7);
  vec2 sunUV = vec2(0.28, 0.34 + 0.004 * sin(uTime * 0.12));
  vec2 sunC = vec2(sunUV.x * aspect, sunUV.y);
  vec2 dSun = sp - sunC;
  float rSun = length(dSun);
  float rDisc = 0.028;

  // 2. Ultra-soft, wide exponential golden bloom (#FFAE52)
  // around the sun, gently pulsing — no hard edge — plus the
  // small intensely luminous white-gold disc (#FFFDF5).
  float distW = rSun / aspect;
  col += vec3(1.0, 0.682, 0.322) * exp(-distW * 3.0) * 0.55 * breathe;
  float disc = 1.0 - smoothstep(rDisc * 0.8, rDisc, rSun);
  vec3 sunCol = mix(vec3(1.0, 0.992, 0.961), vec3(1.0, 0.851, 0.541),
                    smoothstep(0.0, rDisc, rSun));
  col = mix(col, sunCol, disc);

  // Volumetric sunbeams: soft angled golden rays streaming
  // diagonally from the sun across the sky and valley mist —
  // stronger below the sun, where they cross the valley.
  float ang = atan(dSun.y, dSun.x);
  float rays = pow(0.5 + 0.5 * sin(ang * 5.0 + uTime * 0.05), 3.0);
  float rayFall = 1.0 - smoothstep(0.04, 0.38, rSun);
  float below = 0.35 + 0.65 * smoothstep(-0.05, 0.25, dSun.y);
  col += vec3(1.0, 0.82, 0.45) * rays * rayFall * below * 0.16;

  // 3. Drifting dawn clouds (upper 40%): two layered fbm
  // fields drifting slowly right across the upper-right sky,
  // deep cool slate-blue interiors (#3E5066) with warm glowing
  // golden-orange edges where the cloud thins and catches the
  // rising sunlight. The horizontal ramp keeps them denser on
  // the upper-right; they fade out toward the horizon.
  vec2 cloudUV = vec2(uv.x * 2.0 - uTime * 0.012, uv.y * 4.0);
  float cl = fbm2(cloudUV);
  float cl2 = fbm2(cloudUV * 1.7 + vec2(5.2, 1.3));
  float cmask = smoothstep(0.52, 0.74, cl) * 0.7 +
      smoothstep(0.55, 0.75, cl2) * 0.5;
  cmask = clamp(cmask, 0.0, 1.0);
  cmask *= 0.35 + 0.65 * smoothstep(0.20, 0.70, uv.x);
  cmask *= 1.0 - smoothstep(0.28, 0.42, uv.y);
  // Golden rim where the cloud thins (edges catch the sun).
  float rim = 1.0 - smoothstep(0.50, 0.72, cl);
  vec3 cloudCol = mix(vec3(0.243, 0.314, 0.400), vec3(1.0, 0.620, 0.280),
                      clamp(rim * 1.2, 0.0, 1.0));
  // Warm light pooling on the clouds near the sun.
  cloudCol = mix(cloudCol, vec3(1.0, 0.75, 0.45),
                 exp(-rSun * 2.5) * 0.35);
  col = mix(col, cloudCol, cmask * 0.85);

  // 4. Distant low hazy ridge (y ~0.36–0.48): a very low,
  // gentle ridge line, mostly dissolved in the mist below.
  // Its amplitude is tiny (0.03) — a distant haze, never a
  // mountain wall. v4.11.1 — the ridge is a soft distant
  // band, never a step: it fades in over 0.035 below the
  // ridge line and dissolves again within 0.08, so it melts
  // into the mist instead of cutting a hard brown line
  // behind the quote.
  float ridge = 0.44 - 0.03 * (0.5 + 0.5 * sin(uv.x * 9.42478 + 2.0)) -
      0.02 * vnoise(vec2(uv.x * 3.0 + 8.0, 4.0));
  float rmask = smoothstep(ridge, ridge + 0.035, uv.y) *
      (1.0 - smoothstep(ridge + 0.02, ridge + 0.08, uv.y));
  col = mix(col, vec3(0.320, 0.300, 0.240), rmask * 0.45);

  // 5. Gentle rolling meadow (y > 0.48): a softly out-of-focus
  // golden-olive slope (#6B5B3E -> #3D3626 -> #24211A), darkening
  // toward the bottom, with warm golden sunlight grazing the
  // grass ridges near the mist edge.
  float meadowMask = smoothstep(0.48, 0.52, uv.y);
  vec3 meadow = mix(vec3(0.420, 0.357, 0.243), vec3(0.239, 0.212, 0.149),
                    smoothstep(0.48, 0.78, uv.y));
  meadow = mix(meadow, vec3(0.141, 0.129, 0.102),
               smoothstep(0.78, 1.0, uv.y));
  float grass = vnoise(vec2(uv.x * 8.0, uv.y * 20.0));
  meadow += vec3(1.0, 0.72, 0.32) * grass * 0.10 *
      (1.0 - smoothstep(0.48, 0.62, uv.y));
  meadow += vec3(1.0, 0.68, 0.30) * exp(-(uv.y - 0.48) * 4.0) * 0.12;
  col = mix(col, meadow, meadowMask);

  // 6. Volumetric golden valley mist: a thick, glowing
  // golden-orange fbm layer (y ~0.34–0.62) drifting smoothly
  // left-to-right (uTime * 0.20 in domain units) so the valley
  // looks bathed in warm, living morning fog. It submerges the
  // ridge and the top of the meadow — zero hard cutoff lines.
  // v4.11.1 — thicker and denser around the ridge line: it
  // starts higher, reaches further down, and a second slower
  // layer adds depth, so the ridge dissolves into fog and no
  // hard horizontal edge survives anywhere across the width.
  float mistN = fbm2(vec2(uv.x * 3.0 - uTime * 0.06, uv.y * 5.0));
  float mistN2 = fbm2(vec2(uv.x * 5.0 - uTime * 0.09, uv.y * 8.0 + 3.0));
  float mistBand = smoothstep(0.32, 0.38, uv.y) *
      (1.0 - smoothstep(0.46, 0.68, uv.y));
  vec3 mistCol = vec3(1.0, 0.70, 0.36);
  col = mix(col, mistCol, mistBand * (0.50 + 0.30 * mistN + 0.15 * mistN2));

  // 7. Swaying trees (v4.11.1): natural jagged layered pines
  // and organic multi-tuft foliage — never round blobs on
  // sticks. The two on the distant misty ridge are small and
  // hazy (blended toward the mist); the two on the foreground
  // slope are larger and dark, but with wide soft edges and a
  // lower alpha so they never read as solid cartoon shapes
  // behind the mood orbs. Each sways gently in the morning
  // breeze (sin(uTime * 1.2)). Wispy grass blades root along
  // the ridge line. q.y is 0 at the tree base and 1 at the tip.
  {
    // Distant ridge pine (hazy): x 0.62, base y 0.465.
    vec2 q = vec2((sp.x - 0.62 * aspect) / 0.022, (0.465 - sp.y) / 0.05);
    float s = pine(q, 0.03 * sin(uTime * 1.2 + 1.0), 1.0);
    vec3 treeCol = mix(vec3(0.45, 0.38, 0.30), vec3(0.10, 0.09, 0.07), 0.5);
    col = mix(col, treeCol, s * 0.6);
  }
  {
    // Distant ridge foliage (hazy): x 0.78, base y 0.46.
    vec2 q = vec2((sp.x - 0.78 * aspect) / 0.03, (0.46 - sp.y) / 0.045);
    float s = foliage(q, 0.03 * sin(uTime * 1.2 + 2.4), 4.0);
    vec3 treeCol = mix(vec3(0.45, 0.38, 0.30), vec3(0.10, 0.09, 0.07), 0.5);
    col = mix(col, treeCol, s * 0.6);
  }
  {
    // Foreground pine (dark): x 0.12, base y 0.68.
    vec2 q = vec2((sp.x - 0.12 * aspect) / 0.05, (0.68 - sp.y) / 0.14);
    float s = pine(q, 0.03 * sin(uTime * 1.2 + 4.0), 7.0);
    col = mix(col, vec3(0.08, 0.07, 0.05), s * 0.8);
  }
  {
    // Foreground foliage (dark): x 0.88, base y 0.74.
    vec2 q = vec2((sp.x - 0.88 * aspect) / 0.06, (0.74 - sp.y) / 0.11);
    float s = foliage(q, 0.03 * sin(uTime * 1.2 + 5.5), 10.0);
    col = mix(col, vec3(0.08, 0.07, 0.05), s * 0.8);
  }
  {
    // Wispy grass blades along the ridge line, silhouetted
    // against the golden mist.
    float g = grassBlades(sp, ridge);
    col = mix(col, vec3(0.28, 0.25, 0.18), g * 0.35);
  }

  // 8. Distant birds: 5 tiny, gracefully wing-flapping
  // silhouettes (dark slate #2C3242) gliding across the warm
  // dawn sky near the sunbeams (y 0.16–0.24), 10–14 px wide so
  // they read as far away, in a continuous loop — each bird
  // enters at the left edge, rises slightly as it crosses, and
  // exits at the right.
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
  col = mix(col, vec3(0.173, 0.196, 0.259), birdMask * 0.70);

  fragColor = vec4(col, 1.0);
}
