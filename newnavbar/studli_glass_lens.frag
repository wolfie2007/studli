#version 460 core
#include <flutter/runtime_effect.glsl>

// Liquid-glass droplet lens, used via BackdropFilter + ImageFilter.shader.
//
// The filtered region is the droplet's own bounding box, so everything here is
// relative to that box (no absolute positions, no devicePixelRatio maths).
// Every effect is multiplied by uEnergy, so at uEnergy == 0 this shader is an
// exact pass-through. That is what lets Dart mount/unmount it with no visible pop.

// ---- set by the engine, NEVER from Dart (float indices 0 and 1) ------------
uniform vec2 uSize;
uniform sampler2D uTex;

// ---- set from Dart (float indices start at 2) ------------------------------
uniform float uEnergy;  // 2: 0..1  how alive the droplet is (motion + press)
uniform float uVel;     // 3: -1..1 horizontal velocity, + = moving right
uniform float uPress;   // 4: 0..1  finger down
uniform float uRadius;  // 5: corner radius as a fraction of height (0.5 = pill)

out vec4 fragColor;

float sdRoundRect(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + vec2(r);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec4 backdrop(vec2 uv) {
  uv = clamp(uv, vec2(0.002), vec2(0.998));
#ifdef IMPELLER_TARGET_OPENGLES
  // On OpenGLES the engine texture is flipped vertically.
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTex, uv);
}

vec2 toUv(vec2 p, vec2 scale) {
  return p / scale + 0.5;
}

// Where to sample the backdrop for this fragment. Samples pulled INWARD
// (toward the centre) magnify the content; pulling harder near the rim
// gives the bent-glass edge. Both are scaled by energy.
vec2 warp(vec2 p, vec2 n, float bendDist, float mag, float s) {
  vec2 q = p * (1.0 - mag * s) - n * bendDist * s;
  q.x -= uVel * 0.10 * uEnergy;  // content trails slightly behind the motion
  return q;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec4 base = backdrop(uv);

  // Work in "half-height" units: y in [-1, 1], x in [-aspect, aspect].
  float aspect = uSize.x / uSize.y;
  vec2 scale = vec2(aspect, 1.0) * 2.0;
  vec2 p = (uv - 0.5) * scale;
  vec2 halfSize = vec2(aspect, 1.0);
  float r = clamp(uRadius * 2.0, 0.0, 1.0);

  float d = sdRoundRect(p, halfSize, r);  // < 0 inside the droplet
  float inside = 1.0 - smoothstep(-0.03, 0.0, d);
  if (inside <= 0.0) {
    fragColor = base;
    return;
  }

  // Outward normal from the signed distance field.
  const float e = 0.01;
  vec2 g = vec2(
      sdRoundRect(p + vec2(e, 0.0), halfSize, r) -
          sdRoundRect(p - vec2(e, 0.0), halfSize, r),
      sdRoundRect(p + vec2(0.0, e), halfSize, r) -
          sdRoundRect(p - vec2(0.0, e), halfSize, r));
  vec2 n = length(g) > 1e-5 ? normalize(g) : vec2(0.0);

  float amt = clamp(uEnergy, 0.0, 1.0);
  float depth = -d;                                   // distance inside the rim
  float edge = 1.0 - smoothstep(0.0, 0.60, depth);    // 1 at rim, 0 inside
  float bend = edge * edge;                           // concentrate at the rim
  float bendDist = bend * 0.42 * amt * (1.0 + 0.35 * uPress);
  float mag = 0.16 * amt;
  float ca = 0.18;                                    // chromatic split

  vec3 col;
  col.r = backdrop(toUv(warp(p, n, bendDist, mag, 1.0 - ca * amt), scale)).r;
  col.g = backdrop(toUv(warp(p, n, bendDist, mag, 1.0), scale)).g;
  col.b = backdrop(toUv(warp(p, n, bendDist, mag, 1.0 + ca * amt), scale)).b;

  // Fresnel-ish rim light from the top-left + soft inner glow + tiny lift.
  vec2 light = normalize(vec2(-0.55, -0.85));
  float facing = clamp(dot(n, light) * 0.5 + 0.5, 0.0, 1.0);
  float rim = 1.0 - smoothstep(0.0, 0.11, depth);
  float spec = rim * (0.20 + 0.80 * facing * facing) * amt;
  float glow = bend * 0.10 * (0.4 + 0.6 * facing) * amt;
  float lift = 0.05 * amt;

  vec3 hi = vec3(spec * 0.60 + glow + lift) * base.a;
  col = min(col + hi, vec3(base.a));  // keep premultiplied alpha valid

  fragColor = vec4(mix(base.rgb, col, inside), base.a);
}
