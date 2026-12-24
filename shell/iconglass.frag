#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 tint;
    float tinted;
    vec2 origin;
    vec2 screenSize;
    float lens;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D bg;

const vec3 LUM = vec3(0.2126, 0.7152, 0.0722);

vec4 tex(vec2 uv)
{
    vec2 i = step(vec2(0.0), uv) * step(uv, vec2(1.0));
    return texture(source, uv) * i.x * i.y;
}

vec3 plateT, plateB;
float has;

float glyph(vec4 p, float y)
{
    if (p.a < 0.01) return 0.0;
    vec3 c = p.rgb / p.a, b = mix(plateT, plateB, smoothstep(0.15, 0.85, y));
    float d = max(abs(dot(c - b, LUM)) * 1.5, length(c - b) * 0.85);
    return mix(1.0, smoothstep(0.10, 0.42, d), has) * p.a;
}

vec3 edgeCol(vec2 d)
{
    for (int i = 0; i < 3; i++) {
        vec4 q = tex(vec2(0.5) + d * 0.5 * (1.0 - 0.11 * float(i)));
        if (q.a > 0.95) { has += 1.0; return q.rgb / q.a; }
    }
    return vec3(0.5);
}
vec3 typical(vec3 a, vec3 b, vec3 c)
{
    float ab = distance(a, b), bc = distance(b, c), ca = distance(c, a);
    return ab + ca <= ab + bc && ab + ca <= bc + ca ? a : (ab + bc <= bc + ca ? b : c);
}

float boxR;
vec2 boxC, boxH;

float inset(vec2 from, vec2 dir)
{
    float prev = 0.0;
    for (int i = 0; i < 14; i++) {
        float d = (float(i) + 0.5) / 80.0, a = tex(from + dir * d).a;
        if (a > 0.5) return max(d - (a - 0.5) / max(a - prev, 0.01) / 80.0, 0.0);
        prev = a;
    }
    return 0.0;
}

float roundBox(vec2 q, vec2 hs, float r)
{
    float R = clamp(1.528665 * r, 0.01, max(min(hs.x, hs.y), 0.01));
    float n = -1.0 / log2(1.0 - 0.292893 * min(r / R, 1.0));
    vec2  d = abs(q) - (hs - R);
    vec2  a = max(d, 0.0) / R;
    float p = pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
    float grad = p > 1e-3 ? length(pow(a / p, vec2(n - 1.0))) : 1.0;
    return (p - 1.0) * R / mix(1.0, grad, min(p, 1.0)) + min(max(d.x, d.y), 0.0);
}

void findPlate()
{
    float l = inset(vec2(0.0, 0.5), vec2(1.0, 0.0)), r = inset(vec2(1.0, 0.5), vec2(-1.0, 0.0));
    float t = inset(vec2(0.5, 0.0), vec2(0.0, 1.0)), b = inset(vec2(0.5, 1.0), vec2(0.0, -1.0));
    boxC = vec2(0.5 + (l - r) * 0.5, 0.5 + (t - b) * 0.5);
    boxH = vec2(1.0 - l - r, 1.0 - t - b) * 0.5;
    boxR = clamp(inset(vec2(l, t), vec2(1.0)) / 0.292893, 0.12, 0.32);

    has = 0.0;
    vec3 t0 = edgeCol(vec2(-0.72, -0.72)), t1 = edgeCol(vec2(0.0, -0.86)), t2 = edgeCol(vec2(0.72, -0.72));
    vec3 b0 = edgeCol(vec2(-0.72, 0.72)),  b1 = edgeCol(vec2(0.0, 0.86)),  b2 = edgeCol(vec2(0.72, 0.72));
    vec3 mm = typical(edgeCol(vec2(-0.86, 0.15)), edgeCol(vec2(0.86, 0.15)), edgeCol(vec2(0.86, -0.06)));
    has = clamp((has - 6.0) / 2.0, 0.0, 1.0);
    plateT = typical(t0, t1, t2); plateB = typical(b0, b1, b2);
    vec3 mean = (plateT + plateB) * 0.5;
    float band = smoothstep(0.18, 0.30, distance(mm, mean));
    plateT = mix(plateT, mm, band); plateB = mix(plateB, mm, band);

}

