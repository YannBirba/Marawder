#version 460 core
#include <flutter/runtime_effect.glsl>
// Sealing wax, pressed by a stamp: a rolled rim, a hollow disc, an emblem in
// relief rubbed with gold. One height field, one candle.
uniform vec2 uSize;
uniform vec3 uColor;
uniform vec2 uLight; // where the candle stands, from -1 to 1
uniform float uSeed;
uniform float uGold;
uniform float uPress; // 0: a warm drop, 1: stamped
uniform sampler2D uEmblem;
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
// How far the wax ran in this direction.
float reach(vec2 p) {
  vec2 d = p / max(length(p), 0.001);
  float n = noise(d * 1.5 + uSeed) * 0.62 + noise(d * 3.4 + uSeed + 9.0) * 0.38;
  return 0.77 + 0.21 * smoothstep(0.1, 0.9, n);
}
float emblem(vec2 p) {
  vec2 uv = p / 1.02 + 0.5;
  vec2 in01 = step(vec2(0.0), uv) * step(uv, vec2(1.0));
  return texture(uEmblem, clamp(uv, 0.0, 1.0)).a * in01.x * in01.y;
}
float height(vec2 p) {
  float r = length(p), edge = reach(p);
  // The rim swells between the stamp and the edge.
  float t = clamp((edge - r) / (edge - 0.60), 0.0, 1.0);
  float rim = sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));
  float lump = noise(p * 3.0 + uSeed) * 0.05 + noise(p * 9.0 + uSeed) * 0.012;
  float hollow = smoothstep(0.655, 0.575, r) * uPress;
  float h = rim * 0.27 + lump * (1.0 - hollow * 0.75);
  h -= hollow * 0.15;
  // A thin line around the emblem, then the emblem itself.
  h += uPress * 0.035 * smoothstep(max(0.022, 3.4 / uSize.x), 0.0, abs(r - 0.545)) *
       step(50.0, uSize.x);
  h += uPress * 0.085 * smoothstep(0.18, 0.82, emblem(p));
  return h;
}
void main() {
  vec2 p = FlutterFragCoord().xy / uSize * 2.0 - 1.0;
  float r = length(p), edge = reach(p);
  float px = 2.0 / uSize.x;
  float inside = smoothstep(0.0, px * 1.6, edge - r);
  float e = max(px * 1.3, 0.012);
  float h = height(p);
  vec3 n = normalize(vec3(h - height(p + vec2(e, 0)),
                          h - height(p + vec2(0, e)), e * 0.72));
  vec3 light = normalize(vec3(uLight * 0.95, 0.72));
  vec3 halfway = normalize(light + vec3(0, 0, 1));
  float lit = dot(n, light);
  // Light enters the wax: shade never goes black, thin edges glow.
  float wrap = clamp((lit + 0.45) / 1.45, 0.0, 1.0);
  float thin = smoothstep(0.16, 0.0, edge - r);
  vec3 deep = uColor * uColor * 0.55 + uColor * 0.10;
  vec3 c = mix(deep, uColor * 1.22 + 0.03, wrap);
  c += uColor * thin * 0.16;
  // Shade gathers where the stamp cut in.
  c *= 1.0 - 0.38 * uPress * smoothstep(0.07, 0.0, abs(r - 0.615)) *
             (0.55 + 0.45 * smoothstep(0.3, -0.5, lit));
  float gilt = smoothstep(0.42, 0.75, emblem(p)) * uPress * uGold;
  float worn = 0.72 + 0.28 * noise(p * 13.0 + uSeed);
  vec3 gold = mix(vec3(0.50, 0.31, 0.09), vec3(1.0, 0.86, 0.52),
                  clamp(wrap * 1.15 - 0.12, 0.0, 1.0));
  c = mix(c, gold, gilt * worn);
  float s = max(dot(n, halfway), 0.0);
  c += vec3(1.0, 0.93, 0.82) *
       (pow(s, 22.0) * 0.20 + pow(s, 110.0) * mix(0.62, 0.5, gilt));
  c = clamp(c, 0.0, 1.0);
  color = vec4(c, 1.0) * inside;
}
