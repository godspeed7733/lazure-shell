#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    float level;
    float mode;
    float aspect;
};

void main()
{
    vec2 uv = qt_TexCoord0;
    float x = uv.x * aspect;
    float y = 1.0 - uv.y;
    float sp = mix(0.35, 1.1, mode);
    float w1 = sin(x * 2.1 + t * sp * 1.3);
    float w2 = sin(x * 3.7 - t * sp * 0.9 + 1.7);
    float w3 = sin(x * 1.3 + t * sp * 0.6 + 4.0);
    float h = 0.15 + 0.06 * (w1 * 0.5 + 0.5) + 0.05 * (w2 * 0.5 + 0.5) + 0.85 * level;
    float a = exp(-y / max(h, 0.05) * 2.2);
    a *= 0.55 + 0.45 * (0.5 + 0.5 * w3);
    vec3 teal   = vec3(0.18, 0.90, 0.78);
    vec3 violet = vec3(0.54, 0.36, 1.00);
    vec3 coral  = vec3(1.00, 0.48, 0.35);
    float p = fract(uv.x * 0.9 + t * sp * 0.05 + 0.15 * w2);
    vec3 c = p < 0.333 ? mix(teal, violet, p * 3.0)
           : p < 0.666 ? mix(violet, coral, (p - 0.333) * 3.0)
                       : mix(coral, teal, (p - 0.666) * 3.0);
    c = mix(c, vec3(1.0), 0.25 * exp(-y * 40.0));
    fragColor = vec4(c * a, a) * qt_Opacity;
}
