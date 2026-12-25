#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float pad;
    vec2 rectSize;
    vec2 oldSize;
    vec2 newSize;
    float mixK;
    float radius;
    float shadow;
};
layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;

float box(vec2 p)
{
    vec2 q = abs(p - rectSize * 0.5) - rectSize * 0.5 + radius;
    vec2 o = max(q, 0.0);
    return pow(pow(o.x, 3.3) + pow(o.y, 3.3), 1.0 / 3.3) + min(max(q.x, q.y), 0.0) - radius;
}

void main()
{
    vec2 p = qt_TexCoord0 * (rectSize + 2.0 * pad) - pad;
    float d = box(p);
    float inside = clamp(0.5 - d / max(fwidth(d), 0.001), 0.0, 1.0);

    vec2 ko = rectSize / max(oldSize, vec2(1.0)), kn = rectSize / max(newSize, vec2(1.0));
    vec4 a = texture(oldTex, p / (oldSize * max(ko.x, ko.y)));
    vec4 b = texture(newTex, p / (max(newSize, vec2(1.0)) * max(1.0, max(kn.x, kn.y))));
    vec4 c = mix(a, b, mixK * smoothstep(0.0, 0.05, b.a));

    float s = shadow * pow(clamp(1.0 - box(p - vec2(0.0, 8.0)) / 30.0, 0.0, 1.0), 3.0);
    fragColor = (c * inside + vec4(0.0, 0.0, 0.0, s) * (1.0 - inside)) * qt_Opacity;
}
