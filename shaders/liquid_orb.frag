#version 460 core

precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uSpeed;
uniform sampler2D uTexture;

out vec4 fragColor;

// 2D Simplex noise (Ashima / Ian McEwan, MIT-compatible standard GLSL).
vec3 mod289(vec3 x) {
  return x - floor(x * (1.0 / 289.0)) * 289.0;
}

vec2 mod289_2(vec2 x) {
  return x - floor(x * (1.0 / 289.0)) * 289.0;
}

vec3 permute(vec3 x) {
  return mod289(((x * 34.0) + 1.0) * x);
}

float snoise(vec2 v) {
  const vec4 C = vec4(
    0.211324865405187,  // (3.0 - sqrt(3.0)) / 6.0
    0.366025403784439,  // 0.5 * (sqrt(3.0) - 1.0)
    -0.577350269189626, // -1.0 + 2.0 * C.x
    0.024390243902439   // 1.0 / 41.0
  );
  vec2 i = floor(v + dot(v, C.yy));
  vec2 x0 = v - i + dot(i, C.xx);
  vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
  vec4 x12 = x0.xyxy + C.xxzz;
  x12.xy -= i1;
  i = mod289_2(i);
  vec3 p = permute(
    permute(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0)
  );
  vec3 m = max(
    0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)),
    0.0
  );
  m = m * m;
  m = m * m;
  vec3 x = 2.0 * fract(p * C.www) - 1.0;
  vec3 h = abs(x) - 0.5;
  vec3 ox = floor(x + 0.5);
  vec3 a0 = x - ox;
  m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
  vec3 g;
  g.x = a0.x * x0.x + h.x * x0.y;
  g.yz = a0.yz * x12.xz + h.yz * x12.yw;
  return 130.0 * dot(m, g);
}

float luma(vec3 c) {
  return dot(c, vec3(0.299, 0.587, 0.114));
}

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / safeSize;
  vec2 p = uv - vec2(0.5);
  float r = length(p);

  // Damp distortion near the quad boundary so outer splash droplets
  // never clip or stretch the bounding box.
  float boxDist = max(abs(p.x), abs(p.y));
  float edgeGuard = smoothstep(0.495, 0.39, boxDist);

  float t = uTime * max(uSpeed, 0.1);

  // Inner vortex swirl: gentle rotational twist modulated by simplex noise.
  float innerMask = smoothstep(0.36, 0.04, r);
  float swirlNoise = snoise(p * 4.5 + vec2(t * 0.24, -t * 0.19));
  float swirlAngle = (sin(r * 16.0 - t * 1.7) * 0.028 + swirlNoise * 0.036)
      * innerMask * edgeGuard;
  float cs = cos(swirlAngle);
  float sn = sin(swirlAngle);
  vec2 swirledP = vec2(p.x * cs - p.y * sn, p.x * sn + p.y * cs);
  vec2 baseUv = swirledP + vec2(0.5);

  // Multi-layered sinusoidal + simplex noise UV distortion for living fluid
  // and gently oscillating outer splash droplets.
  float n1 = snoise(uv * 5.2 + vec2(t * 0.34, t * 0.21));
  float n2 = snoise(uv * 5.2 + vec2(-t * 0.27, t * 0.32) + vec2(17.3, 9.1));
  vec2 noiseDisp = vec2(n1, n2);

  vec2 sinWave = vec2(
    sin(uv.y * 15.0 + t * 1.45) * cos(uv.x * 11.0 - t * 1.05),
    cos(uv.x * 14.0 + t * 1.25) * sin(uv.y * 12.0 + t * 0.95)
  );

  float outerMask = smoothstep(0.18, 0.42, r);
  float amp = mix(0.0075, 0.0052, outerMask) * edgeGuard;
  vec2 warpedUv = clamp(
    baseUv + (noiseDisp * 0.65 + sinWave * 0.35) * amp,
    vec2(0.001),
    vec2(0.999)
  );

  // Subtle refractive chromatic split along the liquid curvature.
  vec4 centerTex = texture(uTexture, warpedUv);
  vec2 refractDir = normalize(p + noiseDisp * 0.15 + vec2(0.0001));
  vec2 refrOffset = refractDir * 0.0020 * edgeGuard * (0.4 + 0.6 * innerMask);
  float rChan = texture(uTexture, clamp(warpedUv + refrOffset, 0.001, 0.999)).r;
  float bChan = texture(uTexture, clamp(warpedUv - refrOffset, 0.001, 0.999)).b;

  vec3 refractedRgb = mix(
    centerTex.rgb,
    vec3(rChan, centerTex.g, bChan),
    0.55 * step(0.02, centerTex.a)
  );

  // Estimate glossy surface ridges from luminance gradient to drive
  // moving specular light-glint ripples.
  vec2 eps = vec2(2.0) / safeSize;
  float lumR = luma(texture(uTexture, clamp(warpedUv + vec2(eps.x, 0.0), 0.001, 0.999)).rgb);
  float lumL = luma(texture(uTexture, clamp(warpedUv - vec2(eps.x, 0.0), 0.001, 0.999)).rgb);
  float lumU = luma(texture(uTexture, clamp(warpedUv + vec2(0.0, eps.y), 0.001, 0.999)).rgb);
  float lumD = luma(texture(uTexture, clamp(warpedUv - vec2(0.0, eps.y), 0.001, 0.999)).rgb);
  float ridge = clamp(length(vec2(lumR - lumL, lumU - lumD)) * 6.0, 0.0, 1.0);

  float sweepWave = sin(
    dot(uv, vec2(7.0, 5.5)) - t * 1.55 + snoise(uv * 3.8 + t * 0.22) * 2.1
  );
  float glintBand = pow(max(0.0, sweepWave), 5.0);
  float sparkle = pow(
    max(0.0, snoise(uv * 9.5 + vec2(t * 0.42, -t * 0.33))),
    4.0
  );

  float glint = (glintBand * (0.22 + 0.78 * ridge) + sparkle * 0.28 * ridge)
      * edgeGuard * centerTex.a;

  // Keep premultiplied alpha invariant (RGB <= A).
  vec3 finalRgb = min(refractedRgb + vec3(glint * 0.42), vec3(centerTex.a));
  fragColor = vec4(finalRgb, centerTex.a);
}
