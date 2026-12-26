// drift: none
// Pass 1: the solar system as an old space poster would have it. 2x3 samples per character cell.
// Everything is far too big and far too close together. We drift along beside Saturn, a little above the plane of the
// planets, and look across at the sun. The planets wheel round it, each drawing a glowing trail along its orbit.
// In between lies the asteroid belt, and now and then a comet swings by, its tail always pointing away from the sun.
//
// Every body is a ball that the line of sight meets or misses, so nothing is marched step by step.
// All clocks wrap where the pattern repeats, so the picture stays steady however late it is.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define TAU 6.2831853
#define PX 0.0045        // width of one sample (the picture is 1 high)
const float F = 0.95;

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float noise3(vec3 p) { float z = floor(p.z), f = p.z - z; f = f * f * (3.0 - 2.0 * f); return mix(vnoise(p.xy + z * vec2(37.0, 17.0)), vnoise(p.xy + (z + 1.0) * vec2(37.0, 17.0)), f); }
float turn(float n) { return fract(u_time / n); }
float wave(float n, float ph) { return sin(TAU * (fract(u_time / n) + ph)); }
float bell(float x) { return exp(-min(x * x, 40.0)); }
float fall(float x) { return exp(-clamp(x, 0.0, 40.0)); }
float rise(float a, float b, float x) { x = clamp((x - a) / (b - a), 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }
vec2 rot(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

// The planets from the sun outwards: orbit, size, seconds for one round, where it starts. 5 is Saturn, see main part.
vec4 planet(int i) {
    return i == 0 ? vec4(4.7, 0.36, 31.0, 0.10) : i == 1 ? vec4(6.3, 0.58, 47.0, 0.55) : i == 2 ? vec4(8.2, 0.66, 67.0, 0.86) : i == 3 ? vec4(10.0, 0.50, 89.0, 0.30)
         : i == 4 ? vec4(14.0, 1.55, 157.0, 0.93) : i == 5 ? vec4(17.0, 1.50, 1.0, 0.0) : i == 6 ? vec4(24.5, 1.70, 331.0, 0.45) : vec4(29.0, 1.80, 467.0, 0.62);
}
vec3 tint(int i) {
    return i == 0 ? vec3(0.72, 0.66, 0.62) : i == 1 ? vec3(1.00, 0.78, 0.42) : i == 2 ? vec3(0.25, 0.62, 1.00) : i == 3 ? vec3(1.00, 0.36, 0.18)
         : i == 4 ? vec3(1.00, 0.68, 0.42) : i == 5 ? vec3(1.00, 0.82, 0.50) : i == 6 ? vec3(0.42, 0.95, 0.92) : vec3(0.28, 0.42, 1.00);
}
// where the line of sight first meets a ball; large if it misses
float ball(vec3 o, vec3 d, float r) { float b = dot(o, d), k = b * b - dot(o, o) + r * r; return k < 0.0 ? 1e5 : -b - sqrt(k) > 0.0 ? -b - sqrt(k) : 1e5; }

// The skin of planet i where n points, y towards its north
vec3 skin(int i, vec3 n, out float night) {
    night = 0.0; vec3 p = n; p.xz = rot(p.xz, -TAU * turn(i > 3 ? 23.0 : 37.0));
    if (i == 0) { float k = noise3(p * 4.0 + 9.0), r = noise3(p * 9.0); return mix(vec3(0.34, 0.31, 0.33), vec3(0.86, 0.78, 0.72), k * 0.6 + r * 0.5); }
    if (i == 1) return mix(vec3(0.92, 0.52, 0.20), vec3(1.0, 0.90, 0.62), rise(0.3, 0.7, noise3(vec3(p.x * 2.0, p.y * 6.0 + p.x * 1.6, p.z * 2.0) + 5.0)));
    if (i == 2) {
        float land = noise3(p * 2.1 + 20.0) * 0.65 + noise3(p * 5.0 + 3.0) * 0.35, l = rise(0.50, 0.56, land);
        vec3 c = mix(vec3(0.03, 0.22, 0.80), mix(vec3(0.10, 0.56, 0.20), vec3(0.72, 0.62, 0.32), rise(0.56, 0.70, land)), l);
        c = mix(c, vec3(1.0), max(rise(0.80, 0.90, abs(n.y)), 0.90 * rise(0.56, 0.72, noise3(vec3(p.x * 3.0, p.y * 6.5, p.z * 3.0) + 40.0))));
        night = l * step(0.62, noise3(p * 17.0)); return c;
    }
    if (i == 3) return mix(mix(vec3(0.52, 0.15, 0.08), vec3(1.0, 0.48, 0.22), noise3(p * 3.0 + 60.0) * 0.7 + noise3(p * 7.0) * 0.4), vec3(1.0, 0.95, 0.92), rise(0.86, 0.92, n.y));
    if (i == 4) {
        float y = n.y + 0.035 * (noise3(vec3(p.x * 3.5, n.y * 9.0, p.z * 3.5)) - 0.5) * 2.0, b = sin(y * 21.0), w = noise3(vec3(p.x * 5.0, y * 22.0, p.z * 5.0));
        vec3 c = mix(vec3(0.66, 0.27, 0.13), vec3(1.0, 0.86, 0.66), rise(-0.5, 0.6, b + (w - 0.5) * 0.9)); c = mix(c, vec3(1.0, 0.60, 0.30), 0.55 * bell((y - 0.15) * 7.0));
        float s = length(vec2(atan(p.z, p.x) * 1.0 - 0.9, (n.y + 0.33) * 2.0)); return mix(c, vec3(0.92, 0.16, 0.08), rise(0.34, 0.24, s)) + vec3(0.3, 0.2, 0.1) * bell((s - 0.36) * 16.0);
    }
    if (i == 5) { float b = sin(n.y * 17.0) * 0.5 + sin(n.y * 31.0 + 1.0) * 0.25; return mix(vec3(0.62, 0.27, 0.10), vec3(0.98, 0.76, 0.46), rise(0.15, 0.85, 0.5 + b * 0.75)); }
    if (i == 6) return mix(vec3(0.22, 0.74, 0.78), vec3(0.70, 1.0, 0.95), rise(-0.6, 0.9, p.x * 0.6 + n.y));
    return mix(mix(vec3(0.06, 0.14, 0.72), vec3(0.22, 0.44, 1.0), 0.5 + 0.5 * sin(n.y * 9.0)), vec3(0.92, 0.96, 1.0), 0.8 * rise(0.62, 0.78, noise3(vec3(p.x * 3.0, n.y * 13.0, p.z * 3.0) + 70.0)));
}

vec3 lift(vec3 c) { float l = max(c.r, max(c.g, c.b)) + 0.0005; return c * min(pow(l, -0.22), 2.6); }

vec4 scene(vec2 uv) {
    vec2 q = vec2((uv.x - 0.5) * u_aspect, 0.5 - uv.y);

    // ---- where we are: we go round slowly, level with Saturn, the sun left of the middle
    float A = TAU * turn(613.0), high = 4.4 + 1.0 * wave(97.0, 0.0);
    vec3 ro = vec3(cos(A) * 22.5, high, sin(A) * 22.5), f = vec3(-cos(A), 0.0, -sin(A)), r = vec3(sin(A), 0.0, -cos(A));
    float yaw = 0.30 + 0.05 * wave(131.0, 0.2), pit = -0.300 - 0.03 * wave(97.0, 0.0);
    vec3 fw = f * cos(yaw) + r * sin(yaw), rt = r * cos(yaw) - f * sin(yaw);
    vec3 up = vec3(0.0, cos(pit), 0.0) - fw * sin(pit); fw = fw * cos(pit) + vec3(0.0, sin(pit), 0.0);
    vec3 rd = normalize(fw * F + rt * q.x + up * q.y);

    // ---- deep space: a bright river of stars, clouds of violet and teal
    vec3 wd = rd; float az = atan(rd.z, rd.x), el = rd.y;
    float band = el * 0.90 - 0.10 - 0.42 * sin(az + 0.6), neb = noise3(rd * 3.2 + 30.0) * 0.6 + noise3(rd * 7.5 + 11.0) * 0.4;
    float river = bell(band * 2.6);
    vec3 c = vec3(0.010, 0.008, 0.030) + mix(vec3(0.30, 0.07, 0.42), vec3(0.04, 0.26, 0.40), rise(0.35, 0.65, noise3(rd * 2.3 + 50.0))) * river * rise(0.30, 0.78, neb) * 0.95;
    c += vec3(0.75, 0.28, 0.34) * river * river * rise(0.58, 0.85, neb) * 0.55;
    float g = 0.0;
    for (int i = 0; i < 2; i++) {
        float k = i == 0 ? 34.0 : 70.0; vec2 s = vec2(az * k, el * k), j = floor(s); float e = h2(j + 90.0 * float(i) + 200.0);
        float d = length(fract(s) - 0.5 - (vec2(fract(e * 91.0), fract(e * 57.0)) - 0.5) * 0.6), on = step(0.89 - 0.15 * river, e) * rise(0.24, 0.06, d);
        vec3 sc = fract(e * 23.0) < 0.3 ? vec3(1.0, 0.72, 0.50) : fract(e * 23.0) < 0.7 ? vec3(0.95, 0.95, 1.0) : vec3(0.55, 0.74, 1.0);
        c += sc * on * (0.55 + 0.35 * sin(TAU * (turn(2.0 + floor(fract(e * 17.0) * 5.0)) + e * 9.0))) * (i == 0 ? 1.0 : 0.6);
    }

    // ---- the sun: fire, a crown of rays, and light spilling over everything
    vec3 sd = -ro / length(ro); float sl = length(ro), R = 3.05, along = dot(rd, sd);
    vec3 off = rd / max(along, 0.05) - sd; vec2 o = vec2(dot(off, rt), dot(off, vec3(0.0, 1.0, 0.0))); float d = length(o) * sl / R, a = atan(o.y, o.x);
    float ray = vnoise(vec2(a * 5.0 + 40.0, d * 0.6 - mod(u_time * 0.25, 4096.0))) * 0.6 + vnoise(vec2(a * 13.0 + 90.0, d * 1.3 - mod(u_time * 0.5, 4096.0))) * 0.4;
    ray = mix(ray, 0.5, rise(2.9, 3.14, abs(a)));
    float cor = fall((d - 1.0) * (2.9 - 2.0 * ray));
    vec3 halo = vec3(1.0, 0.33, 0.07) * cor * (0.16 + 0.95 * ray * ray) + vec3(0.80, 0.14, 0.10) * fall((d - 1.0) * 0.60) * 0.26;
    c += halo * step(1.0, d) * step(0.0, along);
    float best = 1e5; g = max(g, 0.22 * cor * step(1.0, d));
    if (d < 1.0 && along > 0.0) {
        best = sl - R; float z = sqrt(1.0 - d * d); vec3 n = vec3(o * sl / R, z);
        float b = noise3(n * 5.0 + vec3(0.0, mod(u_time * 0.10, 512.0), 0.0)), e = noise3(n * 12.0 - vec3(0.0, mod(u_time * 0.21, 512.0), 0.0));
        float h = b * 0.62 + e * 0.38;
        c = mix(vec3(1.00, 0.36, 0.08), vec3(1.20, 0.74, 0.30), rise(0.24, 0.54, h)); c = mix(c, vec3(1.30, 1.12, 0.86), rise(0.50, 0.72, h));
        c = mix(c, vec3(1.10, 0.42, 0.10), 0.6 * (1.0 - z) * (1.0 - z)); g = 0.16;
    }

    // ---- the planets
    float sat = A - 0.245 + 0.045 * wave(211.0, 0.0); vec3 hitp = vec3(0.0), cen = vec3(0.0); int who = -1;
    vec3 P5 = vec3(cos(sat) * 17.0, 0.55, sin(sat) * 17.0), moon = vec3(0.0); float air = 0.0; vec3 airc = vec3(0.0);
    vec3 trail = vec3(0.0); float tp = rd.y < -0.002 ? -ro.y / rd.y : 1e5; vec3 w = ro + rd * min(tp, 400.0); float wr = length(w.xz), wa = atan(w.z, w.x) / TAU;
    float foot = max(tp * PX * 0.62 * mix(1.0, 1.0 / max(-rd.y, 0.02), abs(dot(normalize(w.xz + 0.001), normalize(rd.xz)))), 0.012);
    for (int i = 0; i < 8; i++) {
        vec4 k = planet(i); float an = i == 5 ? sat / TAU : turn(k.z) + k.w;
        vec3 C = i == 5 ? P5 : vec3(cos(an * TAU) * k.x, 0.0, sin(an * TAU) * k.x); vec3 v = ro - C;
        float t = ball(v, rd, k.y); if (t < best) { best = t; who = i; cen = C; hitp = v + rd * t; }
        // a thin shell of lit air round it
        float m = dot(-v, rd), e = length(v + rd * m) / k.y;
        if (m > 0.0 && m < best + k.y && e > 1.0) { float x = fall((e - 1.0) * 8.0) * (0.25 + 0.75 * clamp(dot(normalize(v + rd * m), -normalize(C)) + 0.35, 0.0, 1.0)); if (x > air) { air = x; airc = tint(i) * step(0.5, float(i)); } }
        if (i == 2) { moon = C + vec3(cos(TAU * turn(13.0)), 0.25, sin(TAU * turn(13.0))) * 1.25; }
        // its path, brightest just behind it
        float back = fract(an - wa); trail += tint(i) * rise(1.9, 0.5, abs(wr - k.x) / foot) * (0.20 + 1.15 * fall(back * 4.5)) * min(0.05 / foot + 0.45, 1.0) * rise(110.0, 60.0, tp);
    }
    // the asteroid belt
    vec2 b = vec2(fract(wa - turn(211.0)) * 420.0, wr * 5.2), j = floor(b); float e = h2(j + 700.0);
    float rock = step(0.42, e) * rise(0.40, 0.18, length((fract(b) - 0.5 - (vec2(fract(e * 51.0), fract(e * 87.0)) - 0.5) * 0.5) * vec2(1.0, 1.0))) * bell((wr - 11.9) / 0.62);
    if (tp < best) { c += trail + vec3(0.80, 0.62, 0.46) * rock * (0.35 + 0.65 * fract(e * 13.0)) * rise(40.0, 14.0, tp) * 0.9; g = max(g, 0.35 * min(dot(trail, vec3(0.4)), 1.0)); }
    float tm = ball(ro - moon, rd, 0.19);
    if (tm < best) { best = tm; who = -2; vec3 n = (ro + rd * tm - moon) / 0.19; c = vec3(0.78, 0.76, 0.80) * (0.10 + 0.95 * max(dot(n, -normalize(moon)), 0.0)); g = 0.0; }

    vec3 ax = normalize(vec3(0.0, 0.88, 0.0) + r * 0.34 - f * 0.20);                     // Saturn leans over, its rings open towards us
    if (who >= 0) {
        vec4 k = planet(who); vec3 n = hitp / k.y, l = normalize(-normalize(cen) * 1.0 + normalize(ro - cen) * 0.85 + vec3(0.0, 0.55, 0.0) - r * 0.45), m = n; float night;   // the light is cheated round to our side, as on the posters
        if (who == 5) m = vec3(dot(n, normalize(cross(ax, f))), dot(n, ax), dot(n, cross(ax, normalize(cross(ax, f)))));
        else if (who == 6) m = n.yxz;
        vec3 s = skin(who, m, night); float nl = dot(n, l), day = rise(-0.12, 0.45, nl), rim = 1.0 - max(dot(n, -rd), 0.0);
        float sh = 1.0;
        if (who == 5) { float h = -dot(hitp, ax) / (dot(l, ax) + 0.001); if (h > 0.0) { float x = length(hitp + l * h) / k.y; sh = 1.0 - 0.70 * rise(1.25, 1.32, x) * rise(2.30, 2.22, x); } }
        c = s * (vec3(1.12, 1.0, 0.88) * day * sh + vec3(0.110, 0.085, 0.230)) + vec3(1.0, 0.70, 0.30) * night * (1.0 - day) * 0.9;
        c += tint(who) * rim * rim * rim * (0.16 + 0.95 * day) * (who == 0 ? 0.1 : 0.8); g = 0.05 * day;
    } else if (air > 0.0) c += airc * air * 0.60;
    // ---- the rings of Saturn
    vec3 v = ro - P5; float h = -dot(v, ax) / dot(rd, ax);
    if (h > 0.0 && h < best) {
        vec3 p = v + rd * h; float x = length(p) / 1.5, on = rise(1.24, 1.30, x) * rise(2.36, 2.30, x);
        if (on > 0.0) {
            float gr = 0.62 + 0.38 * sin(x * 34.0) * sin(x * 13.0 + 1.0), gap = rise(0.035, 0.018, abs(x - 1.98)), thin = rise(1.24, 1.55, x);
            vec3 l = -normalize(P5); float bb = dot(p, l), dark = bb < 0.0 ? rise(0.92, 1.06, length(p - l * bb) / 1.5) : 1.0;
            vec3 k = mix(vec3(0.74, 0.46, 0.28), vec3(1.0, 0.88, 0.66), gr) * (0.10 + 1.0 * dark);
            c = mix(c, k, on * (0.45 + 0.50 * thin) * (0.70 + 0.30 * gr) * (1.0 - 0.92 * gap)); g *= 1.0 - on * 0.8;
        }
    }
    // ---- the comet: a long flat loop round the sun, quick when it is near
    float ph = TAU * turn(83.0), ec = ph + 0.80 * sin(ph); vec3 K = vec3(cos(ec) * 15.0 - 8.5, 1.8 + 2.2 * sin(ec), sin(ec) * 9.5); K.xz = rot(K.xz, 0.9 + A);
    vec3 td = normalize(K), kv = K - ro; float len = 3.2 + 4.5 * fall((length(K) - 6.0) * 0.18), kd = dot(td, rd), den = max(1.0 - kd * kd, 0.001);
    float u = clamp((kd * dot(kv, rd) - dot(kv, td)) / den, 0.0, len), z = dot(kv + td * u, rd), far = length(kv + td * u - rd * z);
    if (z > 0.0 && z < best) {
        float s = u / len, wd2 = 0.05 + 0.50 * s; float tail = bell(far / wd2) * (1.0 - s) * (1.0 - s) * (0.7 + 0.5 * vnoise(vec2(u * 3.0 - mod(u_time * 4.0, 4096.0), far * 9.0)));
        float head = bell(length(kv - rd * dot(kv, rd)) / 0.17); c += vec3(0.42, 0.82, 1.0) * tail * 0.85 + vec3(0.95, 1.0, 1.0) * head; g = max(g, 0.6 * head + 0.15 * tail);
    }
    return vec4(clamp(lift(c), 0.0, 1.4), clamp(g, 0.0, 1.0));
}
