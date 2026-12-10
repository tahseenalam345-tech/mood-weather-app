// Dramatic dark stormy mountain valley for Udaas (v4.12.1 —
// definition pass). A real-time GPU storm valley rendered
// full-screen behind the center liquid orb — never a flat
// pastel, never a static image.
//
// v4.12.1 changes (the v4.12 scene was pitch black in places):
//   * the storm clouds are now HIGH-CONTRAST and clearly
//     visible: cool storm-slate and silver-steel highlights
//     (#3A4B63 and #5A708C) against deep charcoal shadows
//     (#151E2B), so the thick turbulent cumulonimbus shapes
//     read unmistakably across the top 35% of the screen;
//   * the lightning is brighter electric ice-blue (#B8DCFF)
//     and strikes every 4–6 s (was 5–8 s);
//   * the lower terrain is lifted out of pitch black into
//     misty slate-emerald and wet charcoal-earth (#243638 ->
//     #1B292B -> #2E4245) with a wider, clearly reflective
//     stream and brighter splash ripples.
//
// Uniforms (set from UdaasStorm, in declaration order):
//   uSize — the painted area in logical pixels (FlutterFragCoord
//           is in the same logical space, so uv spans 0..1);
//   uTime — seconds since the ambient clock started;
//   uFlash — the Dart lightning envelope, 0..0.25 (the 400 ms
//           double-blink: 0 -> 0.25 -> 0 -> 0.15 -> 0), so the
//           bolt, the internal cloud glow and the orb reflection
//           fire in perfect sync with the thunder clap;
//   uBoltX — the bolt's x position for this strike, 0..1
//           (picked by the Dart lightning timer, so every strike
//           tears through a different cloud pocket).
//
// Layers, bottom to top:
//   1. Dark storm sky: deep obsidian charcoal (#0B1017) at the
//      top, brooding storm slate (#1C2633) below, misty
//      steel-grey cloud undersides (#3B4B5E).
//   2. Turbulent cumulonimbus: multi-octave domain-warped fbm
//      (uTime * 0.18) churning across the upper 40% —
//      HIGH-CONTRAST (v4.12.1): cool storm-slate (#3A4B63) and
//      silver-steel (#5A708C) highlights against deep charcoal
//      shadows (#151E2B), so the cloud shapes are unmistakable.
//   3. Lightning: a jagged branching electric ice-blue bolt
//      (#B8DCFF) tearing through a cloud pocket + a diffused
//      volumetric internal glow lighting the cloud ridges.
//   4. Misty pine valley: distant fbm ridges (y 0.38-0.52) with
//      dark evergreen pine silhouettes and drifting white fog.
//   5. Dark wet mossy slopes (y > 0.55) with a winding stream
//      reflecting the stormy sky and concentric raindrop ripples.
//   6. Rain: two diagonal layers (fast crisp foreground + soft
//      misty background) pouring strictly from the lower cloud
//      canopy (y >= 0.25), with wind sway.
//
// Note on smoothstep: all ramps use the explicit
// (1.0 - smoothstep(lo, hi, x)) form — reversed edges are
// undefined behaviour in GLSL, so no edge0 > edge1 calls.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uFlash;
uniform float uBoltX;

out vec4 fragColor;

// ---- hashing / value noise ----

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

// 3-octave fbm — cheaper than the 4-octave smoke fbm, so the
// valley stays fast on a mid-range phone.
float fbm3(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 3; i++) {
    v += a * vnoise(p);
    p = p * 2.03 + vec2(17.3, 9.1);
    a *= 0.5;
  }
  return v;
}

// Distance from point p to the segment a->b.
float segDist(vec2 p, vec2 a, vec2 b) {
  vec2 pa = p - a;
  vec2 ba = b - a;
  float t = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * t);
}

