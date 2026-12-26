// drift: none
// Pass 1: the back seat of the family car, late in the 1980s, on the way home at night in the rain.
// 2x3 samples per character cell. We are small and sit low in the middle, looking up between our parents, who are
// only dark shapes against the glass. The wipers go back and forth, the drops gather again behind them, and one
// after another the street lamps come out of the dark, pass over us and are gone.
//
// The car itself is worked out beforehand (tools/make_car.py): the picture sheet says for every point which way its
// surface faces, what it is, how open it is and how far away. Here that is lit, and the world outside is drawn.
// All clocks wrap where the pattern repeats, so the picture stays steady however late it is.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define TAU 6.2831853
#define GAP 36.0                          // metres between the street lamps
#define SODIUM vec3(1.00, 0.56, 0.20)
const vec3 CAM = vec3(0.0, 0.90, 0.15);   // these four are the camera of tools/make_car.py
const float YAW = 0.0, PITCH = 0.165, F = 0.95;

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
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
float rbox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return -(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r); }
// how far inside a window: at the sides by (z, y), in front by (x, y). The same as in tools/make_car.py.
float sideWin(vec2 q) {
    float front = min(rbox(q - vec2(1.12, 1.190), vec2(0.37, 0.245), 0.05), (1.43 - (q.y - 0.93) * 1.10 - q.x) * 0.67);
    return max(rbox(q - vec2(0.300, 1.190), vec2(0.370, 0.245), 0.06), front);
}
float windscreen(vec2 q) { return rbox(q - vec2(0.0, 1.210), vec2(0.705 - 0.28 * max(q.y - 0.95, 0.0), 0.262), 0.06); }

// Rain on the glass at q, in metres. xy = how far it bends the view, z = drop here, w = wiped clear by a run of water
vec4 rain(vec2 q, float slant) {
    vec4 o = vec4(0.0);
    vec2 g = q / 0.030, i = floor(g), f = fract(g) - 0.5;
    float r = h2(i + 11.0), life = fract(r * 17.0 + turn(9.0 + floor(r * 3.0) * 4.0));
    vec2 d = f - (vec2(fract(r * 57.0), fract(r * 91.0)) - 0.5) * 0.5;
    float rad = 0.14 + 0.26 * fract(r * 33.0), m = rise(rad, rad * 0.6, length(d)) * step(0.35, r) * rise(1.0, 0.8, life) * rise(0.0, 0.05, life);
    o.xy = d / rad * m; o.z = m;
    // the big ones that run down, each leaving a trail
    q.x += q.y * slant;
    float c = floor(q.x / 0.047), cr = h1(c + 40.0), x = q.x / 0.047 - c - 0.5 - (cr - 0.5) * 0.4 - 0.13 * sin(q.y * 46.0 + cr * 20.0);
    float y = q.y / 0.34 + turn(5.0 + floor(cr * 4.0) * 1.5) + cr, k = fract(y);
    y = (k - 0.12) * 0.34 / 0.047;
    m = rise(0.27, 0.15, length(vec2(x, y * (y > 0.0 ? 0.55 : 0.9))));
    o.xy = mix(o.xy, vec2(x, y) * 4.0, m); o.z = max(o.z, m);
    o.w = rise(0.20, 0.10, abs(x)) * step(0.12, k) * rise(0.85, 0.12, k);
    return o;
}

#define WIPE 2.9        // seconds for the wipers to go over and back
// The two wipers: g is the place on the windscreen in metres, along the glass.
// x = how much of a blade is here, y = seconds since one last went by (large where they do not reach), z = which pass that was
vec3 wipers(vec2 g) {
    vec3 o = vec3(0.0, 99.0, 0.0);
    float ph = turn(WIPE), beat = mod(floor(u_time / WIPE), 64.0);
    for (int i = 0; i < 2; i++) {
        vec2 d = g - vec2(i == 0 ? -0.60 : 0.03, -0.050); float l = length(d);
        float a = atan(d.y, d.x), at = 0.98 + 0.90 * cos(TAU * ph);
        o.x = max(o.x, rise(0.0150, 0.0090, abs(a - at) * l) * step(0.10, l) * step(l, 0.775));
        o.x = max(o.x, rise(0.022, 0.014, abs(a - at + 0.035) * l) * step(l, 0.42));
        float k = (a - 0.98) / 0.90;
        if (abs(k) < 1.0 && l < 0.775 && l > 0.10) {
            float b = acos(k) / TAU, one = fract(ph - b), two = fract(ph + b), age = min(one, two) * WIPE;
            // counted so that the number is the same again when the beat wraps
            if (age < o.y) { o.y = age; o.z = beat * 2.0 + (one < two ? step(ph, b) * -2.0 : 1.0 - 2.0 * step(ph, 1.0 - b)) + 2.0; o.z = mod(o.z, 128.0); }
        }
    }
    return o;
}

