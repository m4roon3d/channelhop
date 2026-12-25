#version 460 core
// The globe: one shaded sphere, lit by where the sun really is. Same picture as globe.js on the web.
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 c;   // centre
uniform float R;  // radius
uniform vec2 v;   // longitude and latitude facing us
uniform vec3 S;   // direction of the sun
uniform float H;  // height of the sky behind
uniform sampler2D T; // red is land, green is shallow water, blue is city light

out vec4 frag;

vec3 world(vec3 p) {
  float a = cos(v.y), b = sin(v.y);
  p = vec3(p.x, p.y * a + p.z * b, p.z * a - p.y * b);
  a = cos(v.x);
  b = sin(v.x);
  return vec3(p.x * a + p.z * b, p.y, p.z * a - p.x * b);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec2 p = vec2(at.x - c.x, c.y - at.y) / R;
  float r = length(p), y = clamp(at.y / H, 0.0, 1.0);
  vec3 deep = vec3(7.0, 15.0, 44.0) / 255.0, mid = vec3(10.0, 20.0, 54.0) / 255.0, ground = vec3(12.0, 24.0, 64.0) / 255.0;
  vec3 o = y < 0.6 ? mix(deep, mid, y / 0.6) : mix(mid, ground, (y - 0.6) / 0.4);

  // Air around the edge, blue by day and peach at dusk
  vec3 rim = normalize(vec3(p, 0.02));
  float ds = dot(world(rim), S);
  float lit = smoothstep(-0.35, 0.35, ds), dk = exp(-(ds / 0.28) * (ds / 0.28));
  vec3 air = mix(vec3(0.10, 0.17, 0.46), vec3(0.36, 0.68, 1.0), lit);
  air = mix(air, vec3(1.0, 0.55, 0.50), dk * 0.8);
  o += air * exp(-max(r - 1.0, 0.0) * 13.0) * 0.62 * (0.25 + 0.9 * max(lit, dk * 0.9));

  float edge = 1.0 - smoothstep(1.0 - 1.2 / R, 1.0 + 1.2 / R, r);
  if (edge > 0.0) {
    vec3 n = vec3(p, sqrt(max(0.0, 1.0 - r * r))), w = world(n);
    vec2 uv = vec2(atan(w.x, w.z) / 6.2831853 + 0.5, 0.5 - asin(clamp(w.y, -1.0, 1.0)) / 3.14159265);
    vec3 t = texture(T, uv).rgb;
    float d = dot(w, S), land = smoothstep(0.38, 0.62, t.r);
    vec3 sea = mix(vec3(0.07, 0.30, 0.72), vec3(0.14, 0.52, 0.90), n.z) + t.g * vec3(0.10, 0.20, 0.10);
    vec3 dry = mix(vec3(0.93, 0.70, 0.55), vec3(1.0, 0.90, 0.76), smoothstep(-0.1, 0.9, d));
    vec3 D = mix(sea, dry, land) * (0.80 + 0.26 * max(d, 0.0));
    vec3 N = mix(vec3(0.035, 0.07, 0.21) + t.g * vec3(0.01, 0.02, 0.05), vec3(0.10, 0.17, 0.42), land);
    // Day, then peach, then rose, then night
    vec3 A = mix(vec3(0.96, 0.62, 0.60), vec3(1.0, 0.76, 0.60), land);
    vec3 C = mix(vec3(0.50, 0.20, 0.46), vec3(0.80, 0.33, 0.46), land);
    float day = smoothstep(-0.02, 0.30, d);
    vec3 col = mix(N, C, smoothstep(-0.20, -0.05, d));
    col = mix(col, A, smoothstep(-0.09, 0.07, d));
    col = mix(col, D, day);
    col += vec3(1.0, 0.80, 0.52) * t.b * (1.0 - day) * 1.5;
    float g = 1.0 - n.z, f = g * g * g;
    col = mix(col, air * 1.05, f * 0.75 * (0.3 + 0.7 * max(lit, dk)));
    col += (hash(at) - 0.5) * 0.012;
    o = mix(o, col, edge);
  }
  frag = vec4(clamp(o, 0.0, 1.0), 1.0);
}