// One dark evergreen pine silhouette: a jagged-edged triangle
// growing upward from [baseY], swaying gently in the storm
// wind. [px] is the trunk x in square-pixel space, [h] the
// height and [w] the half-width at the base (both in the same
// space). Small and dark, mist-blended — never a cartoon tree.
float pine(vec2 sp, float px, float baseY, float h, float w, float t) {
  float sway = 0.003 * sin(t * 1.2 + px * 9.0);
  float dx = (sp.x - px - sway) / w;
  float dy = (baseY - sp.y) / h;
  if (dy < 0.0 || dy > 1.0) return 0.0;
  float halfW = (1.0 - dy) * 0.85 + 0.15;
  float n = vnoise(vec2(dx * 12.0 + px * 31.0, dy * 22.0));
  halfW *= 0.8 + 0.4 * n;
  float m = 1.0 - smoothstep(halfW * 0.8, halfW, abs(dx));
  return m * 0.9;
}

// One rain layer: diagonal streaks falling through a sheared
// cell field. [scale] is cells across the screen height,
// [speed] is cells per second, [alpha] the peak streak
// brightness and [width] the streak half-width in cell units.
// Each cell holds at most one drop (density 60%), so the field
// reads as real rain, not a solid wash.
float rainLayer(vec2 sp, float scale, float speed, float alpha,
                float width) {
  vec2 g = sp * scale;
  g.x += sp.y * 0.30;
  vec2 id = floor(g);
  vec2 f = fract(g);
  float h = hash21(id);
  if (h > 0.6) return 0.0;
  float head = fract(uTime * speed + h * 11.0);
  float x = fract(h * 7.31);
  float d = abs(f.x - x);
  float len = 0.85;
  float seg = step(head - len, f.y) * step(f.y, head);
  float core = (1.0 - smoothstep(0.0, width, d)) * seg;
  float bright = 0.4 + 0.6 * smoothstep(head - len, head, f.y);
  return core * bright * alpha;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / uSize.y;
  // Square-pixel space: x in [0, aspect], y in [0, 1], so the
  // bolt, pines and ripples stay round on tall mobile screens.
  vec2 sp = vec2(uv.x * aspect, uv.y);
  // The Dart double-blink envelope, 0..0.25 -> 0..1.
  float flash = uFlash * 4.0;

  // 1. Dark storm sky: deep obsidian charcoal (#0B1017) at the
  // top, brooding storm slate (#1C2633) below.
  vec3 col = mix(vec3(0.043, 0.063, 0.090),
                 vec3(0.110, 0.149, 0.200),
                 smoothstep(0.0, 0.45, uv.y));

  // 2. Turbulent cumulonimbus: multi-octave domain-warped fbm
  // (uTime * 0.18) churning across the upper 40% of the screen.
  // HIGH-CONTRAST (v4.12.1): deep charcoal shadows (#151E2B)
  // -> cool storm-slate mid-tones (#3A4B63) -> silver-steel
  // highlights (#5A708C) where the cloud is thickest, so the
  // billowing shapes are clearly visible, never pitch black.
  float wt = uTime * 0.18;
  vec2 cp = vec2(sp.x * 1.5, sp.y * 2.2);
  vec2 warp = vec2(
      fbm3(cp + vec2(wt * 0.35, wt * 0.12)),
      fbm3(cp + vec2(-wt * 0.28, wt * 0.20)));
  float cl = fbm3(cp * 1.35 + warp * 0.9 + vec2(wt * 0.15, 0.0));
  float cloudAmt = (1.0 - smoothstep(0.28, 0.42, uv.y)) *
      smoothstep(0.30, 0.62, cl);
  vec3 cloudCol = mix(vec3(0.082, 0.118, 0.169),
                      vec3(0.227, 0.294, 0.388),
                      smoothstep(0.30, 0.62, cl));
  // Silver-steel highlights where the cloud is thickest.
  cloudCol = mix(cloudCol, vec3(0.353, 0.439, 0.549),
                 smoothstep(0.62, 0.88, cl) * 0.85);
  // Misty steel-grey undersides near the cloud base.
  cloudCol = mix(cloudCol, vec3(0.353, 0.439, 0.549),
                 smoothstep(0.55, 0.9, cl) *
                 (1.0 - smoothstep(0.18, 0.38, uv.y)) * 0.45);
  col = mix(col, cloudCol, cloudAmt);

  // 3. Lightning: a jagged branching electric ice-blue bolt
  // (#B8DCFF) + a diffused volumetric internal glow, both
  // driven by the Dart flash envelope so they fire in perfect
  // sync with the thunder. Brighter in v4.12.1 so the bolt
  // reads clearly inside the now-visible clouds.
  float bx = uBoltX * aspect;
  // Internal glow: a wide soft bloom inside the clouds around
  // the strike, lighting the surrounding ridges.
  float glow = exp(-distance(sp, vec2(bx, 0.10)) * 3.5) * flash;
  col += vec3(0.722, 0.863, 1.0) * glow * 1.15;
  col += vec3(0.353, 0.439, 0.549) * cloudAmt * flash * 0.55;

  // The bolt: a jagged main channel (4 segments) with two
  // short branches off the mid-channel. The segment offsets
  // hash off uBoltX, so the bolt's shape is stable for the
  // whole strike and different on the next one.
  float h1 = hash21(vec2(uBoltX * 127.1, 1.7));
  float h2 = hash21(vec2(uBoltX * 311.7, 4.3));
  float h3 = hash21(vec2(uBoltX * 74.7, 9.2));
  vec2 p0 = vec2(bx, 0.02);
  vec2 p1 = vec2(bx + (h1 - 0.5) * 0.10, 0.09);
  vec2 p2 = vec2(bx + (h2 - 0.5) * 0.12, 0.16);
  vec2 p3 = vec2(bx + (h3 - 0.5) * 0.10, 0.22);
  vec2 p4 = vec2(bx + (h1 - 0.5) * 0.08, 0.28);
  float d = min(min(segDist(sp, p0, p1), segDist(sp, p1, p2)),
                min(segDist(sp, p2, p3), segDist(sp, p3, p4)));
  d = min(d, segDist(sp, p2, p2 + vec2(0.055, 0.05)));
  d = min(d, segDist(sp, p2, p2 + vec2(-0.05, 0.06)));
  float core = (1.0 - smoothstep(0.0, 0.004, d)) * flash;
  float halo = (1.0 - smoothstep(0.0, 0.028, d)) * 0.75 * flash;
  float wide = (1.0 - smoothstep(0.0, 0.14, d)) * 0.30 * flash;
  col += vec3(0.722, 0.863, 1.0) * (core + halo + wide);

  // 4. Misty pine valley: two soft fbm ridges with dark
  // evergreen pines and drifting white fog wisps. Lifted in
  // v4.12.1 (misty slate-emerald) so the valley has depth
  // behind the pines instead of pitch black.
  float farY = 0.40 + 0.025 * vnoise(vec2(sp.x * 2.2 + 3.1, 1.7));
  float farM = smoothstep(farY, farY + 0.010, uv.y) *
      (1.0 - smoothstep(0.50, 0.57, uv.y));
  vec3 farCol = mix(vec3(0.141, 0.212, 0.220),
                    vec3(0.85, 0.88, 0.92), 0.30);
  col = mix(col, farCol, farM * 0.9);

  float nearY = 0.47 + 0.030 * vnoise(vec2(sp.x * 2.6 + 8.4, 4.2));
  float nearM = smoothstep(nearY, nearY + 0.010, uv.y) *
      (1.0 - smoothstep(0.55, 0.62, uv.y));
  vec3 nearCol = mix(vec3(0.106, 0.161, 0.169),
                     vec3(0.85, 0.88, 0.92), 0.18);
  col = mix(col, nearCol, nearM * 0.95);

  // Seven pines rooted on the near ridge, mist-blended.
  float pineAcc = 0.0;
  for (int i = 0; i < 7; i++) {
    float fi = float(i);
    float px = 0.05 + fi * 0.15 +
        (hash21(vec2(fi * 7.7, 2.2)) - 0.5) * 0.06;
    float ph = 0.05 + 0.045 * hash21(vec2(fi * 3.3, 8.8));
    float pw = 0.030 + 0.012 * hash21(vec2(fi * 5.5, 6.6));
    float baseY = 0.47 + 0.030 * vnoise(vec2(px * aspect * 2.6 + 8.4, 4.2));
    pineAcc = max(pineAcc,
                  pine(sp, px * aspect, baseY, ph, pw, uTime));
  }
  col = mix(col, vec3(0.106, 0.161, 0.169), pineAcc * 0.9);

  // Drifting white valley fog wisps between the ridges.
  float fog = fbm3(vec2(sp.x * 2.0 - uTime * 0.05,
                        sp.y * 5.0 + uTime * 0.02));
  float fogBand = smoothstep(0.36, 0.42, uv.y) *
      (1.0 - smoothstep(0.50, 0.58, uv.y));
  float fogAmt = smoothstep(0.5, 0.85, fog) * fogBand * 0.45;
  col = mix(col, vec3(0.82, 0.86, 0.90), fogAmt);

  // 5. Wet mossy slopes below the valley — lifted in v4.12.1
  // from pitch black to misty slate-emerald and wet
  // charcoal-earth (#243638 -> #1B292B) with subtle
  // terrain highlights toward #2E4245.
  vec3 slope = mix(vec3(0.141, 0.212, 0.220),
                   vec3(0.106, 0.161, 0.169),
                   smoothstep(0.55, 1.0, uv.y));
  float mott = vnoise(vec2(sp.x * 3.0, sp.y * 6.0));
  slope *= 0.9 + 0.2 * mott;
  slope = mix(slope, vec3(0.180, 0.259, 0.271),
              smoothstep(0.55, 0.9, mott) * 0.45);
  col = mix(col, slope, smoothstep(0.55, 0.60, uv.y));

  // A winding stream through the lower foreground, dimly
  // reflecting the stormy sky — and the lightning flash.
  // Wider in v4.12.1 so the water reads clearly.
  float cx = 0.5 * aspect +
      0.14 * aspect * sin(uv.y * 6.0 + 1.2) +
      0.04 * aspect * sin(uv.y * 13.0 + 4.0);
  float halfW = 0.12 * aspect;
  float dStream = abs(sp.x - cx);
  float water = (1.0 - smoothstep(halfW - 0.02 * aspect, halfW, dStream)) *
      smoothstep(0.58, 0.64, uv.y);
  vec3 waterCol = mix(vec3(0.09, 0.14, 0.17),
                      vec3(0.20, 0.28, 0.35),
                      0.5 + 0.5 * vnoise(vec2(sp.x * 4.0,
                                              sp.y * 8.0 - uTime * 0.1)));
  waterCol += vec3(0.722, 0.863, 1.0) * flash * 0.22;
  col = mix(col, waterCol, water * 0.9);

  // Concentric raindrop splash ripples expanding on the water.
  vec2 rp = vec2(sp.x * 7.0, (uv.y - 0.60) * 16.0);
  vec2 rid = floor(rp);
  vec2 rf = fract(rp);
  float rh = hash21(rid);
  float age = fract(uTime * 0.30 + rh * 7.0);
  float rr = age * 0.45;
  float rd = length(rf - vec2(0.5)) - rr;
  float ring = (1.0 - smoothstep(0.0, 0.035, abs(rd))) *
      (1.0 - age) * step(0.45, rh);
  col += vec3(0.85, 0.91, 1.0) * ring * water * 0.60;

  // 6. Rain: two diagonal layers pouring strictly from the
  // lower cloud canopy (y >= 0.25) — fast crisp foreground
  // drops + slower misty background rain, with wind sway.
  float rainMask = smoothstep(0.25, 0.32, uv.y) *
      (1.0 - smoothstep(0.94, 1.0, uv.y));
  float rain = rainLayer(sp, 13.0, 1.4, 0.38, 0.012) +
      rainLayer(sp, 21.0, 0.9, 0.16, 0.010);
  col += vec3(0.85, 0.91, 1.0) * rain * rainMask;

  fragColor = vec4(col, 1.0);
}