// The drops on the windscreen: each spot fills again some time after the wiper has gone by
vec3 drops(vec2 g, float age, float pass) {
    vec3 o = vec3(0.0);
    for (int j = 0; j < 2; j++) {
        float sz = j == 0 ? 0.044 : 0.026; vec2 q = g / sz + 7.0 * float(j), i = floor(q);
        float r = h2(i + vec2(pass * 7.0 + 11.0, float(j) * 50.0)), born = fract(r * 57.0) * 2.3 + 0.06;
        vec2 d = fract(q) - 0.5 - (vec2(fract(r * 91.0), fract(r * 37.0)) - 0.5) * 0.45;
        float rad = (0.16 + 0.22 * fract(r * 23.0)) * (1.0 + 0.7 * fall((age - born) * 9.0)), m = rise(rad, rad * 0.55, length(d)) * step(0.22, r) * step(born, age);
        o = m > o.z ? vec3(d / rad, m) : o;
    }
    return o;
}

// The world outside, looking along rd. The road runs along z; we drive in the right-hand lane.
vec3 outside(vec3 rd, float tv, float film, out float glow) {
    float bend = 0.00075 * wave(71.0, 0.0) + 0.00045 * wave(43.0, 0.3);      // the road curves gently, now this way, now that
    vec3 c = mix(vec3(0.062, 0.036, 0.048), vec3(0.005, 0.010, 0.034), rise(-0.02, 0.50, rd.y));
    c += vec3(0.022, 0.013, 0.016) * vnoise(vec2(atan(rd.x, rd.z) * 5.0, rd.y * 13.0)) * rise(0.6, 0.05, rd.y);
    glow = 0.0;
    float sx = rd.x > 0.0 ? 1.0 : -1.0, ax = max(abs(rd.x), 0.001);
    // woods far back, then the town, then houses with their lights on
    float t = (sx > 0.0 ? 34.0 : 40.0) / ax, z = t * rd.z + tv, y = t * rd.y, fog = fall(t * 0.010);
    float tree = 4.5 + 5.0 * vnoise(vec2(z / 4.5, sx * 7.0)) + 2.0 * vnoise(vec2(z / 1.5, 3.0));
    c = mix(c, vec3(0.020, 0.022, 0.036), rise(-0.3, 0.3, tree - y) * fog);
    // the lights of the town beyond, too soft to make out
    for (int i = 0; i < 2; i++) {
        float X = i == 0 ? 30.0 : 52.0; t = X / ax; z = t * rd.z + tv; y = t * rd.y + 1.4;
        vec2 q = vec2(z / (i == 0 ? 3.6 : 6.0), y / (X * 0.080)), j = floor(q); float e = h2(vec2(mod(j.x, 512.0), j.y + 30.0 * sx + 60.0 + 9.0 * float(i)));
        if (e > 0.66 && j.y > -0.5 && j.y < 2.5) {
            float dd = length((fract(q) - 0.5 - 0.3 * (vec2(fract(e * 91.0), fract(e * 57.0)) - 0.5)) * vec2(1.48, 1.0)), disk = rise(0.27, 0.20, dd);
            vec3 lc = fract(e * 37.0) < 0.5 ? vec3(1.0, 0.60, 0.24) : fract(e * 37.0) < 0.68 ? vec3(1.0, 0.24, 0.20) : fract(e * 37.0) < 0.84 ? vec3(0.30, 0.95, 0.62) : vec3(0.62, 0.76, 1.0);
            c += lc * disk * (0.36 + 0.25 * rise(0.12, 0.22, dd)) * fall(t * 0.006); glow = max(glow, 0.3 * disk);
        }
    }
    t = (sx > 0.0 ? 15.0 : 20.0) / ax; z = t * rd.z + tv; y = t * rd.y + 1.41; fog = fall(t * 0.012);
    float id = floor(z / 24.0), r = h2(vec2(mod(id, 768.0), sx * 9.0 + 20.0)), hx = z - (id + 0.5) * 24.0 - (r - 0.5) * 5.0;
    if (r > 0.28) {
        float w = 5.0 + 1.5 * fract(r * 13.0), two = step(0.55, fract(r * 29.0)), wall = 3.0 + 2.4 * two;
        float in1 = step(abs(hx), w) * step(y, wall), roof = step(abs(hx), (wall + 2.6 - y) * w / 2.4) * step(wall, y);
        c = mix(c, vec3(0.055, 0.050, 0.066), in1 * fog); c = mix(c, vec3(0.022, 0.020, 0.030), roof * fog); glow *= 1.0 - max(in1, roof);
        vec2 q = vec2(hx / 2.5, y / 2.6), i = floor(q); q = abs(fract(q) - vec2(0.5, 0.56));
        float lit = step(0.60, h2(i + vec2(r * 300.0, 5.0))) * in1 * rise(0.25, 0.20, q.x) * rise(0.27, 0.22, q.y) * step(0.0, y) * (1.0 - 0.75 * max(rise(0.035, 0.015, q.x), rise(0.035, 0.015, q.y)));
        vec3 lc = fract(r * 71.0 + i.x * 0.37) > 0.78 ? vec3(0.45, 0.62, 1.0) * (0.75 + 0.25 * vnoise(vec2(u_time * 5.0, r * 50.0))) : vec3(1.0, 0.68, 0.32);
        c = mix(c, lc * 0.95, lit * fog); glow = max(glow, lit * 0.55 * fog);
        float porch = bell(length(vec2(hx - w * 0.3, y - 2.3)) * 1.1); c += vec3(1.0, 0.70, 0.36) * porch * 0.55 * fog;
    }
    // the ground: wet road, a line down the middle, lawns
    if (rd.y < -0.004) {
        t = -1.41 / rd.y; float x = t * rd.x - bend * t * t; z = t * rd.z + tv; fog = fall(t * 0.012);
        float road = rise(4.1, 3.8, abs(x + 1.9));
        vec3 k = mix(vec3(0.018, 0.026, 0.024), vec3(0.030, 0.030, 0.042), road);
        k += vec3(0.75, 0.55, 0.16) * 0.55 * road * rise(0.10, 0.05, abs(x + 1.9)) * step(fract(z / 9.0), 0.4);
        k += vec3(0.8) * 0.35 * rise(0.10, 0.05, abs(x - 1.7));
        k += vec3(1.0, 0.86, 0.62) * 0.40 * bell((x - 0.2) / (1.0 + t * 0.07)) * rise(2.0, 7.0, t) * fall(t * 0.055) * step(0.0, rd.z) * (0.7 + 0.6 * vnoise(vec2(x * 3.0, z / 1.125)));
        c = mix(c, k, fog);
    }
    // street lamps, and the long smears they leave on the wet road
    for (int i = 0; i < 8; i++) {
        float n = floor(tv / GAP) + float(i), side = mod(n, 2.0) < 0.5 ? 1.0 : -1.0;
        vec3 v = vec3(side > 0.0 ? 3.9 : -7.2, 5.7, n * GAP - tv); if (v.z < -14.0) continue; v.x += bend * v.z * v.z;
        float far = length(v), a = dot(v, rd);
        if (a > 0.0) {
            float d = length(v - rd * a), sz = 0.26 + far * 0.0095;
            float core = rise(sz, sz * 0.75, d), halo = 0.46 / (1.0 + d * d * 0.9 / (1.0 + far * 0.03));
            // the glare on wet glass: a long soft streak up and down, stronger in the film a wiper leaves behind
            vec3 e = (v - rd * a) / far; halo += (0.30 + 0.55 * film) * bell(e.x / 0.010) * fall(abs(e.y) * (11.0 - 4.0 * film));
            c += SODIUM * (core * 1.1 + halo * fall(far * 0.010) * rise(0.0, 4.0, a)); c += vec3(0.25, 0.22, 0.12) * core; glow = max(glow, core);
            float pole = abs(v.x * rd.z - v.z * rd.x) / max(length(rd.xz), 0.01), py = rd.y * length(v.xz) / max(length(rd.xz), 0.01);
            c = mix(c, vec3(0.03), 0.9 * rise(0.10, 0.05, pole) * step(py, 5.7) * step(-1.41, py) * step(core, 0.5));
        }
        v.y = -8.5; far = length(v); a = dot(v, rd);
        if (a > 0.0 && rd.y < 0.0) { vec3 e = v - rd * a; c += SODIUM * 0.55 * bell(length(e.xz) / (0.35 + far * 0.012)) * bell(e.y / (2.0 + far * 0.10)) * fall(far * 0.012) * (0.6 + 0.6 * vnoise(vec2(rd.x * 60.0, rd.y * 240.0))); }
    }
    // the car ahead of us, and now and then one coming the other way
    for (int i = 0; i < 4; i++) {
        float s = i < 2 ? 1.0 : -1.0, o = mod(float(i), 2.0) < 0.5 ? 0.68 : -0.68, zc = i < 2 ? 27.0 + 5.0 * wave(37.0, 0.0) : 190.0 - turn(29.0) * 29.0 * 24.0;
        vec3 v = vec3((i < 2 ? 0.2 : -3.9) + o + bend * zc * zc, -0.72, zc);
        float a = dot(v, rd); if (a < 0.0) continue;
        float d = length(v - rd * a), sz = 0.13 + a * 0.005, core = rise(sz, sz * 0.6, d);
        vec3 lc = i < 2 ? vec3(1.0, 0.10, 0.07) : vec3(1.0, 0.94, 0.80);
        c += lc * (core * 1.2 + (i < 2 ? 0.16 : 0.55) / (1.0 + d * d * 5.0)); glow = max(glow, core);
        v.y = -2.1; a = dot(v, rd); vec3 e = v - rd * a; c += lc * 0.45 * bell(e.x / (0.16 + a * 0.004)) * bell(e.y / 0.9);
    }
    // the rain itself, lit where there is light behind it
    vec2 q = rd.xy / max(rd.z, 0.05) - vec2(bend * 60.0, 0.02); float an = atan(q.y, q.x) / TAU * 150.0, rn = h1(floor(an) + 500.0);
    float st = fract(log2(length(q) + 0.02) * 0.9 - turn(0.9 + 0.5 * rn) + rn * 7.0);
    c *= 1.0 + 1.5 * rise(0.35, 0.10, abs(fract(an) - 0.5)) * rise(0.16, 0.0, st) * step(0.4, fract(rn * 31.0)) * rise(0.04, 0.2, length(q));
    return c;
}

