#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float mode;
    float strength;
};

layout(binding = 1) uniform sampler2D source;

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
    if (mode > 0.5) {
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
