#version 460 core
#include <flutter/runtime_effect.glsl>

// Same computation as server/app/Services/Developer.php.
uniform vec2 uSize;    // Size of the drawn area.
uniform vec3 uGains;   // Linear multipliers.
uniform float uAngle;  // Radians, clockwise.
uniform float uScale;  // Enlargement that fills the frame.
uniform vec4 uCrop;    // x, y, width, height, as fractions.
uniform vec2 uImage;   // Size of the image.
uniform sampler2D uTexture;

out vec4 fragColor;

vec3 toLinear(vec3 c) {
  return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 toSrgb(vec3 c) {
  return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

void main() {
  vec2 uv = uCrop.xy + FlutterFragCoord().xy / uSize * uCrop.zw;
  vec2 p = (uv - 0.5) * uImage / uScale;
  float c = cos(uAngle);
  float s = sin(uAngle);
  p = vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
  uv = clamp(p / uImage + 0.5, 0.0, 1.0);
  vec3 color = texture(uTexture, uv).rgb;
  fragColor = vec4(toSrgb(clamp(toLinear(color) * uGains, 0.0, 1.0)), 1.0);
}