// Light from a lamp at lp reaches the point p only through the glass. The rain on it leaves its shadow in the light.
float through(vec3 p, vec3 l) {
    float a = 9.0, b = l.z > 0.0 ? (1.55 - (p.y - 0.93) * 1.10 - p.z) / max(l.z + 1.10 * l.y, 0.001) : (-0.75 - p.z) / min(l.z, -0.001);
    float s = l.x > 0.0 ? 1.0 : -1.0;
    a = (0.76 - 0.30 * (p.y - 0.92) - s * p.x) / max(s * l.x + 0.30 * l.y, 0.001);
    vec3 q = p + l * min(a, b);
    float w = a < b ? sideWin(q.zy) : l.z > 0.0 ? windscreen(q.xy) : rbox(q.xy - vec2(0.0, 1.13), vec2(0.60, 0.19), 0.08);
    vec2 g = a < b ? q.zy : q.xy;
    float wet = vnoise(vec2(g.x * 34.0 + g.y * 9.0, g.y * 5.0 + mod(u_time * 0.8, 4096.0)));
    return rise(-0.012, 0.022, w) * (0.62 + 0.55 * wet);
}

// Lifts the dark parts so that the characters can show them; the colours keep their hue
vec3 lift(vec3 c) { float l = max(c.r, max(c.g, c.b)) + 0.0005; return c * min(1.08 * pow(l, -0.46), 5.5); }

