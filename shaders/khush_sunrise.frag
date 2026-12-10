// Cinematic morning sunrise for Khush (v4.9). A real-time GPU
// dawn scene rendered full-screen behind the center liquid orb —
// never a flat pale peach, never a static cutout.
//
// Uniforms (set from KhushSunrise, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started.
//
// Layers, bottom to top:
//   1. Multi-stop dawn sky: deep twilight-lavender (#2B2440) at
//      the top -> dusty rose (#6E476B) -> apricot-amber
//      (#D97B54) -> glowing golden horizon light (#FAD09E)
//      -> warm creamy bronze-peach (#E6B896) at the bottom, so
//      frosted glass cards and dark text stay readable.
//   2. Volumetric morning sunbeams: soft translucent
//      golden-white god rays radiating from the sun between the
//      peaks, plus a warm breathing halo around the sun.
//   3. Two layered distant mountains: far ridge in atmospheric
//      violet-taupe (#664863), near ridge in deeper
//      violet-taupe (#4A354F), both with a valley notch at the
//      centre where the sun rises, and soft morning valley mist
//      along their bases.
//   4. The rising morning sun: a glowing photorealistic disc
//      nestled in the valley between the peaks, with a subtle
//      vertical bob and a warm breathing glow.
//   5. Golden morning dust motes: two slow parallax layers of
//      tiny glowing specks drifting upward through the light.
//   6. Distant birds: a flock of 5 minimalist wing-flapping
//      silhouettes (#3D2B42) gliding diagonally across the sky
//      near the peaks in a continuous loop.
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
// Ridge-top y for one range: two peaks near x = 0.25 and
// x = 0.75 with a valley notch at the centre (x = 0.5) where
// the sun rises. [base] is the valley-floor y, [amp] the peak
// height, [phase] shifts the peaks sideways, [seed] varies the
// wobble and the asymmetry.
float ridgeY(float x, float base, float amp, float phase, float seed) {
  float peaks = pow(abs(sin(6.28318 * x + phase)), 0.8);
  float asym = 0.85 + 0.30 * sin(x * 5.3 + seed);
  float wob = vnoise(vec2(x * 3.0 + seed, seed)) * 0.30;
  return base - amp * peaks * asym * (0.85 + wob);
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

  // 1. Multi-stop dawn sky: twilight-lavender at the top,
  // dusty rose, apricot-amber, glowing golden horizon light,
  // then warm creamy bronze-peach toward the bottom.
  vec3 col = mix(vec3(0.169, 0.141, 0.251), vec3(0.431, 0.278, 0.420),
                 smoothstep(0.00, 0.16, uv.y));
  col = mix(col, vec3(0.851, 0.482, 0.329), smoothstep(0.16, 0.32, uv.y));
  col = mix(col, vec3(0.980, 0.816, 0.620), smoothstep(0.32, 0.44, uv.y));
  col = mix(col, vec3(0.902, 0.722, 0.592), smoothstep(0.44, 0.62, uv.y));
  // Gently deepen the very bottom so the lower cards sit on a
  // calm, slightly richer bronze.
  col = mix(col, vec3(0.878, 0.682, 0.541), smoothstep(0.85, 1.0, uv.y));

  // Sun position: nestled in the valley between the peaks, with
  // a slow vertical bob and a warm breathing glow.
  float breathe = 0.85 + 0.15 * sin(uTime * 0.8);
  vec2 sunC = vec2(0.5 * aspect, 0.325 + 0.006 * sin(uTime * 0.12));
  vec2 dSun = sp - sunC;
  float rSun = length(dSun);

  // 2. Warm halo + volumetric god rays radiating from the sun.
  // The rays are drawn before the mountains, so the ridges
  // occlude their lower ends naturally.
  col += vec3(1.0, 0.76, 0.45) *
      (1.0 - smoothstep(0.0, 0.45, rSun)) * 0.55 * breathe;
  float ang = atan(dSun.y, dSun.x);
  float rays = pow(0.5 + 0.5 * sin(ang * 7.0 + uTime * 0.05), 3.0);
  float rayFall = 1.0 - smoothstep(0.05, 0.55, rSun);
  col += vec3(1.0, 0.90, 0.70) * rays * rayFall * 0.26;

  // 3a. Far mountains (#664863): lighter at the ridge top from
  // atmospheric haze, deeper toward the base.
  float farR = ridgeY(uv.x, 0.40, 0.10, 0.0, 3.1);
  float farM = 1.0 - smoothstep(farR, farR + 0.004, uv.y);
  vec3 farCol = mix(vec3(0.470, 0.330, 0.440), vec3(0.400, 0.280, 0.390),
                    smoothstep(farR, farR + 0.06, uv.y));
  col = mix(col, farCol, farM * 0.97);

  // 4. The rising sun disc, glowing in the valley between the
  // far peaks — drawn after the far ridge so it sits in the
  // notch, before the near ridge so the near peaks frame it.
  float disc = 1.0 - smoothstep(0.042, 0.050, rSun);
  vec3 sunCol = mix(vec3(1.0, 0.965, 0.860), vec3(1.0, 0.850, 0.550),
                    smoothstep(0.0, 0.045, rSun));
  col = mix(col, sunCol, disc);

  // 3b. Near mountains (#4A354F): deeper violet-taupe, peaks
  // shifted so the two ridges never align.
  float nearR = ridgeY(uv.x, 0.46, 0.13, 0.6, 7.7);
  float nearM = 1.0 - smoothstep(nearR, nearR + 0.004, uv.y);
  vec3 nearCol = mix(vec3(0.350, 0.250, 0.360), vec3(0.290, 0.210, 0.310),
                     smoothstep(nearR, nearR + 0.07, uv.y));
  col = mix(col, nearCol, nearM * 0.97);

  // 3c. Soft morning valley mist hugging the mountain bases.
  float mistBand = 1.0 - smoothstep(0.0, 0.07, abs(uv.y - 0.465));
  float mistWisp = fbm2(vec2(uv.x * 4.0 + uTime * 0.012, uv.y * 9.0));
  float mist = mistBand * (0.45 + 0.55 * mistWisp);
  col = mix(col, vec3(0.980, 0.820, 0.620), mist * 0.32);

  // 5. Golden morning dust motes drifting upward through the
  // light: far (tiny, slow, dense) and near (bigger, slower).
  col += moteLayer(sp, uv, 22.0, 0.10, 0.08, 0.035, uTime);
  col += moteLayer(sp, uv, 12.0, 0.06, 0.05, 0.05, uTime);

  // 6. Distant birds: 5 minimalist wing-flapping silhouettes
  // (#3D2B42) gliding diagonally across the sky near the peaks
  // in a continuous loop — each bird enters at the left edge,
  // rises slightly as it crosses, and exits at the right.
  float birdMask = 0.0;
  for (int i = 0; i < 5; i++) {
    float fi = float(i);
    float speed = 0.014 + 0.003 * fi;
    float prog = fract(uTime * speed + fi * 0.23);
    float bx = -0.08 + prog * 1.16;
    float by = 0.20 + 0.05 * fract(fi * 0.61) - prog * 0.06;
    float size = 0.016 + 0.006 * fract(fi * 0.43);
    float flap = sin(uTime * 6.28318 * (1.8 + 0.3 * fi) + fi * 2.0);
    vec2 p = vec2((sp.x - bx * aspect) / size, (sp.y - by) / size);
    // Two wing arcs meeting at the body: the tips rise with the
    // flap (negative y is up), so the silhouette flaps.
    float wingY = -flap * 0.45 * (1.0 - abs(p.x));
    float wingD = abs(p.y - wingY);
    float wing = (1.0 - smoothstep(0.0, 0.09, wingD)) *
        (1.0 - smoothstep(0.85, 1.0, abs(p.x)));
    float body = 1.0 - smoothstep(0.0, 0.14, length(p - vec2(0.06, 0.0)));
    birdMask = max(birdMask, max(wing, body));
  }
  col = mix(col, vec3(0.239, 0.169, 0.259), birdMask * 0.85);

  fragColor = vec4(col, 1.0);
}
