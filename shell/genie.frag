#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    vec2 itemSize;
    vec4 dst;
    vec2 texSize;
    float dockTop;
    float radius;
    float mode;
};
layout(binding = 1) uniform sampler2D src;

float wave(float x) { return 0.5 - 0.5 * cos(3.14159265 * clamp(x, 0.0, 1.0)); }

void main()
{
    vec2 uv = qt_TexCoord0;
    vec2 dx = dFdx(uv), dy = dFdy(uv);

    float side  = wave(t / 0.45);
    float slide = wave((t - 0.28) / 0.72);
    float yMove = slide * dst.y + uv.y * itemSize.y;
    float yDone = dst.y + uv.y * dst.w;
    float y = yMove + side * min(0.0, yDone - yMove);

    float done  = mode < 1.5 ? smoothstep(-1.0, 1.0, yMove - yDone) : 0.0;
    float glass = smoothstep(dockTop - 1.0, dockTop + 1.0, y) * (1.0 - done);

    float lx = length(dx * texSize), ly = length(dy * texSize);
    vec2 axis = lx > ly ? dx : dy;
    float n = clamp(ceil(max(lx, ly) / max(min(lx, ly), 1.0)), 1.0, 8.0);
    float bias = 3.0 * glass - log2(n);
    vec4 c = vec4(0.0);
    for (int i = 0; i < 8; i++) {
        if (float(i) >= n) break;
        c += texture(src, uv + axis * ((float(i) + 0.5) / n - 0.5), bias);
    }
    c /= n;

    vec2 q = max(abs(uv - 0.5) * itemSize - itemSize * 0.5 + radius, 0.0);
    float d = pow(pow(q.x, 3.3) + pow(q.y, 3.3), 1.0 / 3.3) - radius;
    float cov = clamp(0.5 - d / max(fwidth(d), 0.001), 0.0, 1.0);
    float edge = clamp(min(uv.x, 1.0 - uv.x) / max(fwidth(uv.x), 0.00001), 0.0, 1.0);
    cov *= mix(1.0, edge, smoothstep(0.0, 0.1, side));

    float a = mix(1.0, 0.75 * smoothstep(0.6, 1.0, side), glass);
    if (mode < 0.5) a *= 1.0 - smoothstep(0.9, 1.0, t);
    fragColor = c * cov * a * qt_Opacity;
}