vec4 scene(vec2 uv) {
    vec2 p = vec2((uv.x - 0.5) * u_aspect, 0.5 - uv.y);
    vec2 at = floor(vec2(clamp(p.x, -1.29, 1.29) * 400.0 + 520.0, 220.0 - p.y * 400.0)) + 0.5;
    vec3 n = normalize(texture2D(cogl_sampler1, at / vec2(1040.0, 880.0)).rgb * 2.0 - 1.0);
    vec3 s = texture2D(cogl_sampler1, (at + vec2(0.0, 440.0)) / vec2(1040.0, 880.0)).rgb;
    float mz = floor(s.r * 255.0 + 0.5), m = floor(mz / 8.0), ao = s.g, g = 0.0;
    vec3 rd = normalize(vec3(p, F));
    rd.yz = vec2(cos(PITCH) * rd.y + sin(PITCH) * rd.z, cos(PITCH) * rd.z - sin(PITCH) * rd.y);
    rd.xz = vec2(cos(YAW) * rd.x + sin(YAW) * rd.z, cos(YAW) * rd.z - sin(YAW) * rd.x);
    float tv = mod(u_time * 12.0, GAP * 512.0);
    vec3 c;

    if (m < 0.5) {
        // ---- a window
        float sx = rd.x > 0.0 ? 1.0 : -1.0;
        float a = (0.76 - 0.30 * (CAM.y - 0.92) - sx * CAM.x) / max(sx * rd.x + 0.30 * rd.y, 0.001);
        float b = (1.55 - 1.10 * (CAM.y - 0.93) - CAM.z) / max(rd.z + 1.10 * rd.y, 0.001);
        vec3 q = CAM + rd * min(a, b);
        bool front = b < a;
        vec4 w = vec4(0.0); vec3 wp = vec3(0.0); float film = 0.0;
        if (front) {
            vec2 k = vec2(q.x, (q.y - 0.945) * 1.487);
            wp = wipers(k);
            if (wp.y > 90.0) w = rain(k, 0.10); else { w.xyz = drops(k, wp.y, wp.z); film = fall(wp.y * 4.5); }
        } else w = rain(q.zy, -0.55);
        vec3 d = normalize(rd - (front ? vec3(w.x, w.y, 0.0) : vec3(0.0, w.y, w.x)) * 0.36 * w.z);
        d.y += 0.0016 * (vnoise(vec2(mod(u_time * 3.1, 4096.0), 1.0)) - 0.5);         // the road is not quite smooth
        float gl, wipe = wp.x;
        c = outside(d, tv, film, gl);
        float flare = bell((fract(tv / GAP - 0.28) - 0.5) * GAP / 7.0);       // every drop catches the lamp as it passes over
        // a drop is a small lens: darker at the top, bright below, catching every light around it
        c = mix(c, c * 1.5 + (vec3(0.040, 0.048, 0.085) + SODIUM * (0.05 + 0.42 * flare)) * (0.75 - 0.65 * w.y), w.z);
        g = max(gl * (1.0 - 0.3 * w.z), 0.35 * w.z * rise(0.2, -0.6, w.y) * flare);
        c = mix(c, vec3(0.008), wipe * 0.96); g *= 1.0 - wipe;
        return vec4(clamp(lift(c * 1.55), 0.0, 1.4), clamp(g, 0.0, 1.0));
    }

    // ---- the car: where this point is, and what it is made of
    vec3 q = CAM + rd * 0.25 * exp2((floor(s.b * 255.0 + 0.5) * 8.0 + mz - m * 8.0 + 0.5) / 2048.0 * 3.6);
    vec3 k = vec3(0.115, 0.034, 0.040);                                       // 1 the seats: dark red velour
    float sh = 0.10;
    if (m > 1.5 && m < 2.5 || m > 13.5 && m < 14.5) { k = vec3(0.085, 0.062, 0.066); sh = 0.35; }
    else if (m > 2.5 && m < 3.5) k = vec3(0.085, 0.068, 0.062);
    else if (m > 3.5 && m < 4.5) k = vec3(1.25, 0.84, 0.64);
    else if (m > 4.5 && m < 5.5) { k = vec3(0.20, 0.115, 0.075); sh = 0.6; }
    else if (m > 5.5 && m < 6.5) { k = vec3(0.72, 0.34, 0.14); sh = 0.6; }
    else if (m > 6.5 && m < 7.5) k = vec3(0.20, 0.27, 0.42);                  // his denim jacket
    else if (m > 7.5 && m < 8.5) k = vec3(0.62, 0.42, 0.44);
    else if (m > 9.5 && m < 10.5) { k = vec3(0.22); sh = 0.8; }
    else if (m > 10.5 && m < 11.5) k = vec3(0.13, 0.12, 0.13);

    // ---- light: a little blue from the sky, the glow of the dashboard, and the lamps going by
    vec3 li = vec3(0.115, 0.120, 0.215) * ao * (0.55 + 0.45 * n.y * n.y + 0.25 * max(n.x, 0.0)), hi = vec3(0.0);
    vec3 v = vec3(-0.02, 0.86, 1.10) - q; float d2 = dot(v, v);
    li += vec3(0.16, 0.85, 0.50) * 0.055 * max(dot(n, v) / sqrt(d2) * 0.8 + 0.2, 0.0) / (d2 + 0.10) * ao;
    for (int i = 0; i < 4; i++) {
        float z, I; vec3 lc = SODIUM, l;
        if (i < 3) {
            float id = floor(tv / GAP + 0.5) + float(i) - 1.0; z = id * GAP - tv;
            l = vec3(mod(id, 2.0) < 0.5 ? 4.4 : -8.2, 5.7 + CAM.y, z) - q; I = 185.0;
        } else {
            // the one coming the other way lights the roof and their faces
            z = 190.0 - turn(29.0) * 29.0 * 24.0; if (z < 0.5) continue;
            l = vec3(-3.9, 0.35, z) - q; I = 60.0 * rise(0.5, 16.0, z); lc = vec3(1.0, 0.92, 0.76);
        }
        float dd = dot(l, l); l /= sqrt(dd); I /= dd + 22.0;
        float nl = dot(n, l);
        li += lc * I * 0.034 * ao;                                             // what the inside of the car throws back
        if (nl <= -0.15) continue;
        float t = through(q + n * 0.01, l) * (0.35 + 0.65 * ao);
        li += lc * I * max(nl * 0.87 + 0.13, 0.0) * t;
        hi += lc * I * t * pow(max(dot(n, normalize(l - rd)), 0.0), 22.0);
    }
    c = k * li * 0.95 + hi * sh * 0.35;
    // our parents are only dark shapes, with the faintest line of light round them
    if (m > 3.5 && m < 8.5) {
        float rim = 1.0 - max(dot(n, -rd), 0.0); rim *= rim; rim *= rim;
        c = c * 0.0 + vec3(0.0022, 0.0022, 0.0042) + (vec3(0.004, 0.0045, 0.008) + li * 0.012) * rim;
    }

    if (m > 13.5 && m < 14.5) {
        // ---- the radio: a green dial with a red needle, and the clock over it
        vec2 o = q.xy - vec2(0.0, 0.770);
        float dial = step(abs(o.y - 0.010), 0.014) * step(abs(o.x), 0.080);
        c = mix(c, vec3(0.03, 0.20, 0.12) * (0.65 + 0.35 * step(0.5, fract(o.x * 40.0))), dial);
        c = mix(c, vec3(1.0, 0.22, 0.10), dial * step(abs(o.x - 0.030), 0.005));
        float ck = 0.0;
        c = mix(c, vec3(0.10, 0.62, 0.38), ck); g = max(dial * 0.10, ck * 0.35);
    } else if (m > 17.5) {
        // ---- the mirror: the dark behind us, and the lamp that has just gone by
        float x = q.x + 0.05 - 0.10 * fract(tv / GAP);
        c = vec3(0.022, 0.022, 0.040) + SODIUM * 0.9 * bell(length(vec2(x, q.y - 1.397)) / 0.010) * fall(fract(tv / GAP) * 2.0);
    }
    return vec4(clamp(lift(c), 0.0, 1.4), clamp(g, 0.0, 1.0));
}
