#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    vec2 itemSize;
    vec2 target;
    float targetW;
};
layout(binding = 1) uniform sampler2D src;
void main()
{
    float fade = 1.0 - smoothstep(0.92, 1.0, t);
    fragColor = texture(src, qt_TexCoord0) * qt_Opacity * fade;
}
