#version 460 core
// Moves the light over a seal rendered beforehand: see tool/seals.py.
#include <flutter/runtime_effect.glsl>
precision mediump float;

uniform vec2 size;
uniform vec2 light;
uniform float alpha;
uniform sampler2D body;
uniform sampler2D relief;
out vec4 color;

float gleam(vec3 n, vec3 l) {
  return pow(max(dot(n, normalize(l + vec3(0.0, 0.0, 1.0))), 0.0), 42.0);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / size;
  vec4 c = texture(body, uv);
  vec3 m = texture(relief, uv).rgb;
  vec2 slope = m.xy * 2.0 - 1.0;
  vec3 n = vec3(slope, sqrt(max(1.0 - dot(slope, slope), 0.0)));
  // The picture was lit from there.
  vec3 was = normalize(vec3(-0.55, -0.70, 0.85));
  vec3 now = normalize(vec3(light, 0.85));
  float more = dot(n, now) - dot(n, was);
  float shine = gleam(n, now) - gleam(n, was);
  c.rgb *= 1.0 + max(0.75 * more, -0.32 + 0.12 * more) - 0.22 * max(-shine, 0.0);
  c.rgb += c.a * vec3(1.0, 0.90, 0.74) * 0.62 * m.b * max(shine, 0.0);
  color = clamp(c, 0.0, c.a) * alpha;
}
