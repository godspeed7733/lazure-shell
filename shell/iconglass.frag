#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float mode;
    float strength;
    vec4 tint;
    float dark;
    vec2 itemSize;
    vec2 origin;
    vec2 screenSize;
    float amount;
};

layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D bg;

vec3 ramp(vec3 T, float l)
{
    vec3 lo = T * 0.14;
    vec3 hi = mix(T, vec3(1.0), 0.90);
    l = clamp(l, 0.0, 1.0);
    return l < 0.5 ? mix(lo, T, l * 2.0) : mix(T, hi, (l - 0.5) * 2.0);
}

vec3 soft(vec2 uv, float r)
{
    vec2 t = r / screenSize;
    vec3 s = texture(bg, uv).rgb * 0.36;
    s += texture(bg, uv + vec2( t.x, 0.0)).rgb * 0.16;
    s += texture(bg, uv + vec2(-t.x, 0.0)).rgb * 0.16;
    s += texture(bg, uv + vec2(0.0,  t.y)).rgb * 0.16;
    s += texture(bg, uv + vec2(0.0, -t.y)).rgb * 0.16;
    return s;
}

void main()
{
    vec4 p = texture(source, qt_TexCoord0);
    float a = p.a;
    if (a < 0.004) { fragColor = vec4(0.0); return; }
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
    vec3 bgc = wSum > 0.5 ? bgSum / wSum : c;
    float Lb = dot(bgc, vec3(0.2126, 0.7152, 0.0722));

    float distRaw = clamp(max(abs(L - Lb) * 1.6, length(c - bgc) * 0.9), 0.0, 1.0);

    float side = min(itemSize.x, itemSize.y);
    float r = clamp(side * 0.075, 1.0, 3.5);
    vec2 st = vec2(r) / itemSize;
    float axp = texture(source, qt_TexCoord0 + vec2(st.x, 0.0)).a;
    float axm = texture(source, qt_TexCoord0 - vec2(st.x, 0.0)).a;
    float ayp = texture(source, qt_TexCoord0 + vec2(0.0, st.y)).a;
    float aym = texture(source, qt_TexCoord0 - vec2(0.0, st.y)).a;
    vec2 n = vec2(axp - axm, ayp - aym) * 0.5;
    float slope = clamp(length(n) * 2.4, 0.0, 1.0);
    float ab = (axp + axm + ayp + aym) * 0.25;
    float inside = smoothstep(0.70, 1.0, ab);
    float dist = distRaw * inside;
    float glyphF = mix(clamp(0.55 + L * 0.6, 0.0, 1.0), dist, has);

    vec2 pxPos = origin + qt_TexCoord0 * itemSize;
    vec2 shift = -n * amount * side * 1.40;
    vec2 uvBg = clamp((pxPos + shift) / screenSize, vec2(0.001), vec2(0.999));
    vec3 back = soft(uvBg, max(1.5, side * 0.03));

    vec3 nrm = normalize(vec3(-n * 4.0, 0.30));
    vec3 lit = normalize(vec3(-0.45, -0.80, 0.40));
    float spec = pow(clamp(dot(nrm, lit), 0.0, 1.0), 3.0) * slope;

    float sheen = smoothstep(0.62, 0.0, qt_TexCoord0.y) * ab;

    vec3 o;
    float ao;
    if (mode > 2.5) {
        vec3 body = mix(back, vec3(dark > 0.5 ? 0.52 : 0.96), 0.22);
        body += spec * (dark > 0.5 ? 0.55 : 0.40) + sheen * 0.09;
        vec3 glyph = dark > 0.5 ? vec3(0.98) : vec3(0.20, 0.21, 0.24);
        o = mix(body, glyph, glyphF);
        ao = a * mix(0.88, 1.0, glyphF);
    } else {
        const float fixedBright = 0.5;
        float bgT, glT, loF, hiF;
        if (dark > 0.5) { bgT = mix(0.10, 0.40, fixedBright); glT = 0.97; loF = 0.34; hiF = 0.97; }
        else            { bgT = mix(0.62, 0.92, fixedBright); glT = 0.10; loF = 0.12; hiF = 0.70; }
        float Tb = bgT + (glT - bgT) * dist + (L - Lb) * 0.45 * (1.0 - dist) * inside;
        float Tf = mix(loF, hiF, clamp(L, 0.0, 1.0));
        float tone = clamp(mix(Tf, Tb, has), 0.0, 1.0);
        vec3 col = ramp(tint.rgb, tone);
        col = mix(col, mix(col, back, 0.42), slope * (1.0 - glyphF));
        o = col + spec * 0.55 * (1.0 - glyphF * 0.6) + sheen * 0.10 * (1.0 - glyphF);
        ao = a;
    }

    fragColor = vec4(clamp(o, 0.0, 1.0) * ao, ao) * qt_Opacity;
}
