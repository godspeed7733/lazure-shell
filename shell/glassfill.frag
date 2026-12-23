#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float radius;
    vec4 fill;
    float hover;
};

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

void main()
{
    vec2 p  = qt_TexCoord0 * itemSize;
    vec2 hs = itemSize * 0.5;
    float r = min(radius, min(hs.x, hs.y));
    float sd = roundBox(p - hs, hs, r);
    float aa = max(fwidth(sd), 1e-4);
    float cov = clamp(0.5 - sd, 0.0, 1.0);
    if (cov <= 0.0) { fragColor = vec4(0.0); return; }

    float ha = hover * 0.055;
    vec4 c = vec4(vec3(ha), ha) + vec4(fill.rgb * fill.a, fill.a) * (1.0 - ha);
    fragColor = c * cov * qt_Opacity;
}
