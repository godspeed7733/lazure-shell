#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float radius;
    vec2 origin;
    vec2 screenSize;
    float srcScale;
    float strength;
    float amp;
    float blur;
    vec4 tint;
    float hover;
    float full;
    float legible;
    float contrast;
    float dither;
};
layout(binding = 1) uniform sampler2D src;

const int   N    = 16;
const vec3  LUMA = vec3(0.2126, 0.7152, 0.0722);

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
    vec2 p  = qt_TexCoord0 * itemSize;
    vec2 hs = itemSize * 0.5;
    vec2 q  = p - hs;
    float h = min(hs.x, hs.y);
    float r = min(radius, h);

    float sd  = roundBox(q, hs, r);
    float cov = clamp(0.5 - sd, 0.0, 1.0);
    if (cov <= 0.0) { fragColor = vec4(0.0); return; }

    float t = max(-sd, 0.0);
    vec2  g = sdfNormal(q, hs, r);

    float W = min(20.0, 0.47 * h);
    float A = min(amp, 2.0 * h) * strength;

    float R   = 2.2 * blur;
    float ue  = clamp(1.0 - max(t, 0.5) / W, 0.0, 0.999);
    float gap = max(R * sqrt(3.14159265 / float(N)), 2.0 * A / W * ue / sqrt(1.0 - ue * ue) / float(N));
    float lod = max(log2(gap * srcScale), 0.0);
    vec3  col = vec3(0.0);
    float ws  = 0.0;
    for (int i = 0; i < N; i++) {
        float f  = (float(i) + 0.5) / float(N);
        float th = float(i) * 2.3999632;
        float tj = max(t + fract(float(i) * 0.61803399 + 0.5) - 0.5, 0.0);
        float u  = clamp(1.0 - tj / W, 0.0, 1.0);
        float D  = A * (1.0 - sqrt(1.0 - u * u));
        vec2  at = origin + p - g * D + sqrt(f) * R * vec2(cos(th), sin(th));
        float w  = exp(-2.42 * f);
        col += w * textureLod(src, at / screenSize, lod).rgb;
        ws  += w;
    }
    col /= ws;

    col = max(mix(vec3(dot(col, LUMA)), col, 1.65), 0.0);
    col = mix(col, tint.rgb, tint.a);

    float L = dot(col, LUMA);
    col *= mix(1.0, pow(0.45, clamp(contrast, 0.0, 2.0)), smoothstep(0.22, 0.72, L) * legible);

    col = mix(col, vec3(1.0), hover * 0.055);
    col += (fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5) * dither * (1.5 / 255.0);

    float a = full > 0.5 ? 1.0 : smoothstep(0.0, 0.5, 1.0 - t / W);
    fragColor = vec4(clamp(col, 0.0, 1.0) * a, a) * cov * qt_Opacity;
}
