#version 460 core
// Vendored from kekland/progressive_blur, commit cd04cda88e5b0658b39283ee457c8a67f7876fa3.
// Copyright 2025 Erzhan Kabdykairov
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the “Software”), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

#include <flutter/runtime_effect.glsl>

#define MAX_KERNEL_SIZE 255

uniform sampler2D child_texture;
uniform vec2 child_size;

uniform sampler2D blur_texture;
uniform float blur_sigma;
uniform float blur_direction; // 0 for horizontal, 1 for vertical

uniform vec4 tint_color;

out vec4 frag_color;

void main() {
  vec2 uv = FlutterFragCoord().xy / child_size;

  // When Impeller uses the OpenGL(ES) backend the y-axis is reversed, so a
  // shader used via ImageFilter.shader renders upside-down unless we invert it.
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif

  // Squaring the blur texture value makes it look more consistent?
  float blur_value = pow(texture(blur_texture, uv).r, 2.0);
  float sigma = blur_sigma * blur_value;
  vec2 dir = blur_direction == 0.0 ? vec2(1.0, 0.0) : vec2(0.0, 1.0);

  if (sigma < 1e-5) {
    frag_color = texture(child_texture, uv);
    return;
  }

  int kernel_radius = int(ceil(3.0 * sigma));
  int kernel_size = 2 * kernel_radius + 1;
  if (kernel_size > MAX_KERNEL_SIZE) {
    kernel_radius = MAX_KERNEL_SIZE / 2;
    kernel_size = MAX_KERNEL_SIZE;
  }

  float total_weight = 0.0;

  vec4 color = vec4(0);
  for (int i = 0; i < MAX_KERNEL_SIZE; i++) {
    if (i >= kernel_size) break;

    int v = i - kernel_radius;
    float weight = exp(-float(v * v) / (2.0 * sigma * sigma));
    total_weight += weight;

    vec2 offset = vec2(float(v)) / child_size;
    offset *= dir;

    color += texture(child_texture, uv + offset) * weight;
  }

  vec4 blurred = color / total_weight;
  float tint_strength = blur_value * tint_color.a;
  frag_color = mix(blurred, tint_color, tint_strength);
}