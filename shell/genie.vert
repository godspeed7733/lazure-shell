#version 440
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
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

float wave(float x) { return 0.5 - 0.5 * cos(3.14159265 * clamp(x, 0.0, 1.0)); }

void main()
{
    vec2 uv = qt_MultiTexCoord0;
    float side  = wave(t / 0.45);
    float slide = wave((t - 0.28) / 0.72);

    float yMove = slide * dst.y + uv.y * itemSize.y;
    float yDone = dst.y + uv.y * dst.w;
    float y = yMove + side * min(0.0, yDone - yMove);

    float c = side * wave(y / max(dst.y, 1.0));
    float x = mix(mix(0.0, dst.x, c), mix(itemSize.x, dst.x + dst.z, c), uv.x);

    qt_TexCoord0 = uv;
    gl_Position = qt_Matrix * vec4(x, y, 0.0, 1.0);
}
