#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uYaw;
uniform float uPitch;
uniform float uLift;
uniform float uBlink;
uniform float uEmphasis;

out vec4 fragColor;

const float noHit = 100.0;
const vec3 shellCenter = vec3(0.0, 0.12, 0.0);
const vec3 shellRadii = vec3(0.83, 0.695, 0.65);
const vec3 rimCenter = vec3(0.0, 0.075, 0.396);
const vec3 rimRadii = vec3(0.706, 0.507, 0.378);
const vec3 visorCenter = vec3(0.0, 0.09, 0.451);
const vec3 visorRadii = vec3(0.637, 0.439, 0.353);
const vec3 earRadii = vec3(0.235, 0.272, 0.283);
const vec3 jawCenter = vec3(0.0, -0.461, 0.0);
const vec3 jawRadii = vec3(0.426, 0.143, 0.349);

vec3 toLocal(vec3 v) {
  float c = cos(uYaw);
  float s = sin(uYaw);
  v = vec3(c * v.x - s * v.z, v.y, s * v.x + c * v.z);
  c = cos(uPitch);
  s = sin(uPitch);
  return vec3(v.x, c * v.y + s * v.z, -s * v.y + c * v.z);
}

// Intersect the camera ray with a unit sphere in the ellipsoid's local space.
float ellipsoid(vec3 o, vec3 d, vec3 center, vec3 radius) {
  vec3 q = (o - center) / radius;
  vec3 v = d / radius;
  float a = dot(v, v);
  float b = dot(q, v);
  float det = b * b - a * (dot(q, q) - 1.0);
  if (det < 0.0) return noHit;
  float t = (-b - sqrt(det)) / a;
  return t > 0.0 ? t : noHit;
}

vec3 normalAt(vec3 point, vec3 center, vec3 radius) {
  return normalize((point - center) / (radius * radius));
}

float shapeArc(vec2 p, float span, float height) {
  float x = clamp(p.x, -span, span);
  float y = height * (1.0 - x * x / (span * span));
  return length(p - vec2(x, y));
}

vec3 face(vec3 p, vec3 n, vec3 view) {
  float grazing = pow(1.0 - max(0.0, dot(n, view)), 2.7);
  float reflected = pow(max(0.0, dot(n, normalize(vec3(-0.5, 0.7, 1.0)) )), 8.0);
  vec3 dark = vec3(0.009, 0.032, 0.086);
  vec3 blue = dark + reflected * vec3(0.07, 0.19, 0.34) + grazing * vec3(0.03, 0.33, 0.54);
  float lowerGlow = exp(-14.0 * abs(p.y + 0.27)) * 0.18;
  blue += lowerGlow * vec3(0.05, 0.28, 0.72);

  float eyeHeight = mix(0.092, -0.009, uBlink);
  float eye = shapeArc(vec2(abs(p.x) - 0.225, p.y - 0.114), 0.095, eyeHeight);
  float smile = shapeArc(vec2(p.x, -p.y - 0.066), 0.092, 0.054);
  float cheeks = length(vec2(abs(p.x) - 0.345, p.y + 0.022)) * 1.35;
  float ink = min(eye, smile);
  float line = 1.0 - smoothstep(0.010, 0.017, ink);
  float glow = exp(-23.0 * ink) * 0.53;
  return blue + line * vec3(0.69, 0.95, 1.0)
      + glow * vec3(0.10, 0.77, 1.0)
      + exp(-34.0 * cheeks) * vec3(0.06, 0.25, 0.65);
}

void main() {
  vec2 uv = (FlutterFragCoord().xy - 0.5 * uSize) / uSize.y;
  uv.y = -uv.y;
  vec3 origin = toLocal(vec3(0.0, -uLift, 4.7));
  vec3 viewRay = toLocal(normalize(vec3(uv, -2.09)));

  float t = ellipsoid(origin, viewRay, shellCenter, shellRadii);
  vec3 center = shellCenter;
  vec3 radius = shellRadii;
  int material = 0;

  float h = ellipsoid(origin, viewRay, rimCenter, rimRadii);
  if (h < t) { t = h; center = rimCenter; radius = rimRadii; material = 1; }
  h = ellipsoid(origin, viewRay, visorCenter, visorRadii);
  if (h < t) { t = h; center = visorCenter; radius = visorRadii; material = 2; }
  vec3 leftEar = vec3(-0.746, 0.074, -0.018);
  h = ellipsoid(origin, viewRay, leftEar, earRadii);
  if (h < t) { t = h; center = leftEar; radius = earRadii; material = 3; }
  vec3 rightEar = vec3(0.746, 0.074, -0.018);
  h = ellipsoid(origin, viewRay, rightEar, earRadii);
  if (h < t) { t = h; center = rightEar; radius = earRadii; material = 3; }
  h = ellipsoid(origin, viewRay, jawCenter, jawRadii);
  if (h < t) { t = h; center = jawCenter; radius = jawRadii; material = 4; }

  if (t == noHit) {
    fragColor = vec4(0.0);
    return;
  }

  vec3 p = origin + viewRay * t;
  vec3 view = -viewRay;
  vec3 n = normalAt(p, center, radius);
  if (material == 2) {
    fragColor = vec4(clamp(face(p, n, view), 0.0, 1.0), 1.0);
    return;
  }

  vec3 key = toLocal(normalize(vec3(-0.56, 0.82, 0.65)));
  vec3 rim = toLocal(normalize(vec3(0.85, 0.33, -0.70)));
  float illumination = max(0.0, dot(n, key));
  float highlight = pow(max(0.0, dot(n, normalize(key + view))), 26.0);
  float edge = pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 2.4);
  float rimLight = pow(max(0.0, dot(n, rim)), 2.0);
  float reflectedStrip = dot(n, toLocal(normalize(vec3(-0.63, 0.76, 0.18))));
  float clearcoat = exp(-32.0 * abs(reflectedStrip - 0.81));
  vec3 lightBlue = vec3(0.32, 0.61, 0.93);
  vec3 color = mix(vec3(0.035, 0.13, 0.33), lightBlue, illumination * 0.95);
  color += highlight * vec3(0.55, 0.68, 0.83)
      + rimLight * vec3(0.22, 0.18, 0.39)
      + edge * vec3(0.08, 0.36, 0.64);

  if (material == 0) {
    color += clearcoat * vec3(0.20, 0.34, 0.40)
        + edge * max(0.0, n.y + 0.18) * vec3(0.10, 0.25, 0.32);
  } else if (material == 1) {
    float visorBend = length((p.xy - visorCenter.xy) / visorRadii.xy);
    float lightBead = exp(-24.0 * abs(visorBend - 1.06)) * (0.45 + 0.55 * max(n.y, 0.0));
    color = color * 0.68 + vec3(0.015, 0.11, 0.24)
        + highlight * vec3(0.28, 0.72, 0.88)
        + lightBead * vec3(0.16, 0.56, 0.71);
  } else if (material == 3) {
    float dial = length((p - center).yz / earRadii.yz);
    float ring = exp(-34.0 * abs(dial - 0.79));
    color = color * 0.40 + vec3(0.04, 0.19, 0.36) + ring * vec3(0.20, 0.76, 1.0);
  } else if (material == 4) {
    color = color * 0.58 + vec3(0.025, 0.17 + uEmphasis * 0.10, 0.29);
  }
  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
