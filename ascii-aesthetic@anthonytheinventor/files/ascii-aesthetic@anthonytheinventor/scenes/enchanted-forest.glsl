// drift: none
// Pass 1: a walk through an enchanted forest at night. 2x3 samples per character cell.
// We are small, or everything else is large: toadstools stand over us like trees, snails as big as dogs creep along
// the path with light turning in their shells. The path winds on between old trunks towards the moon.
//
// The figures are worked out beforehand (tools/make_forest.py): the picture sheet says for every point which way it
// faces, what it is, how open it is, and a pattern. The forest is a row of flat layers, one every LS metres, looked
// through from front to back until something is in the way. Here they are planted, coloured and lit.
// All clocks wrap where the pattern repeats, so the picture stays steady however late it is.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define TAU 6.2831853
#define LS 1.7                            // metres between the layers
#define ALL (4096.0 * LS)                 // the path repeats after this many metres
const float F = 0.90, HZ = -0.045, EYE = 1.10;

float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float turn(float n) { return fract(u_time / n); }
float wave(float n, float ph) { return sin(TAU * (fract(u_time / n) + ph)); }
float bell(float x) { return exp(-min(x * x, 40.0)); }
float fall(float x) { return exp(-clamp(x, 0.0, 40.0)); }
float rise(float a, float b, float x) { x = clamp((x - a) / (b - a), 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

// where the path runs, z metres along
float bend(float z) { return 1.7 * sin(z * TAU * 110.0 / ALL) + 0.45 * sin(z * TAU * 260.0 / ALL + 1.0); }
float lean(float z) { return 1.7 * TAU * 110.0 / ALL * cos(z * TAU * 110.0 / ALL) + 0.45 * TAU * 260.0 / ALL * cos(z * TAU * 260.0 / ALL + 1.0); }
// the colour of the magic, which changes as we go
vec3 magic(float h) { h = fract(h) * 4.0; vec3 a = vec3(0.10, 0.95, 0.85), b = vec3(0.85, 0.28, 1.00), c = vec3(1.00, 0.55, 0.16), d = vec3(0.30, 0.62, 1.00);
    return h < 1.0 ? mix(a, b, rise(0.25, 0.75, h)) : h < 2.0 ? mix(b, c, rise(1.25, 1.75, h)) : h < 3.0 ? mix(c, d, rise(2.25, 2.75, h)) : mix(d, a, rise(3.25, 3.75, h)); }

// What grows in place c beside the path on layer k: x = which figure, y = how tall, z = a number of its own, w = where in its place
vec4 plant(float k, float c, float side) {
    float e = h2(vec2(k, c * 2.0 + side + 40.0)), r = fract(e * 37.0), f = fract(e * 91.0), i, H;
    if (c < 0.5 && h2(vec2(k, 900.0)) < 0.30 && (h2(vec2(k, 901.0)) < 0.5) == (side > 0.0)) {
        // somebody is here
        if (r < 0.52) { i = 3.0; H = 1.35 + 0.40 * f; } else if (r < 0.64) { i = 9.0; H = 1.45; } else if (r < 0.74) { i = 10.0; H = 1.80; } else if (r < 0.87) { i = 11.0; H = 1.20; } else { i = 12.0; H = 1.90; }
        return vec4(i, H, f, 0.0);
    }
    if (e < 0.36) return vec4(-1.0);
    if (r < 0.14) { i = 0.0; H = 1.35; } else if (r < 0.30) { i = 1.0; H = 1.25; } else if (r < 0.40) { i = 2.0; H = 1.60; } else if (r < 0.52) { i = 5.0; H = 1.55; } else if (r < 0.63) { i = 6.0; H = 1.55; }
    else if (r < 0.74) { i = 7.0; H = 1.65; } else if (r < 0.83) { i = 8.0; H = 1.25; } else if (r < 0.92) { i = 14.0; H = 1.00; } else { i = 15.0; H = 1.60; }
    return vec4(i, H * (0.80 + 0.35 * f), f, (fract(e * 17.0) - 0.5) * 0.25);
}

vec3 lift(vec3 c) { float l = max(c.r, max(c.g, c.b)) + 0.0005; return c * min(pow(l, -0.36), 4.2); }

vec4 scene(vec2 uv) {
    vec2 q = vec2((uv.x - 0.5) * u_aspect, 0.5 - uv.y);
    float zc = mod(u_time * 0.72, ALL), step1 = TAU * fract(u_time * 0.72 / 1.4), eye = EYE + 0.022 * sin(step1);
    float b0 = bend(zc) + 0.018 * sin(TAU * fract(u_time * 0.72 / 2.8)), sl = lean(zc + 2.5); q.y -= HZ;
    float zg = q.y < -0.004 ? eye * F / -q.y : 1e4;                              // where the ground is

    // ---- far off: mist, the moon low over the path, pale beams through the leaves
    vec3 zone = magic(zc * 73.0 / ALL), mist = mix(vec3(0.030, 0.085, 0.130), vec3(0.012, 0.022, 0.060), rise(-0.05, 0.45, q.y)) + zone * 0.035 * bell(q.y * 5.0);
    float mx = q.x + sl * F * 0.9 - 0.05, md = length(vec2(mx, q.y - 0.135));
    float lit = rise(0.088, 0.082, md);
    vec3 c = mist + vec3(0.32, 0.46, 0.62) * (0.42 * fall(md * 5.0) + 0.45 * fall(max(md - 0.09, 0.0) * 16.0));
    c = mix(c, vec3(1.0, 0.97, 0.86) * (0.80 + 0.25 * vnoise(vec2(mx, q.y) * 26.0 + 40.0)), lit); float g = 0.22 * lit;
    float depth = 27.0; bool done = false;

    // ---- through the layers
    float k0 = floor(zc / LS) + 1.0;
    vec3 add = vec3(0.0), ghost = vec3(0.0); float clear = 1.0, gg = 0.0;   // the animals are made of light: we see through them
    for (int i = 0; i < 16; i++) {
        float k = k0 + float(i), z = k * LS - zc; if (z > zg) break;
        float X = q.x * z / F - (bend(k * LS) - b0 - z * sl), y = eye + q.y * z / F, side = X > 0.0 ? 1.0 : 0.0, ax = abs(X), sg = side * 2.0 - 1.0;
        float id = -1.0, own = 0.0, flip = 1.0; vec2 s = vec2(0.0); bool big = false;
        // lights that float in the air
        vec2 fp = vec2(X, y) / 1.3 + vec2(0.0, 0.0), fi = floor(fp); float fe = h2(fi + vec2(k * 7.0, 300.0));
        if (fe > 0.50) { vec2 fd = fract(fp) - 0.5 - 0.30 * vec2(wave(7.0 + floor(fe * 9.0), fe * 5.0), wave(5.0 + floor(fe * 7.0), fe * 9.0)); float sz = 0.020 + 0.0022 * z;
            add += magic(fe * 7.0) * bell(length(fd) / sz) * fall(z * 0.09) * (0.55 + 0.45 * wave(3.0, fe * 11.0)) * 0.95; }
        // leaves overhead, meeting in an arch
        float top = max(8.6 - 0.42 * X * X, 4.7); if (y > top - 1.6) { float lf = vnoise(vec2(X * 1.6 + k * 9.0, y * 1.8)) * 0.65 + vnoise(vec2(X * 5.0 + k * 5.0, y * 5.0)) * 0.35;
            if (y > top + 0.4 - 2.0 * lf) { vec3 lc = mix(vec3(0.010, 0.040, 0.045), vec3(0.060, 0.190, 0.170), rise(0.45, 0.80, vnoise(vec2(X * 4.0 + k * 3.0, y * 6.0)))); c = mix(mist, lc, fall(z * 0.075) * rise(27.0, 19.0, z)); g = 0.0; done = true; depth = z; break; } }
        // the near row
        if (ax > 0.80 && ax < 6.5 && y < 2.1) {
            float cc = floor((ax - 0.80) / 1.9); vec4 pl = plant(k, cc, side);
            if (pl.x >= 0.0) {
                float x = ax - 0.80 - 1.9 * cc - 0.95 - pl.w; flip = fract(pl.z * 13.0) < 0.5 ? 1.0 : -1.0; float gait = 0.0;
                if (pl.x > 2.5 && pl.x < 3.5) { x -= 0.10 * wave(23.0, pl.z); gait = step(0.5, fract(u_time * 0.45 + pl.z)); }
                else if (pl.x < 8.5 || pl.x > 13.5) x += 0.030 * wave(4.0 + floor(pl.z * 3.0), pl.z) * y * y;
                s = vec2(x * flip * sg / pl.y + 0.5, y / pl.y); if (s.x > 0.0 && s.x < 1.0 && s.y < 1.0) { id = pl.x + gait; own = pl.z; }
            }
        }
        for (int j = 0; j < 2; j++) {
            if (id >= 0.0) {
                bool spirit = !big && id > 2.5 && id < 12.5 && (id < 4.5 || id > 8.5); float far = fall(max(z - 2.5, 0.0) * 0.045) * rise(27.0, 19.0, z);
                if (spirit) {
                    // a breath of light around it, and sparks that rise from its back
                    vec2 o = s - vec2(0.5, 0.42); vec3 hue = magic(own * 3.0 + 0.078125 * k); ghost += clear * hue * 0.17 * far * bell(length(o * vec2(1.0, 1.1)) * 3.6);
                    vec2 mp = vec2(s.x * 9.0 + 0.35 * wave(5.0, s.y), s.y * 7.0 - turn(64.0) * 64.0), mi = floor(mp); float me = h2(vec2(mi.x + k * 11.0, mod(mi.y, 64.0) + 700.0));
                    float mote = step(0.72, me) * bell(length(fract(mp) - 0.5) * 5.0) * rise(0.30, 0.55, s.y) * rise(1.0, 0.70, s.y) * rise(0.5, 0.25, abs(o.x)); ghost += clear * mix(hue, vec3(1.0), 0.45) * mote * 0.9 * far; gg = max(gg, 0.3 * mote * far);
                }
                vec2 cell = big ? vec2(id, 2.0) : vec2(mod(id, 8.0), floor(id / 8.0));
                vec2 at = big ? vec2(cell.x * 160.0 + clamp(s.x, 0.004, 0.996) * 160.0, 320.0 + (1.0 - s.y) * 319.0) : vec2(cell.x * 160.0 + clamp(s.x, 0.004, 0.996) * 160.0, cell.y * 160.0 + (1.0 - s.y) * 159.0);
                at = floor(at) + 0.5; vec3 t = texture2D(cogl_sampler1, (at + vec2(0.0, 640.0)) / 1280.0).rgb; float m = floor(t.r * 255.0 / 8.0);
                if (m > 0.5) {
                    vec3 n = normalize(texture2D(cogl_sampler1, at / 1280.0).rgb * 2.0 - 1.0); n.x *= flip * sg;
                    vec3 glow = magic(own * 3.0 + 0.078125 * k), kk = vec3(0.16, 0.12, 0.10); float e = 0.0, beat = 0.82 + 0.18 * wave(5.0, own);
                    if (m < 1.5) { kk = vec3(0.70, 0.64, 0.60); e = 0.10; }
                    else if (m < 2.5) { kk = mix(glow * 0.80, vec3(1.0, 0.95, 0.85), t.b * 0.85); e = 0.36 + 0.40 * t.b; }
                    else if (m < 4.5) { kk = mix(glow, vec3(1.0, 0.92, 0.75), 0.45); e = 0.95; }
                    else if (m < 5.5) { kk = vec3(0.78, 0.80, 0.52); e = 0.16; }
                    else if (m < 6.5) { float run = fract(t.b - turn(6.0)); kk = mix(mix(glow, vec3(0.20, 0.25, 0.75), 0.35), magic(own * 3.0 + 0.4 + t.b * 0.5), 0.5 + 0.5 * sin(t.b * TAU)); e = 0.40 + 0.85 * bell((run - 0.5) * 4.5); }
                    else if (m < 7.5) { kk = vec3(0.14, 0.66, 0.36); e = 0.13 + 0.5 * step(4.5, id) * step(id, 5.5) * bell((fract(t.b - turn(7.0)) - 0.5) * 9.0); }
                    else if (m < 8.5) { kk = big ? mix(magic(own * 5.0 + 0.1), vec3(1.0), 0.15) : mix(glow.brg, vec3(1.0, 1.0, 0.9), 0.35); e = big ? 0.62 : 1.0; }
                    else if (m < 9.5) { kk = id > 11.5 ? vec3(0.62, 0.66, 0.78) : id > 9.5 ? mix(vec3(0.46, 0.34, 0.26), vec3(0.85, 0.72, 0.56), t.b) : vec3(0.95, 0.40, 0.14); e = id > 11.5 ? 0.24 : 0.06; }
                    else if (m < 10.5) { kk = vec3(0.86, 0.60, 0.56); e = 0.060; }
                    else if (m < 11.5) { kk = vec3(0.16, 0.52, 0.28); e = 0.06; }
                    else if (m < 12.5) { kk = vec3(1.0, 0.72, 0.28); e = 1.0; }
                    else if (m < 13.5) { kk = vec3(1.0, 0.85, 0.30); e = 1.0 - step(0.965, turn(6.0 + floor(own * 4.0))); }
                    else if (m < 14.5) { kk = vec3(0.80, 0.95, 1.0); e = id > 11.5 && id < 12.5 ? 1.0 : 0.45; }
                    else if (m < 15.5) kk = vec3(0.07, 0.06, 0.08);
                    else { kk = mix(glow, vec3(1.0, 0.96, 0.80), 0.55 * (1.0 - t.b)); e = 0.50 + 0.35 * (1.0 - t.b); }
                    if (spirit && (m < 9.5 || m > 12.5) && !(id > 10.5 && m < 4.5)) {
                        vec3 own1 = id < 4.5 ? vec3(0.62, 0.92, 1.00) : id < 9.5 ? vec3(1.00, 0.55, 0.42) : id < 10.5 ? vec3(0.66, 0.74, 1.00) : id < 11.5 ? vec3(0.45, 1.00, 0.72) : vec3(0.80, 0.93, 1.00);
                        vec3 hue = mix(vec3(0.50, 0.62, 1.00), own1, rise(0.02, 0.50, s.y)); float rim = 1.0 - max(n.z, 0.0); rim = rim * sqrt(rim);
                        float veil = vnoise(vec2(s.x * 7.0 + k * 5.0, s.y * 7.0 - mod(u_time / 3.0, 4096.0) + 4096.0)); vec2 sp = s * 34.0, si = floor(sp); float se = h2(si + vec2(k * 3.0, 200.0)), star = step(0.93, se) * (0.5 + 0.5 * wave(3.0, se * 40.0)) * rise(0.5, 0.2, length(fract(sp) - 0.5));
                        float solid = rise(0.0, 0.22, s.y + 0.06 * veil), keep = 0.20; vec3 b = hue * (0.17 + 0.42 * veil * veil + 1.60 * rim) * beat + vec3(1.0, 0.98, 0.94) * star * 0.8; float bg = 0.14 + 0.30 * rim;
                        if (m > 5.5 && m < 6.5) { b = kk * (e * 0.85 + 0.55 * rim); keep = 0.12; solid = 1.0; bg = 0.12 + 0.20 * rim; }
                        else if (m > 7.5 && m < 8.5) { b = mix(hue, vec3(1.0), 0.45); keep = 0.10; solid = 1.0; bg = 0.35; }
                        else if (m > 12.5 && m < 14.5) { b = kk * max(e, 0.10); keep = 0.0; solid = 1.0; bg = 0.30 * e; }
                        else if (m > 14.5 && (id < 9.5 || s.y > 0.70)) { b = vec3(0.02, 0.02, 0.04); keep = 0.05; solid = 1.0; bg = 0.0; }
                        ghost += clear * b * solid * far; gg = max(gg, bg * solid * far * clear); clear *= mix(1.0, keep, solid * far); id = -1.0;
                    }
                    else {
                    vec3 li = vec3(0.34, 0.50, 0.78) * (0.13 + 0.95 * max(dot(n, vec3(-0.42, 0.72, 0.42)), 0.0)) + mix(zone, vec3(1.0, 0.8, 0.6), 0.2) * 0.62 * max(dot(n, vec3(-sg * 0.75, -0.10, 0.62)), 0.0) * fall(max(ax - 1.0, 0.0) * 0.35) * rise(4.0, 0.5, y);
                    c = kk * li * (0.25 + 0.75 * t.g) + kk * e * beat * (0.55 + 0.45 * max(n.z, 0.0)); g = min(e * beat, 1.0) * 0.30 * fall(z * 0.06);
                    c = mix(mist * 1.2, c, fall(max(z - 1.5, 0.0) * 0.074) * rise(27.0, 19.0, z)); done = true; depth = z; break; }
                }
            }
            if (j == 1) break;
            // behind it on the same layer: a tree, a giant toadstool, or a house
            id = -1.0; if (ax < 2.35 || y > 8.0) break;
            float cc = floor((ax - 2.35) / 3.5), e = h2(vec2(k, cc * 2.0 + side + 500.0)); own = fract(e * 53.0); flip = own < 0.5 ? 1.0 : -1.0; float x = (ax - 2.35 - 3.5 * cc - 1.75) * flip * sg;
            if (e < 0.60) { big = true; s = vec2(x / 4.0 + 0.5, y / 8.0); id = floor(own * 7.99); }
            else if (e < 0.74) { float H = 2.7 + 0.8 * own; s = vec2(x / H + 0.5, y / H); id = own < 0.55 ? 0.0 : 2.0; if (s.y > 1.0) id = -1.0; }
            else if (e < 0.80) { s = vec2(x / 3.0 + 0.5, y / 3.0); id = 13.0; if (s.y > 1.0) id = -1.0; }
            if (s.x < 0.0 || s.x > 1.0 || s.y > 1.0) id = -1.0;
        }
        if (done) break;
    }

    // ---- the ground: a worn path between cushions of moss, with light lying on it
    if (!done && zg < 27.0) {
        float wz = zc + zg, X = q.x * zg / F - (bend(wz) - b0 - zg * sl), ax = abs(X), sg = X > 0.0 ? 1.0 : -1.0; vec2 w = vec2(X, mod(wz, ALL));
        float n = vnoise(w * vec2(2.2, 3.0 / LS)), fine = vnoise(w * vec2(9.0, 12.0 / LS)), way = rise(1.02, 0.72, ax + (n - 0.5) * 0.55);
        vec2 st = w * vec2(2.6, 3.0 / LS), si = floor(st), sf = fract(st) - 0.5; float se = h2(si + 60.0), stone = rise(0.42, 0.33, length(sf + (vec2(fract(se * 31.0), fract(se * 77.0)) - 0.5) * 0.25)) * step(0.45, se);
        vec3 kk = mix(mix(vec3(0.05, 0.20, 0.12), vec3(0.11, 0.36, 0.18), n), mix(vec3(0.24, 0.17, 0.17), vec3(0.95, 0.88, 0.92), stone), way) * (0.65 + 0.6 * fine);
        vec3 li = vec3(0.30, 0.44, 0.70) * (0.35 + 0.75 * bell(X * 0.8) * rise(2.0, 9.0, zg)) + zone * 0.30 * bell((ax - 0.9) * 1.1);
        // the pool of light under whatever grows here
        float kz = floor(wz / LS + 0.5), cc = max(floor((ax - 0.80) / 1.9), 0.0); vec4 pl = plant(mod(kz, 4096.0), cc, sg * 0.5 + 0.5); float dd = length(vec2(ax - 0.80 - 1.9 * cc - 0.95 - pl.w, wz - kz * LS)); if (pl.x >= 0.0 && pl.x < 8.5) li += magic(pl.z * 3.0 + 0.078125 * kz) * 1.5 * bell(dd * 1.55);
        c = kk * li; float dot1 = step(0.93, h2(floor(w * vec2(7.0, 10.0 / LS)) + 80.0)) * rise(0.40, 0.15, length(fract(w * vec2(7.0, 10.0 / LS)) - 0.5)) * (1.0 - way);
        c += magic(n * 2.0) * dot1 * (0.55 + 0.35 * wave(4.0, n)) * rise(12.0, 5.0, zg); g = 0.10 * dot1;
        c = mix(mist * 1.2, c, fall(max(zg - 1.5, 0.0) * 0.074) * rise(27.0, 19.0, zg)); depth = zg;
    }
    // ---- moonlight in long slanting beams, and mist along the ground
    float beam = rise(0.52, 0.85, vnoise(vec2((mx + q.y * 0.42) * 7.0 + 60.0, turn(41.0) * 2.0 < 1.0 ? turn(41.0) * 2.0 : 2.0 - turn(41.0) * 2.0))) * rise(-0.35, 0.40, q.y) * rise(2.0, 12.0, depth);
    c += vec3(0.16, 0.27, 0.38) * beam * 0.55;
    c += (zone * 0.10 + vec3(0.03, 0.06, 0.09)) * bell((q.y + 0.05) * 7.0) * rise(3.0, 16.0, depth) * (0.4 + 0.9 * vnoise(vec2(q.x * 3.0 + mod(u_time * 0.10, 4096.0), q.y * 9.0)));
    c = c * clear + ghost; g = max(g * clear, gg);
    c += add; g = max(g, 0.4 * max(add.r, max(add.g, add.b)));

    // ---- lamp jellies drifting between the trees, and moths of light
    for (int i = 0; i < 3; i++) {
        float f = float(i), T1 = 47.0 + 14.0 * f, ph = turn(T1), z = 5.0 + 2.5 * f; if (z > depth) continue;
        vec2 o = q - vec2(1.35 - 2.7 * ph + 0.06 * wave(11.0, f * 0.3), 0.20 + 0.055 * f + 0.05 * wave(13.0 + f, f * 0.4)); float sz = 0.42 / z, pulse = 1.0 + 0.10 * wave(3.0, f * 0.3); if (length(o) > 4.0 * sz) continue; o /= sz; o.x /= pulse;
        float d = length(o * vec2(1.0, 1.25)), bellv = rise(1.0, 0.90, d) * step(-0.12, o.y), edge = bell((d - 0.92) * 9.0) * step(-0.12, o.y); vec3 jc = magic(0.05 + 0.30 * f + turn(83.0));
        float ten = 0.0; if (o.y < 0.0 && o.y > -2.4) { float xx = o.x + 0.16 * sin(o.y * 3.0 + TAU * turn(4.0) + f); float cell = abs(fract(xx * 2.6) - 0.5); ten = rise(0.17, 0.04, cell) * step(abs(xx), 0.80) * rise(-2.4 + 0.8 * abs(xx), -0.1, o.y); }
        c += jc * (bellv * 0.40 + edge * 0.70 + ten * 0.42); g = max(g, 0.30 * max(edge, bellv * 0.5));
    }
    for (int i = 0; i < 2; i++) {
        float f = float(i); vec2 o = q - vec2(0.42 * wave(19.0 + 6.0 * f, f * 0.37) + 0.10 * wave(5.0, f * 0.2), -0.08 + 0.07 * f + 0.09 * wave(8.0 + 3.0 * f, f * 0.21)); o /= 0.040 - 0.006 * f; if (length(o) > 2.0) continue;
        float open = 0.35 + 0.65 * abs(wave(0.8 + 0.1 * f, f * 0.3)), x = abs(o.x) / open; float w = max(rise(0.62, 0.48, length(vec2(x - 0.52, o.y - 0.28 - 0.2 * x))), rise(0.42, 0.30, length(vec2(x - 0.36, o.y + 0.36))));
        vec3 bc = magic(0.62 + 0.27 * f); c = mix(c, bc * (0.75 + 0.5 * x) + 0.12, w); c = mix(c, vec3(0.05, 0.04, 0.08), rise(0.10, 0.05, abs(o.x)) * step(abs(o.y), 0.45)); g = max(g, 0.35 * w);
    }
    return vec4(clamp(lift(c), 0.0, 1.4), clamp(g, 0.0, 1.0));
}
