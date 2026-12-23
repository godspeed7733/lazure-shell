#version 440
// Rounded-box distance / normal set-up follows MacShell's liquidglass.frag (https://github.com/0-ss/MacShell),
// Copyright (c) 2026 Rickky, MIT License (see THIRD_PARTY.md).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float radius;
    float rim;
    float grain;
    float pad;
    float shadow;
};

float hash12(vec2 p)
{
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float roundBox(vec2 q, vec2 hs, float r)
{
    r = max(r, 0.01);
    float R = clamp(1.528665 * r, 0.01, max(min(hs.x, hs.y), 0.01));
    float n = -1.0 / log2(1.0 - 0.292893 * min(r / R, 1.0));
    vec2  d = abs(q) - (hs - R);
    vec2  a = max(d, 0.0) / R;
    float p = pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
    float grad = p > 1e-3 ? length(pow(a / p, vec2(n - 1.0))) : 1.0;
    return (p - 1.0) * R / mix(1.0, grad, min(p, 1.0)) + min(max(d.x, d.y), 0.0);
}

vec2 sdfNormal(vec2 q, vec2 hs, float r)
{
    const float e = 0.5;
    return normalize(vec2(roundBox(q + vec2(e, 0.0), hs, r) - roundBox(q - vec2(e, 0.0), hs, r),
                          roundBox(q + vec2(0.0, e), hs, r) - roundBox(q - vec2(0.0, e), hs, r))
                     + vec2(1e-6));
}

void main()
{
    vec2 p  = qt_TexCoord0 * (itemSize + vec2(2.0 * pad)) - vec2(pad);
    vec2 hs = itemSize * 0.5;
    vec2 q  = p - hs;
    float r = min(radius, min(hs.x, hs.y));

    float sd  = roundBox(q, hs, r);
    float cov = clamp(0.5 - sd, 0.0, 1.0);

    float sh = 0.0;
    if (shadow > 0.0 && cov < 1.0) {
        float drop = pad * 0.20;
        float sds  = roundBox(q - vec2(0.0, drop), hs, r);
        float f    = clamp(1.0 - max(sds, 0.0) / (pad - drop - 1.0), 0.0, 1.0);
        sh = shadow * f * f * f;
    }
    if (cov <= 0.0) { fragColor = vec4(0.0, 0.0, 0.0, sh) * qt_Opacity; return; }

    float t = max(-sd, 0.0);
    vec2  n = sdfNormal(q, hs, r);

    float line = 1.0 - smoothstep(0.5, 1.6, t);
    float up   = abs(n.y * n.y * n.y);
    float side = n.x * n.x * n.x * n.x;

    float light = rim * (line * (0.05 + 0.12 * up) + exp(-t / 2.5) * 0.035 * up);
    float dark  = line * 0.20 * side;

    if (grain > 0.0) light += max(hash12(gl_FragCoord.xy) + hash12(gl_FragCoord.xy * 1.7 + 17.0) - 1.0, 0.0) * grain;

    vec4 body = vec4(vec3(light), dark);
    fragColor = (body * cov + vec4(0.0, 0.0, 0.0, sh) * (1.0 - cov)) * qt_Opacity;
}
