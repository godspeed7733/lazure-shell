#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec2 origin;
    vec2 screenSize;
    float bevel;
    float amp;
    float blur;
    float rim;
    vec4 tintTop;
    vec4 tintBot;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D back;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

void main()
{
    vec2 uv = qt_TexCoord0;
    float a = texture(source, uv).a;
    if (a < 0.003) { fragColor = vec4(0.0); return; }
    vec2 px = 1.0 / itemSize;

    vec2  m = vec2(0.0), me = vec2(0.0);
    float mean = 0.0;
    float lod = max(log2(bevel * 0.5), 0.0);
    for (int i = 0; i < 12; i++) {
        float th = float(i) * 0.5235988;
        vec2  d  = vec2(cos(th), sin(th));
        float s1 = textureLod(source, uv + d * bevel * 0.55 * px, lod).a;
        float s2 = textureLod(source, uv + d * bevel * px, lod).a;
        mean += s1 + s2;
        m    -= d * (s1 + s2);
        me   -= d * texture(source, uv + d * 1.2 * px).a;
    }
    mean /= 24.0;
    float len = length(m);
    vec2  g   = len > 1e-4 ? m / len : vec2(0.0);
    float u   = clamp(2.0 - 2.0 * mean, 0.0, 1.0) * smoothstep(0.0, 2.0, len);
    float D   = amp * (1.0 - sqrt(1.0 - u * u * 0.98));

    vec3  col = vec3(0.0);
    float ws  = 0.0;
    float bl  = max(log2(blur * 0.8), 0.0);
    for (int i = 0; i < 12; i++) {
        float f  = (float(i) + 0.5) / 12.0;
        float th = float(i) * 2.3999632;
        vec2  at = origin + uv * itemSize - g * D + sqrt(f) * 2.0 * blur * vec2(cos(th), sin(th));
        float w  = exp(-2.0 * f);
        col += w * textureLod(back, at / screenSize, bl).rgb;
        ws  += w;
    }
    col /= ws;
    col = max(mix(vec3(dot(col, LUMA)), col, 1.65), 0.0);
    vec4 tn = mix(tintTop, tintBot, clamp(uv.y, 0.0, 1.0));
    col = mix(col, tn.rgb, tn.a);

    float e  = clamp(length(me) / 3.0, 0.0, 1.0);
    vec2  n  = length(me) > 1e-3 ? normalize(me) : vec2(0.0);
    float up = abs(n.y * n.y * n.y);
    col += rim * (e * (0.16 + 0.34 * up) + u * u * 0.10 * abs(g.y));

    fragColor = vec4(clamp(col, 0.0, 1.0) * a, a) * qt_Opacity;
}
