#version 460 core

precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uProgress;
uniform vec2 uOrigin;
uniform vec3 uMoodColor;
uniform float uHasOldScreen;
uniform sampler2D uOldScreen;

out vec4 fragColor;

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
    0.211324865405187,
    0.366025403784439,
    -0.577350269189626,
    0.024390243902439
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

// 4-octave fractal Brownian motion for aggressive Venom symbiote tendrils.
float fbm(vec2 p) {
  float value = 0.0;
  float amp = 0.5;
  mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
  for (int i = 0; i < 4; i++) {
    value += amp * snoise(p);
    p = rot * p * 2.04 + vec2(3.7, 1.9);
    amp *= 0.5;
  }
  return value;
}

float tendrilNoise(vec2 delta, vec2 dir, float progress) {
  vec2 warp = vec2(
    fbm(delta * 2.8 + vec2(progress * 1.4, -progress * 1.1)),
    fbm(delta * 2.8 + vec2(-progress * 1.0, progress * 1.3) + vec2(7.3, 4.9))
  );
  // Radial fingers shooting out from the tapped orb + organic symbiote mass.
  float fingers = fbm(dir * 3.8 + delta * 2.2 - dir * (progress * 1.9));
  float blobs = fbm(delta * 4.6 + warp * 0.75);
  return fingers * 0.58 + blobs * 0.42;
}

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / safeSize;
  float aspect = safeSize.x / safeSize.y;

  vec2 delta = vec2((uv.x - uOrigin.x) * aspect, uv.y - uOrigin.y);
  float dist = length(delta);
  vec2 dir = dist > 0.0001 ? delta / dist : vec2(1.0, 0.0);

  // Max distance from tap origin to any screen corner so the symbiote wave
  // guarantees 100% screen takeover by uProgress = 1.0.
  float d00 = length(vec2((0.0 - uOrigin.x) * aspect, 0.0 - uOrigin.y));
  float d10 = length(vec2((1.0 - uOrigin.x) * aspect, 0.0 - uOrigin.y));
  float d01 = length(vec2((0.0 - uOrigin.x) * aspect, 1.0 - uOrigin.y));
  float d11 = length(vec2((1.0 - uOrigin.x) * aspect, 1.0 - uOrigin.y));
  float maxDist = max(max(d00, d10), max(d01, d11));

  // Taper tendril distortion smoothly at start and end of the 900ms sweep.
  float tendrilEnv = smoothstep(0.0, 0.10, uProgress)
      * (1.0 - smoothstep(0.74, 1.0, uProgress));

  float n = tendrilNoise(delta, dir, uProgress);
  float tendril = dist - (n * 0.45) * tendrilEnv;
  float radius = mix(-0.18, maxDist + 0.28, uProgress);
  float diff = tendril - radius;

  // Compute 2D noise surface normal for wet liquid refraction & specular glint.
  float eps = 0.014;
  float nx = tendrilNoise(delta + vec2(eps, 0.0), dir, uProgress);
  float ny = tendrilNoise(delta + vec2(0.0, eps), dir, uProgress);
  vec3 normal = normalize(vec3((n - nx) * 16.0, (n - ny) * 16.0, 0.38));

  vec3 lightDir = normalize(vec3(-0.42, -0.68, 0.60));
  vec3 halfVec = normalize(lightDir + vec3(0.0, 0.0, 1.0));
  float dirSpec = pow(max(dot(normal, halfVec), 0.0), 16.0);

  // Refractive warp of the outgoing old screen right ahead of the wave.
  float refractMask = smoothstep(0.18, 0.0, diff) * step(-0.04, diff);
  vec2 refractedUv = clamp(
    uv + normal.xy * 0.038 * refractMask,
    vec2(0.001),
    vec2(0.999)
  );
  vec4 oldScene = uHasOldScreen > 0.5
      ? texture(uOldScreen, refractedUv)
      : vec4(0.0);

  // Thick, unmistakable glossy symbiote liquid rim sweeping across the screen.
  float rimOuter = 1.0 - smoothstep(0.015, 0.085, diff);
  float rimInner = smoothstep(-0.145, -0.025, diff);
  float rim = clamp(rimOuter * rimInner, 0.0, 1.0)
      * smoothstep(0.0, 0.04, uProgress)
      * (1.0 - smoothstep(0.94, 1.0, uProgress));

  // Rich liquid pigment core + bright white specular highlights (pow(rim, 3.0)).
  vec3 deepInk = uMoodColor * 0.24;
  vec3 richPigment = mix(deepInk, uMoodColor * 1.15, smoothstep(0.15, 0.88, rim));
  float specPeak = pow(rim, 3.0);
  vec3 liquidRgb = richPigment
      + mix(uMoodColor, vec3(1.0), 0.78) * (specPeak * 0.92)
      + vec3(1.0) * (dirSpec * rim * 0.85);

  // Ahead of the wave: old screen remains visible; behind the wave: alpha -> 0.0
  // so the new mood's background, weather, and orb are revealed underneath.
  float oldReveal = smoothstep(-0.035, 0.030, diff);

  if (uHasOldScreen > 0.5) {
    float outAlpha = clamp(
      rim + oldScene.a * oldReveal * (1.0 - rim * 0.85),
      0.0,
      1.0
    );
    vec3 outRgb = mix(oldScene.rgb * oldReveal, liquidRgb, rim);
    outRgb = min(outRgb, vec3(outAlpha));
    fragColor = vec4(outRgb, outAlpha);
  } else {
    float fallbackAlpha = clamp(rim * 1.05, 0.0, 1.0);
    vec3 outRgb = min(liquidRgb * fallbackAlpha, vec3(fallbackAlpha));
    fragColor = vec4(outRgb, fallbackAlpha);
  }
}
