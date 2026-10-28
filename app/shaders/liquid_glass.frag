#version 460 core
#include <flutter/runtime_effect.glsl>

// Real liquid glass warp for Camellia, original maths written for this app.
// Used through ImageFilter.shader in a BackdropFilter, so u_texture is the
// backdrop behind the panel and u_size is its size. Both are set by the
// engine; Dart must not set them. Custom uniforms come after them and are
// set from Dart by name.
//
// The warp is a radial lens bend: strongest in a band near the panel edge,
// like a glass rim, fading to a small bend inside, so straight lines behind
// the panel visibly bend near the edge instead of just blurring. A small
// cross blur on the distorted sample keeps the bend soft, like glass, not
// like a broken mirror. Tint, rim, gloss, and the child content stay in
// Flutter, on top of this distorted backdrop.
out vec4 fragColor;

// These uniforms are automatically set by the engine.
uniform vec2 u_size;
uniform sampler2D u_texture;

// Set from Dart.
uniform float u_radius;
uniform float u_warp;
uniform float u_blur;

float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 sampleBackdrop(vec2 pos) {
  vec2 uv = pos / u_size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  uv = clamp(uv, 0.0, 1.0);
  return texture(u_texture, uv);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 center = u_size * 0.5;
  vec2 rel = p - center;
  float dist = length(rel);
  vec2 dir = dist > 1.0 ? rel / dist : vec2(0.0);

  // Distance from the panel edge, in pixels, inside the rounded rect.
  float sdf = sdRoundBox(rel, center, u_radius);
  float distToEdge = -sdf;
  // 1.0 exactly at the edge, 0.0 once 28px inside.
  float band = 1.0 - clamp(distToEdge / 28.0, 0.0, 1.0);

  // Radial lens displacement: strong at the rim, small inside.
  float warpAmount = u_warp * (0.15 + 0.85 * band);
  vec2 samplePos = p + dir * warpAmount;

  // Small cross blur on the distorted sample, so the bend reads as glass.
  vec4 color = sampleBackdrop(samplePos) * 0.4;
  color += sampleBackdrop(samplePos + vec2(u_blur, 0.0)) * 0.15;
  color += sampleBackdrop(samplePos - vec2(u_blur, 0.0)) * 0.15;
  color += sampleBackdrop(samplePos + vec2(0.0, u_blur)) * 0.15;
  color += sampleBackdrop(samplePos - vec2(0.0, u_blur)) * 0.15;
  fragColor = vec4(color.rgb, 1.0);
}
