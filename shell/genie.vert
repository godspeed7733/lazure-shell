#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    vec2 itemSize;
    vec2 target;
    float targetW;
};

float sideCurve(float x)
{
    const float c1 = 0.055;
    const float c2 = 0.2965;
    float mx = 1.0 - x;
    return 3.0 * mx * mx * x * c1 + 3.0 * mx * x * x * c2 + x * x * x;
}

float smooth01(float x) { return x * x * (3.0 - 2.0 * x); }

void main()
{
    vec2 uv = qt_MultiTexCoord0;
    float u = uv.x;
    float v = uv.y;

    const float leadFrac  = 0.58;
    const float trailFrac = 0.38;

    float sLead  = smooth01(clamp(t / leadFrac, 0.0, 1.0));
    float sTrail = smooth01(clamp((t - trailFrac) / (1.0 - trailFrac), 0.0, 1.0));

    float bEnd   = target.y;
    float bLead  = mix(itemSize.y, bEnd, sLead);
    float bTrail = mix(0.0,        bEnd, sTrail);
    float b      = mix(bTrail, bLead, v);

    float depth = max(1.0, bEnd);
    float c     = sideCurve(clamp(b / depth, 0.0, 1.0)) * sLead;

    float aL = mix(0.0,         target.x - targetW * 0.5, c);
    float aR = mix(itemSize.x,  target.x + targetW * 0.5, c);
    float a  = mix(aL, aR, u);

    qt_TexCoord0 = uv;
    gl_Position = qt_Matrix * vec4(a, b, 0.0, 1.0);
}
