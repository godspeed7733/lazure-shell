#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float mode;
    float strength;
    vec4 tint;
    float bright;
    float dark;
};

layout(binding = 1) uniform sampler2D source;

vec3 ramp(vec3 T, float l)
{
    vec3 lo = T * 0.14;
    vec3 hi = mix(T, vec3(1.0), 0.90);
    l = clamp(l, 0.0, 1.0);
    return l < 0.5 ? mix(lo, T, l * 2.0) : mix(T, hi, (l - 0.5) * 2.0);
}

void main()
{
    vec4 p = texture(source, qt_TexCoord0);
    float a = p.a;
    if (a < 0.002) { fragColor = vec4(0.0); return; }
    vec3 c = p.rgb / a;
    float L = dot(c, vec3(0.2126, 0.7152, 0.0722));

    vec2 sp[8] = vec2[8](vec2(0.14, 0.5), vec2(0.86, 0.5), vec2(0.5, 0.14), vec2(0.5, 0.86),
                         vec2(0.2, 0.2), vec2(0.8, 0.2), vec2(0.2, 0.8), vec2(0.8, 0.8));
    vec3 bgSum = vec3(0.0); float wSum = 0.0;
    for (int i = 0; i < 8; i++) {
        vec4 q = texture(source, sp[i]);
        if (q.a > 0.6) { bgSum += q.rgb / q.a; wSum += 1.0; }
    }
    float has = clamp((wSum - 2.0) / 4.0, 0.0, 1.0);
    vec3 bg = wSum > 0.5 ? bgSum / wSum : c;

    vec3 o = c;
    if (mode > 2.5) {
        float Lb = dot(bg, vec3(0.2126, 0.7152, 0.0722));
        float dist = clamp(max(abs(L - Lb) * 1.6, length(c - bg) * 0.9), 0.0, 1.0);
        float g = mix(clamp(0.55 + L * 0.6, 0.0, 1.0), dist, has);
        vec3 glyph = dark > 0.5 ? vec3(0.98) : vec3(0.20, 0.21, 0.24);
        vec3 frost = dark > 0.5 ? vec3(0.62, 0.64, 0.70) : vec3(0.97, 0.98, 1.0);
        vec3 oc = mix(frost, glyph, g);
        float ao = a * mix(dark > 0.5 ? 0.30 : 0.55, 1.0, g) * mix(1.0, 0.85, 1.0 - clamp(strength, 0.0, 1.0));
        fragColor = vec4(oc * ao, ao) * qt_Opacity;
        return;
    } else if (mode > 1.5) {
        float Lb = dot(bg, vec3(0.2126, 0.7152, 0.0722));
        float dist = clamp(max(abs(L - Lb) * 1.5, length(c - bg) * 0.8), 0.0, 1.0);
        const float fixedBright = 0.5;
        float bgT, glT, loF, hiF;
        if (dark > 0.5) { bgT = mix(0.10, 0.40, fixedBright); glT = 0.97; loF = 0.34; hiF = 0.97; }
        else            { bgT = mix(0.62, 0.92, fixedBright); glT = 0.10; loF = 0.12; hiF = 0.70; }
        float Tb = bgT + (glT - bgT) * dist + (L - Lb) * 0.45 * (1.0 - dist);
        float Tf = mix(loF, hiF, clamp(L, 0.0, 1.0));
        float tone = clamp(mix(Tf, Tb, has), 0.0, 1.0);
        vec3 col = ramp(tint.rgb, tone);
        o = col;
    } else if (mode > 0.5) {
        float dist = clamp(length(c - bg) * 1.35, 0.0, 1.0);
        float Lo = 0.11 + 0.84 * dist;
        float Lf = 0.32 + 0.63 * L;
        float Lk = mix(Lf, Lo, has);
        vec3 chroma = (c - vec3(L)) * 0.10 * dist;
        o = clamp(vec3(Lk) + chroma * (0.4 + Lk), 0.0, 1.0);
        o = mix(c, o, clamp(strength, 0.0, 1.0));
    }
    fragColor = vec4(o * a, a) * qt_Opacity;
}
