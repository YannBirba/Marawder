#version 460 core
#include <flutter/runtime_effect.glsl>
// Old vellum: blotches, fibers, specks, and the folds of a map carried around.
uniform vec2 uSize;
uniform float uScale; // physical pixels per logical pixel
out vec4 color;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 345.45));
  p += dot(p, p + 34.345);
  return fract(p.x * p.y);
}
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
             mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 5; i++) {
    v += a * noise(p);
    p = p * 2.03 + vec2(17.1, 9.2);
    a *= 0.5;
  }
  return v;
}
// A fold: light on one side, shade on the other, ink and surface worn off.
vec3 fold(vec3 c, float d, float along) {
  float wear = smoothstep(0.35, 0.8, noise(vec2(along * 0.05, 3.0)));
  c *= 1.0 - 0.13 * exp(-max(d, 0.0) / 9.0) * step(0.0, d);
  c += 0.045 * exp(-max(-d, 0.0) / 12.0) * step(d, 0.0);
  float crack = exp(-abs(d + noise(vec2(along * 0.2, 7.0)) * 1.4 - 0.7) / 0.8);
  return mix(c, vec3(0.97, 0.89, 0.71), crack * wear * 0.6);
}
void main() {
  vec2 p = FlutterFragCoord().xy / uScale;
  vec2 size = uSize / uScale;
  float big = fbm(p * 0.006 + 4.0);
  float mid = fbm(p * 0.028 + big * 2.0);
  vec3 c = mix(vec3(0.820, 0.665, 0.435), vec3(0.925, 0.810, 0.590),
               smoothstep(0.18, 0.78, big * 0.65 + mid * 0.42));
  // Fibers, in two directions as in laid paper.
  float fiber = noise(vec2(p.x * 0.05, p.y * 1.1)) * 0.6
              + noise(vec2(p.x * 1.2, p.y * 0.07)) * 0.4;
  c += (fiber - 0.5) * 0.045;
  c += (hash(floor(p * uScale)) - 0.5) * 0.028;
  // Foxing: rare brown specks.
  vec2 q = mat2(0.8, 0.6, -0.6, 0.8) * p;
  float spot = noise(q * 0.11 + 60.0) * 0.75 + noise(q * 0.31 + 11.0) * 0.25;
  c = mix(c, vec3(0.50, 0.30, 0.14),
          smoothstep(0.80, 0.90, spot) * 0.22 * smoothstep(0.4, 0.7, mid));
  // A tide mark, where something wet once stood.
  float ring = abs(fbm(p * 0.0042 + 21.0) - 0.52);
  c *= 1.0 - 0.10 * smoothstep(0.012, 0.0, ring);
  c = fold(c, p.x - size.x * 0.335, p.y);
  c = fold(c, size.x * 0.668 - p.x, p.y);
  c = fold(c, p.y - size.y * 0.5, p.x);
  color = vec4(c, 1.0);
}
