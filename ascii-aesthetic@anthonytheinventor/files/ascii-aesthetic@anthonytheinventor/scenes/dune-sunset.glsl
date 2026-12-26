// drift: none
// Pass 1: sunset over a great lake, late in the autumn, from the top of a dune.
// 2x3 samples per character cell. We stand in the sand at the top of the bluff, 137 m above the water. To the left the
// coast runs south past a wooded headland to a far point. Two people stand in the sand at the edge and watch.
// One evening takes four minutes: the sun goes down into the lake, the clouds burn and fade, the stars come out and
// the lighthouse on the point begins to blink. Then the haze brightens again and it is an hour earlier.
//
// The land and the two people are worked out beforehand (tools/make_overlook.py): the picture sheet says for every
// point which way it faces, what it is, how open it is and how far away. Here that is lit; sky and water are drawn.
// All clocks wrap where the pattern repeats, so the picture stays steady however late it is.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define TAU 6.2831853
#define EVENING 240.0
#define SUNX 0.130                        // where the sun goes down, across the picture
const float F = 0.85, HZ = 0.075;         // the camera of tools/make_overlook.py

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float clock(float rate) { return mod(u_time * rate, 4096.0); }
float turn(float n) { return fract(u_time / n); }
float wave(float n, float ph) { return sin(TAU * (fract(u_time / n) + ph)); }
float bell(float x) { return exp(-min(x * x, 40.0)); }
float fall(float x) { return exp(-clamp(x, 0.0, 40.0)); }
float rise(float a, float b, float x) { x = clamp((x - a) / (b - a), 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

// how far west the water's edge lies, u metres to the south. The same as in tools/make_overlook.py.
float shore(float u) {
    return 227.0 - 260.0 * rise(100.0, 1100.0, u) + 1500.0 * rise(1200.0, 4300.0, u) + 200.0 * rise(6500.0, 9000.0, u) + 3500.0 * rise(8800.0, 14300.0, u)
         + 6000.0 * rise(14000.0, 18600.0, u) - 9000.0 * rise(18800.0, 23000.0, u);
}

// The sky at q: x across, y up from the horizon. k = how late it is (0 gold, 1 red, 2 dusk), sy = height of the sun
vec3 sky(vec2 q, float k, float sy, float detail) {
    float red = clamp(k, 0.0, 1.0), dusk = clamp(k - 1.0, 0.0, 1.0), y = max(q.y, 0.0);
    vec3 low = mix(mix(vec3(1.00, 0.62, 0.24), vec3(0.98, 0.36, 0.13), red), vec3(0.50, 0.17, 0.15), dusk);
    vec3 mid = mix(mix(vec3(0.76, 0.48, 0.38), vec3(0.62, 0.26, 0.33), red), vec3(0.18, 0.10, 0.23), dusk);
    vec3 top = mix(mix(vec3(0.24, 0.32, 0.52), vec3(0.17, 0.16, 0.38), red), vec3(0.025, 0.035, 0.115), dusk);
    vec3 c = mix(mix(low, mid, rise(0.0, 0.17, y)), top, rise(0.08, 0.56, y));
    float dx = q.x - SUNX, d = length(vec2(dx * 0.62, q.y - max(sy, -0.02)));
    c *= 0.62 + 0.38 * bell(dx * 0.85);                                                       // darker away from the sun
    c += mix(vec3(1.0, 0.62, 0.22), vec3(0.95, 0.24, 0.07), red) * (0.30 * fall(d * 7.5) + 0.20 * fall(d * 2.6)) * (1.0 - 0.78 * dusk);
    if (detail > 0.5) {
        // long bars of cloud low down, and combed-out wisps high up, lit from below once the sun is under them
        float drift = clock(0.012), n = vnoise(vec2(q.x * 2.3 + drift, y * 19.0)) * 0.62 + vnoise(vec2(q.x * 6.1 + drift * 2.0, y * 43.0 + 9.0)) * 0.38;
        float bar = rise(0.50, 0.74, n) * rise(0.030, 0.075, y) * rise(0.36, 0.20, y);
        vec2 w = vec2(q.x * 1.7 + y * 2.2 + drift * 1.5, y * 9.0 - q.x * 1.5);
        float wisp = rise(0.42, 0.80, vnoise(w) * 0.55 + vnoise(w * vec2(2.7, 3.3) + 5.0) * 0.45) * rise(0.16, 0.32, y);
        vec3 lit = mix(mix(vec3(1.00, 0.74, 0.44), vec3(1.05, 0.36, 0.20), red), vec3(0.34, 0.11, 0.20), dusk);
        float near = 0.40 + 0.60 * bell(dx * 1.1);
        c = mix(c, mix(vec3(0.42, 0.25, 0.30), vec3(0.20, 0.10, 0.19), red) * (1.0 - 0.72 * dusk), bar * 0.80);
        float under = clamp((n - vnoise(vec2(q.x * 2.3 + drift, (y + 0.016) * 19.0)) * 0.62 - 0.19) * 3.0, 0.0, 1.0);
        c += lit * bar * under * near * 0.75;
        c = mix(c, lit * near, wisp * 0.62);
    }
    return c;
}

// Lifts the dark parts so that the characters can show them; the colours keep their hue
vec3 lift(vec3 c) { float l = max(c.r, max(c.g, c.b)) + 0.0005; return c * min(pow(l, -0.30), 3.6); }

vec4 scene(vec2 uv) {
    vec2 p = vec2((uv.x - 0.5) * u_aspect, 0.5 - uv.y);
    vec2 at = floor(vec2(clamp(p.x, -1.29, 1.29) * 400.0 + 520.0, 220.0 - p.y * 400.0)) + 0.5;
    vec3 n = normalize(texture2D(cogl_sampler1, at / vec2(1040.0, 880.0)).rgb * 2.0 - 1.0);
    vec3 s = texture2D(cogl_sampler1, (at + vec2(0.0, 440.0)) / vec2(1040.0, 880.0)).rgb;
    float mz = floor(s.r * 255.0 + 0.5), m = floor(mz / 8.0), g = 0.0;
    vec2 q = vec2(p.x, p.y - HZ);
    vec3 rd = normalize(vec3(q, F));

    // ---- what time it is
    float e = turn(EVENING), back = rise(0.90, 1.0, e);
    float sy = 0.215 - 0.44 * e;                                               // it touches the water at e = 0.42 and is gone at 0.58
    float k = (rise(0.05, 0.48, e) + rise(0.55, 0.84, e)) * (1.0 - back);
    float dusk = clamp(k - 1.0, 0.0, 1.0), red = clamp(k, 0.0, 1.0);
    float gy = mix(sy, 0.215, back);                                           // the glow climbs back while the sun is away
    float up = rise(-0.040, 0.030, sy) * rise(0.0, 0.05, e);                   // how much of the sun still shines
    vec3 sunc = mix(vec3(1.0, 0.60, 0.29), vec3(1.0, 0.32, 0.13), red);
    vec3 c;

    if (q.y >= 0.0) {
        // ---- the sky, the sun, the first stars
        c = sky(q, k, gy, 1.0);
        vec2 o = vec2(q.x - SUNX, (q.y - sy) * (1.0 + 0.16 * rise(0.05, 0.0, sy)));
        float disk = rise(0.0445, 0.0405, length(o)) * rise(0.0, 0.05, e);
        disk *= 1.0 - 0.55 * rise(0.55, 0.68, vnoise(vec2(q.x * 2.3 + clock(0.012), q.y * 19.0)));       // thin cloud across it
        c = mix(c, mix(vec3(1.50, 1.20, 0.86), vec3(1.50, 0.80, 0.44), red * rise(0.036, -0.036, o.y)), disk); g = disk * 0.35;
        vec2 i = floor(q * 46.0); float r = h2(i + 60.0), d = length(fract(q * 46.0) - 0.5 - (vec2(fract(r * 91.0), fract(r * 57.0)) - 0.5) * 0.7);
        float star = step(0.90, r) * rise(0.22, 0.06, d) * rise(0.35 + 0.6 * fract(r * 37.0), 1.0, dusk) * rise(0.05, 0.25, q.y);
        c += vec3(0.75, 0.82, 1.0) * star * (0.55 + 0.30 * sin(TAU * (turn(3.0 + floor(fract(r * 13.0) * 4.0)) + r * 9.0)));
        // the evening star
        c += vec3(1.0, 0.94, 0.80) * rise(0.0085, 0.003, length(q - vec2(-0.12, 0.275))) * dusk; g = max(g, 0.5 * dusk * rise(0.0085, 0.003, length(q - vec2(-0.12, 0.275))));
    } else {
        // ---- the lake: the sky upside down, broken up by the waves, and the path of light to the sun
        float t = min(138.45 / max(-rd.y, 0.0006), 90000.0); vec2 w = rd.xz * t;
        float su = 0.70711 * (w.y - w.x), sw = 0.70711 * (w.y + w.x), off = sw - shore(su);
        float l = log2(t), fy = l * 17.0;                                      // rows of waves, evenly spread over the picture
        float a = vnoise(vec2(q.x * 26.0 + clock(0.23), fy * 1.0 + clock(0.31))), b = vnoise(vec2(q.x * 61.0 - clock(0.37), fy * 2.3 + clock(0.47)));
        float chop = (a - 0.5) * 0.6 + (b - 0.5) * 0.5, far = rise(0.0, -0.10, q.y);
        c = sky(vec2(q.x + chop * 0.05 * far, 0.02 - q.y * 0.80 + (0.05 + 0.10 * far) * chop), k, gy, 0.0);
        c = c * mix(vec3(0.80, 0.70, 0.74), vec3(0.34, 0.38, 0.52), rise(0.0, -0.32, q.y)) * (1.0 + 0.55 * chop);
        // pale sand bars under the water near the beach, and the surf
        float bars = rise(420.0, 60.0, off) * (0.55 + 0.45 * sin(off / 46.0 + 2.0 * vnoise(vec2(su / 190.0, 3.0))));
        c = mix(c, vec3(0.16, 0.30, 0.34) * (1.0 - 0.6 * dusk) + c * 0.45, bars * 0.45 * step(t, 9000.0));
        float roll = off / 30.0 + mod(u_time / 11.0, 512.0) + 0.9 * vnoise(vec2(su / 60.0, 7.0));
        float foam = rise(0.30, 0.05, fract(roll)) * rise(95.0, 20.0, off) * rise(0.25, 0.6, vnoise(vec2(su / 22.0, floor(roll) * 5.0 + 3.0)));
        foam = max(foam, rise(9.0, 3.0, abs(off - 4.0 - 4.0 * wave(11.0, 0.0))));
        c = mix(c, vec3(0.88, 0.70, 0.66) * (1.0 - 0.75 * dusk), foam * 0.75 * rise(7000.0, 2500.0, t));
        float wide = 0.028 + 0.30 * -q.y, dx = (q.x - SUNX) / wide, glit = rise(0.40, 0.66, a * 0.5 + b * 0.5 + 0.16 * bell(dx) - 0.02);
        float path = bell(dx * 1.05) * (0.22 + 0.95 * glit) * up * (1.0 - 0.45 * far);
        c += mix(sunc, vec3(1.0, 0.72, 0.52), 0.45 * glit) * path * 1.25; g = path * glit * 0.22;
        c += mix(vec3(0.85, 0.32, 0.16), vec3(0.40, 0.12, 0.12), dusk) * bell(dx * 0.45) * (0.10 + 0.25 * glit) * (1.0 - up) * (1.0 - 0.7 * dusk) * rise(-0.45, 0.0, q.y);
    }
    // a freighter far out, dark against the sky, its lights lit at dusk
    float fx = 1.35 - 2.7 * turn(677.0); vec2 o = vec2(q.x - fx, q.y);
    float hull = step(abs(o.x), 0.036) * step(abs(o.y - 0.0020), 0.0036) + step(abs(o.x - 0.029), 0.0050) * step(abs(o.y - 0.009), 0.0070) + step(abs(o.x + 0.031), 0.0030) * step(abs(o.y - 0.007), 0.0050);
    c = mix(c, vec3(0.10, 0.065, 0.10) * (1.0 - 0.7 * dusk), min(hull, 1.0) * 0.90); g *= 1.0 - min(hull, 1.0);
    float lamp = max(bell(length(o - vec2(0.029, 0.017)) / 0.0030), bell(length(o - vec2(-0.031, 0.014)) / 0.0026)) * dusk;
    c += vec3(1.0, 0.86, 0.60) * lamp; g = max(g, lamp * 0.5);
    // gulls riding the wind along the edge of the bluff
    for (int i = 0; i < 3; i++) {
        float f = float(i), ph = turn(53.0 + 14.0 * f) * 2.0;
        vec2 b = vec2(1.15 - 2.3 * ph + 0.05 * f, 0.105 + 0.055 * f + 0.022 * wave(17.0 + 4.0 * f, f * 0.3)), v = (q - b) / (0.026 - 0.005 * f);
        float flap = 0.28 + 0.34 * wave(1.3 + 0.2 * f, f * 0.4) * rise(0.2, 0.8, wave(9.0, f * 0.37)), ax = abs(v.x);
        float wing = rise(0.17, 0.06, abs(v.y - flap * ax * (1.5 - ax))) * step(ax, 1.0);
        c = mix(c, vec3(0.09, 0.06, 0.10) * (1.0 - 0.6 * dusk), wing * 0.9 * (1.0 - dusk * rise(0.5, 1.0, dusk))); 
    }

    if (m > 0.5) {
        // ---- the land, and the two people
        float t = 0.4 * exp2((floor(s.b * 255.0 + 0.5) * 8.0 + mz - m * 8.0 + 0.5) / 2048.0 * 17.0), ao = s.g;
        vec2 w = rd.xz * t; float hy = 138.45 + rd.y * t;
        vec3 l = normalize(vec3(SUNX, max(sy, 0.0) + 0.05, F)), k3 = vec3(0.34, 0.27, 0.22);
        float grain = vnoise(w * 5.0), su = 0.70711 * (w.y - w.x);
        if (m < 1.5) k3 *= 0.86 + 0.28 * mix(0.5, vnoise(vec2(w.x * 2.0 + w.y * 5.0, w.y * 1.3)), rise(60.0, 15.0, t)) + 0.10 * (vnoise(vec2(su / 30.0, hy / 3.0)) - 0.5);
        else if (m < 2.5) { float tr = vnoise(w / (9.0 + t * 0.004)); k3 = mix(vec3(0.17, 0.14, 0.07), tr > 0.62 ? vec3(0.46, 0.17, 0.06) : vec3(0.42, 0.27, 0.08), rise(0.35, 0.65, tr)); }   // the maples have turned
        else if (m < 3.5) k3 = vec3(0.27, 0.23, 0.11);
        else k3 = vec3(0.030, 0.026, 0.040);
        vec3 amb = mix(mix(vec3(0.42, 0.37, 0.47), vec3(0.27, 0.20, 0.34), red), vec3(0.070, 0.070, 0.150), dusk);
        amb += mix(vec3(0.34, 0.20, 0.10), vec3(0.30, 0.12, 0.10), red) * max(n.z * 0.6 + 0.4, 0.0) * (1.0 - 0.85 * dusk);     // the glow of the western sky
        vec3 land = k3 * (amb * (0.35 + 0.65 * ao) + mix(sunc, vec3(1.0, 0.55, 0.32), 0.5) * 1.15 * up * max(dot(n, l) * 0.9 + 0.1, 0.0) * (0.3 + 0.7 * ao));
        if (m > 3.5) {
            // against the light: dark, with a thin bright edge
            float rim = 1.0 - max(dot(n, -rd), 0.0); rim *= rim;
            land = land * 0.5 + sunc * rim * rim * 0.55 * max(dot(n, l) + 0.35, 0.0) * (0.12 + 0.88 * up) * (1.0 - 0.8 * dusk);
        }
        vec3 haze = sky(vec2(q.x, 0.012), k, gy, 0.0) * vec3(0.72, 0.68, 0.80);
        c = mix(haze, land, fall(t / 13000.0)); g = 0.0;
    }
    // the lighthouse on the far point: a flash every ten seconds once the sun is down
    float fl = bell((turn(10.0) - 0.5) * 24.0) * rise(0.15, 0.6, dusk), ld = length(q - vec2(-0.212, 0.0035));
    c += vec3(1.0, 0.95, 0.80) * fl * (1.1 * bell(ld / 0.0050) + 0.28 * bell(ld / 0.022)); g = max(g, fl * bell(ld / 0.006));

    // ---- beach grass at our feet, moving in the wind off the lake
    float gust = 0.6 + 0.4 * wave(13.0, 0.0);
    for (int i = 0; i < 3; i++) {
        float f = float(i), cell = 0.030 - 0.004 * f, base = -0.60 + 0.030 * f;
        float y = p.y - base, lean = (0.10 + 0.07 * gust * wave(3.0 + f, p.x * 0.35 + f * 0.3)) * y * y * 5.0;
        float x = (p.x - lean) / cell + 13.0 * f, j = floor(x);
        for (int z = -1; z < 2; z++) {
            float r = h1(j + float(z) + 300.0 + 70.0 * f), clump = rise(0.42, 0.75, vnoise(vec2((j + float(z)) * 0.16 + 9.0 * f, 4.0 + f))) * rise(0.55, -0.35, p.x);
            float tall = (0.16 + 0.27 * r) * clump, bx = (fract(x) - float(z) - 0.5 - (fract(r * 17.0) - 0.5) * 0.8) * cell - (fract(r * 53.0) - 0.45) * 0.55 * y * y / 0.30;
            float blade = rise(1.0, 0.45, abs(bx) / (0.0085 * (1.0 - 0.75 * y / max(tall, 0.01)) + 0.0004)) * step(y, tall);
            vec3 gc = mix(vec3(0.16, 0.11, 0.07), vec3(0.86, 0.58, 0.27), clamp(y / 0.26, 0.0, 1.0)) * (0.7 + 0.5 * fract(r * 29.0));
            gc *= mix(mix(vec3(1.0), vec3(0.95, 0.58, 0.50), red), vec3(0.17, 0.15, 0.27), dusk);
            c = mix(c, gc, blade * step(0.02, clump)); g *= 1.0 - blade * step(0.02, clump);
        }
    }
    return vec4(clamp(lift(c * 0.92), 0.0, 1.4), clamp(g, 0.0, 1.0));
}