vec3 colorize(float l)
{
    vec3 c = tint.rgb / max(max(tint.r, max(tint.g, tint.b)), 0.01);
    float m = mix(dot(c, LUM), 0.5, 0.5);
    float w = clamp((l - m) / (1.0 - m + 1e-3), 0.0, 1.0);
    vec3 col = l < m ? c * (l / m) : mix(c, vec3(1.0), w);
    float s = 1.0 - min(c.r, min(c.g, c.b));
    return mix(vec3(l), col, smoothstep(0.0, 0.25, s));
}

vec4 shade(vec2 uv)
{
    float side = min(itemSize.x, itemSize.y);
    vec4 p = tex(uv);
    if (p.a < 0.004) return vec4(0.0);
    float g = glyph(p, uv.y);

    float w1 = clamp(side * 0.014, 0.6, 1.6), R = side * 0.12;
    vec2 nS = vec2(0.0), nG = vec2(0.0);
    float inA = 0.0, minG = 1.0, sh = 0.0, around = 0.0;
    for (int i = 0; i < 8; i++) {
        float an = 0.785398 * float(i);
        vec2 dir = vec2(cos(an), sin(an));
        vec2 ur = uv + dir * R / itemSize, e = uv + dir * w1 / itemSize;
        vec4 qr = tex(ur);
        nS -= dir * qr.a; inA += qr.a * 0.125;
        around += glyph(qr, ur.y) * 0.125;
        float ge = glyph(tex(e), e.y);
        nG -= dir * ge; minG = min(minG, ge);
        vec2 u2 = uv + (dir * side * 0.04 - vec2(0.0, side * 0.03)) / itemSize;
        sh += glyph(tex(u2), u2.y) * 0.125;
    }
    float gm = p.a > 0.01 ? clamp(g / p.a, 0.0, 1.0) : 0.0;

    vec2 hs = boxH * itemSize, q = (uv - boxC) * itemSize;
    float rad = boxR * side, W = side * 0.19;
    float t = max(-roundBox(q, hs, rad), 0.0);
    vec2 n = normalize(vec2(roundBox(q + vec2(0.5, 0.0), hs, rad) - roundBox(q - vec2(0.5, 0.0), hs, rad),
                            roundBox(q + vec2(0.0, 0.5), hs, rad) - roundBox(q - vec2(0.0, 0.5), hs, rad)) + vec2(1e-6));
    if (has < 0.5) { t = W * (1.0 - clamp((1.0 - inA) * 2.0, 0.0, 1.0)); n = length(nS) > 1e-3 ? normalize(nS) : vec2(0.0); }
    float u = clamp(1.0 - t / W, 0.0, 0.985);

    vec3 back = vec3(0.0), raw = vec3(0.0);
    if (lens > 0.5) {
        for (int i = 0; i < 16; i++) {
            float an = 2.3999632 * float(i), fi = (float(i) + 0.5) / 16.0;
            float uj = clamp(u + (fract(float(i) * 0.618034) - 0.5) * 0.9 / W, 0.0, 0.985);
            vec2 at = origin + uv * itemSize - n * side * 1.25 * (1.0 - sqrt(1.0 - uj * uj));
            back += textureLod(bg, (at + sqrt(fi) * 2.6 * vec2(cos(an), sin(an))) / screenSize, 0.5).rgb / 16.0;
        }
        back = max(mix(vec3(dot(back, LUM)), back, 1.65), 0.0);
        back = mix(back, vec3(0.20), 0.27);
        raw = back;
        float bl = dot(back, LUM);
        back = mix(back, vec3(clamp(0.38 + (bl - 0.38) * 1.35, 0.0, 1.0)), tinted);
    }

    float nl = dot(n, vec2(-0.30, -0.954));
    float lit = nl > 0.0 ? nl * nl : 0.62 * nl * nl;
    float bevel = u * u * (0.34 * lit - 0.08 * (1.0 - abs(nl))) * has * mix(1.0, 0.65, tinted);
    float line = (1.0 - smoothstep(mix(0.7, 0.2, tinted), mix(1.9, 3.0, tinted), t)) * has * mix(1.0, 0.62, tinted);

    float val = max(tint.r, max(tint.g, tint.b));
    float lift = mix(0.33, 0.20, uv.y);
    vec3 plate = back * (1.0 - lift) + lift;
    plate *= mix(1.0, mix(0.72, 1.10, val), tinted);
    plate = bevel > 0.0 ? mix(plate, vec3(1.0), bevel) : plate * (1.0 + 2.0 * bevel);
    plate *= 1.0 - 0.26 * sh * has * (1.0 - gm);
    float pa = lens > 0.5 ? 1.0 : mix(0.33, 0.62, tinted);
    if (lens < 0.5) plate = mix(vec3(1.0), vec3(mix(0.24, 0.62, val)), tinted) * (1.0 + 1.6 * bevel);
    pa *= mix(0.45, 1.0, has);

    float L = p.a > 0.01 ? dot(p.rgb / p.a, LUM) : 0.0;
    float Lp = dot(mix(plateT, plateB, uv.y), LUM);
    float det = mix(L, mix(L, 1.0 - L, smoothstep(0.75, 0.90, Lp)), has);
    float tone = smoothstep(0.0, 0.75, det);
    float ink = mix(0.99, 0.92, uv.y);
    ink *= mix(mix(0.34, 1.0, smoothstep(0.0, 0.85, L)), 1.0, has);
    gm *= 1.0 - has * smoothstep(0.55, 0.85, around) * smoothstep(0.60, 0.30, L / max(Lp, 0.01)) * (1.0 - smoothstep(0.75, 0.90, Lp)) * smoothstep(0.15, 0.30, Lp);
    float ga = mix(0.72, mix(0.40, 0.93, tone), has) * gm;
    float eg = clamp((g - minG) * 1.2, 0.0, 1.0) * has;
    float gl = length(nG) > 1e-3 ? dot(normalize(nG), vec2(-0.30, -0.954)) : 0.0;
    ga += (1.0 - ga) * eg * (0.25 + 0.45 * max(gl, 0.0));
    ink *= 1.0 - 0.16 * eg * max(-gl, 0.0);

    vec3 col = mix(plate * pa, vec3(ink), ga);
    float al = pa * (1.0 - ga) + ga;

    float hi = line * (0.26 + 0.40 * lit) * (1.0 - 0.5 * gm);
    col = mix(col, vec3(1.0), hi); al = mix(al, 1.0, hi);

    if (tinted > 0.5) {
        vec3 c = colorize(clamp(col.r / max(al, 0.01), 0.0, 1.0));
        c += (raw - vec3(dot(raw, LUM))) * 0.45 * (1.0 - ga) * has;
        col = mix(c, raw, lens * 0.22 * (1.0 - ga) * (1.0 - hi) * has) * al;
    }
    return vec4(clamp(col, 0.0, al), al) * p.a;
}

void main()
{
    findPlate();
    vec2 d = 1.0 / itemSize;
    fragColor = 0.25 * qt_Opacity * (shade(qt_TexCoord0 + d * vec2(-0.125, -0.375)) + shade(qt_TexCoord0 + d * vec2(0.375, -0.125))
                                   + shade(qt_TexCoord0 + d * vec2(0.125, 0.375)) + shade(qt_TexCoord0 + d * vec2(-0.375, 0.125)));
}
