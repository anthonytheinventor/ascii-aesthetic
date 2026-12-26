// drift: none
// Pass 1: northern lights over a frozen lake. 2x3 samples per character cell.
// We stand still on the snowy bank. Curtains of light fold and drift above the far hills and lie mirrored in
// the ice. On the right an old log cabin with lit windows, coloured bulbs along the eave and smoke from the
// chimney; out on the ice someone with a child and a dog, and a lantern beside them, looking up.
// Now and then: the lights flare up and dance, a star falls, a night train passes on the far shore.
//
// The picture is a stack of flat layers. The ice is drawn by turning the sample point up into the mirrored
// scene before the layers are drawn, so the mirror image costs nothing extra.
// All clocks wrap where the pattern repeats, so the picture stays steady however late it is.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define PX 0.0045        // width of one sample (the picture is 1 high)
#define HZ -0.130        // the far shore
#define TAU 6.2831853
#define FLARE 83.0       // seconds between the flares
#define TRAIN 191.0      // seconds between the trains
#define LAMP vec3(1.00, 0.66, 0.26)

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// A clock for scrolling noise: the noise repeats every 4096 cells.
float clock(float rate) { return mod(u_time * rate, 4096.0); }
// A slow wave, n seconds long.
float wave(float n, float ph) { return sin(TAU * (fract(u_time / n) + ph)); }
// Coverage of the inside of an edge, e inside it.
float edge(float e) { return clamp(e / PX * 0.7 + 0.5, 0.0, 1.0); }
float bell(float x) { return exp(-min(x * x, 40.0)); }
float fall(float x) { return exp(-clamp(x, 0.0, 40.0)); }
float rise(float a, float b, float x) { x = clamp((x - a) / (b - a), 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }
// Distance from p to the line a-b; the second number says how far along it.
vec2 line(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; float h = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0); return vec2(length(p - a - d * h), h); }
// How far p is inside a box of half size b.
float box(vec2 p, vec2 b) { p = b - abs(p); return min(p.x, p.y); }

// A snowy fir, p measured from its foot, h high. x = coverage, y = snow on this spot, 0 to 1.
vec2 fir(vec2 p, float h, float seed) {
    float t = p.y / h;
    if (t < -0.02 || t > 1.02 || abs(p.x) > 0.26 * h) return vec2(0.0);
    float n = 7.0 + 4.0 * h1(seed) + 7.0 * step(0.9, h), k = t * n + 0.5 * abs(p.x) / h * n, f = fract(k), r = h1(floor(k) * 3.7 + seed + step(0.0, p.x) * 11.0);
    float hw = (1.0 - t) * h * (0.17 + 0.07 * r) * (1.12 - 0.62 * f);
    float a = edge(hw - abs(p.x)) * step(0.05, t);
    a = max(a, edge(0.016 * h - abs(p.x)) * step(0.0, t) * step(t, 0.12));
    float snow = rise(0.38, 0.05, f) * (0.45 + 0.55 * step(0.35, vnoise(p / h * vec2(22.0, 9.0) + seed)));
    return vec2(a, snow * step(0.05, t));
}

vec4 scene(vec2 uv) {
    vec2 p = vec2((uv.x - 0.5) * u_aspect, 0.5 - uv.y);
    // the camera breathes: near things move more than far ones
    vec2 cam = vec2(0.0030 * wave(47.0, 0.0), 0.0016 * wave(31.0, 0.3)), nr = p + cam * 2.5;
    p += cam;

    // ---- the mood of the sky: green with a violet crown, ice blue, green under deep rose
    float hour = 3.0 * fract(u_time / 600.0);
    vec3 m = vec3(rise(1.0, 0.25, min(hour, 3.0 - hour)), rise(1.0, 0.25, abs(hour - 1.0)), rise(1.0, 0.25, abs(hour - 2.0)));
    m /= m.x + m.y + m.z + 0.001;
    vec3 body = m.x * vec3(0.16, 1.00, 0.46) + m.y * vec3(0.12, 0.86, 0.90) + m.z * vec3(0.34, 1.00, 0.40);
    vec3 crown = m.x * vec3(0.72, 0.20, 1.00) + m.y * vec3(0.42, 0.30, 1.00) + m.z * vec3(1.00, 0.16, 0.42);
    // the flare: rises in a few seconds, dances, dies away
    float ft = fract(u_time / FLARE) * FLARE;
    float flare = rise(30.0, 37.0, ft) * rise(62.0, 46.0, ft);
    float power = 0.96 + 0.14 * wave(67.0, 0.2) + 0.30 * flare;
    vec3 amb = (body * 0.75 + crown * 0.25) * power;         // the light it throws on the snow

    // ---- the shores: where the land on either side meets the ice
    float land = max(rise(-0.02, 0.25, p.x), 0.72 * rise(-0.40, -0.86, p.x));
    float foot = HZ - 0.112 * land + 0.004 * sin(p.x * 31.0) * land;

    // ---- the ice turns the sample point up into the mirrored scene; far things turn at the far shore, near ones at theirs
    float depth = HZ - p.y, ice = edge(foot - p.y);
    vec2 q = p, s = p;
    vec2 fl = vec2(0.0);
    float wob = 0.0;
    if (depth > 0.0) {
        float far = 1.0 / (depth + 0.05);
        fl = vec2(p.x * far * 0.42, far);
        wob = vnoise(fl * vec2(2.2, 5.0)) - 0.5;
        q.y = HZ + depth * 1.18 + wob * 0.020;
        q.x += wob * 0.05 * depth;
    }
    if (p.y < foot) s = vec2(p.x + wob * 0.012, 2.0 * foot - p.y);

    // ---- the night, and its stars
    float up = q.y - HZ;
    vec3 c = mix(vec3(0.050, 0.105, 0.225), vec3(0.018, 0.024, 0.090), rise(0.0, 0.45, up)) + amb * 0.10 * fall(up * 5.0);
    float g = 0.0, star = 0.0;
    {
        vec2 k = floor(q * 42.0);
        float r = h2(k + 300.0);
        star = step(0.925, r) * bell(length(fract(q * 42.0) - 0.25 - 0.5 * fract(vec2(r * 971.0, r * 613.0))) * 4.6) * (0.45 + 9.0 * (r - 0.925)) * (0.65 + 0.35 * sin(TAU * fract(u_time * 0.23 + r * 31.0)));
        // the Big Dipper
        vec2 b = (q - vec2(-0.30, 0.345)) / 0.115;
        float d = min(min(min(length(b - vec2(-1.55, 0.30)), length(b - vec2(-0.95, 0.42))), min(length(b - vec2(-0.48, 0.20)), length(b - vec2(0.00, 0.02)))),
                      min(min(length(b - vec2(0.10, -0.42)), length(b - vec2(0.78, -0.50))), length(b - vec2(0.92, 0.06))));
        star = max(star, 1.3 * bell(d * 22.0));
        // a falling star
        float st = fract(u_time / 71.0) * 71.0 - 20.0;
        vec2 at = vec2(0.30, 0.47) + vec2(-0.46, -0.16) * st, l = line(q, at, at + vec2(0.46, 0.16) * 0.20);
        star += step(0.0, st) * rise(1.25, 0.6, st) * bell(l.x * 260.0) * (1.0 - l.y) * 1.4;
    }

    // ---- the northern lights. Each curtain hangs from the sky like cloth: a sharp hem below, long rays above that
    // draw together towards a point high overhead. Where the cloth turns edge on to us, it shines brighter.
    vec3 au = vec3(0.0);
    float u = (q.x - 0.10) / (1.55 - q.y) * 1.55;
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float w = u * (1.25 + 0.35 * fi) + 17.0 * fi, t = clock(0.021 + 0.007 * fi);
        // the line of the hem, and how steeply it runs here
        float n0 = vnoise(vec2(w + t, t * 1.7 + 5.0 * fi)), n1 = vnoise(vec2(w + t + 0.05, t * 1.7 + 5.0 * fi));
        float f0 = sin(w * 5.0 + 6.0 * n0 + 2.0 * wave(37.0 + 9.0 * fi, 0.1 * fi)), f1 = sin((w + 0.05) * 5.0 + 6.0 * n1 + 2.0 * wave(37.0 + 9.0 * fi, 0.1 * fi));
        float swing = 0.040 + 0.020 * fi;
        float hem = 0.075 + 0.070 * fi + (0.16 + 0.05 * fi) * (n0 - 0.42) + swing * f0;
        float slope = abs((0.16 + 0.05 * fi) * (n1 - n0) + swing * (f1 - f0)) / 0.05;
        float v = (up - hem) / (0.10 + 0.075 * fi + 0.10 * flare);
        if (v < -0.35 || v > 6.0) continue;
        // rays run along the cloth, quicker when it flares
        float run = clock(0.42 + 0.13 * fi);
        float ray = vnoise(vec2(u * 26.0 + 9.0 * n0 + run, 3.0 * fi + clock(0.30))), fine = vnoise(vec2(u * 71.0 + 14.0 * n0 - clock(0.71 + 0.22 * fi), 7.0 * fi));
        float lit = (0.16 + 1.25 * ray * ray + 0.55 * fine * ray) * (0.50 + 0.70 * min(slope, 1.6));
        // whole stretches of it fade and return
        lit *= rise(0.16, 0.56, vnoise(vec2(w * 0.8 - t * 2.0, 40.0 + 9.0 * fi + t * 2.3)) + 0.16 * flare);
        float tall = 0.75 + 0.9 * ray;
        float hemline = rise(-0.10, 0.06, v), drop = 0.72 * fall(max(v, 0.0) * 2.3 / tall) + 0.40 * fall(max(v, 0.0) * 0.80 / tall) * rise(6.0, 4.0, v);
        vec3 hue = mix(body, crown * 1.9, rise(0.30, 1.30, v / tall));
        hue = mix(hue, vec3(1.00, 0.32, 0.62), 0.75 * flare * bell((v - 0.02) / 0.10));       // the rosy hem of a flare
        au += hue * lit * hemline * drop * (0.95 - 0.10 * fi) * (1.0 + 0.55 * bell((v - 0.07) / 0.10));
        au += body * 0.055 * bell((v - 0.3) / 0.9) * rise(-0.35, 0.10, v);                                           // the haze about it
    }
    au *= power;
    float al = max(au.r, max(au.g, au.b));
    c += star * vec3(0.86, 0.92, 1.0) * clamp(1.0 - al * 0.8, 0.15, 1.0) + au / (1.0 + (0.32 + 0.22 * flare) * al);
    g = 0.24 * min(al, 1.3) + 0.4 * min(star, 1.0);

    // ---- the hills across the lake, their snow lit from above, then the dark line of the far woods
    float ridge = 0.030 + 0.085 * vnoise(vec2(q.x * 3.1 + 20.0, 3.0)) + 0.028 * vnoise(vec2(q.x * 11.0, 8.0));
    float a = edge(ridge - up);
    // gullies run down from the crest, bright on one flank and dark on the other
    float gul = vnoise(vec2(q.x * 26.0 + up * 30.0, up * 9.0)) * 0.65 + 0.35 * vnoise(vec2(q.x * 58.0 - up * 50.0, up * 30.0));
    float snowy = rise(0.36, 0.60, gul) * rise(0.095, 0.0, ridge - up);
    c = mix(c, vec3(0.040, 0.065, 0.150) + amb * 0.05 + (vec3(0.09, 0.13, 0.22) + amb * 0.32) * snowy, a); g *= 1.0 - a;
    float tu = q.x * 62.0, tr = h1(floor(tu) + 900.0);
    float wood = 0.012 + 0.020 * vnoise(vec2(q.x * 7.0, 60.0)) + 0.022 * tr * (1.0 - 2.0 * abs(fract(tu) - 0.5));
    a = edge(wood - up);
    c = mix(c, vec3(0.012, 0.026, 0.050) + amb * 0.035, a); g *= 1.0 - a;
    {
        // the lights of a village far along the shore
        float vu = q.x * 46.0, vr = h1(floor(vu) + 77.0);
        float vl = step(0.55, vr) * step(abs(q.x + 0.29), 0.10) * bell((fract(vu) - 0.5) * 3.2) * bell((up - 0.008 - 0.010 * fract(vr * 9.0)) * 260.0);
        // the night train: a string of lit windows behind its headlamp
        float tt = fract(u_time / TRAIN) * TRAIN - 60.0, nose = -1.0 + 0.045 * tt, tx = nose - q.x;
        float on = step(0.0, tt) * step(nose, 2.0);
        float win = step(0.022, tx) * step(tx, 0.46) * rise(0.40, 0.25, abs(fract(tx / 0.0180) - 0.5)) * step(0.12, fract(tx / 0.108)) * bell((up - 0.010) * 210.0);
        float head = bell(length(vec2(tx, (up - 0.009) * 1.4)) * 120.0) + 0.45 * bell((up - 0.009) * 170.0) * fall(-tx * 22.0) * step(tx, 0.0);
        vl = max(vl * 0.8, on * max(win * 0.95, head));
        c = mix(c, LAMP * 1.15, min(vl, 1.0)); g = max(g, vl * 0.7);
    }

    // ---- the ice: darker than the sky, windblown snow lying across it, pale cracks
    float near = rise(0.0, 0.30, depth);
    if (depth > 0.0) {
        c = c * mix(0.74, 0.60, near) + vec3(0.010, 0.022, 0.045); g *= 0.55;
        float drift = vnoise(vec2(fl.x * 1.3 + 4.0, fl.y * 1.5)) * 0.65 + 0.35 * vnoise(vec2(fl.x * 4.5, fl.y * 4.0));
        float lie = rise(0.60, 0.70, drift);
        c = mix(c, vec3(0.13, 0.19, 0.33) + amb * 0.30, lie * 0.75); g *= 1.0 - lie;
        float cr = abs(vnoise(fl * vec2(1.7, 1.1) + 30.0) + 0.16 * vnoise(fl * 6.0) - 0.58), cs = abs(vnoise(fl * vec2(0.9, 2.1) + 70.0) + 0.16 * vnoise(fl * 7.0 + 9.0) - 0.58);
        float crack = max(bell(cr * (74.0 - 14.0 * near)), 0.7 * bell(cs * (90.0 - 14.0 * near))) * (1.0 - lie) * rise(0.015, 0.09, depth);
        c += (vec3(0.16, 0.24, 0.34) + amb * 0.22) * crack;
    }

    // ---- the near shores: snow, then firs, each mirrored at its own edge
    float dim = mix(1.0, 0.52, ice);
    float top = HZ + 0.034 * land + 0.010 * vnoise(vec2(p.x * 9.0, 90.0)) * land;
    a = edge(top - s.y) * step(0.03, land);
    float roll = vnoise(vec2(s.x * 9.0, s.y * 42.0));
    vec3 snow = vec3(0.12, 0.17, 0.33) + amb * (0.17 + 0.26 * roll);
    // the windows throw their light out over the snow
    vec2 cb = vec2(0.500, -0.150);
    float pool = bell((s.x - cb.x + 0.03) / 0.21) * bell((s.y - cb.y + 0.02) / 0.075);
    snow += LAMP * 0.62 * pool * (0.55 + 0.45 * roll);
    c = mix(c, snow * dim, a); g *= 1.0 - a;
    for (int i = 0; i < 9; i++) {
        float fi = float(i), r = h1(fi * 3.1 + 12.0);
        // five behind the cabin, four on the left
        vec2 at = i < 5 ? vec2(0.27 + 0.135 * fi + 0.05 * r, HZ + 0.012) : vec2(-0.93 + 0.092 * (fi - 5.0) + 0.02 * r, HZ - 0.006 * (8.0 - fi));
        float h = i < 5 ? 0.20 + 0.13 * r + 0.035 * fi : 0.40 - 0.075 * (fi - 5.0) + 0.05 * r;
        vec2 f = fir(s - at, h, fi * 17.0);
        float side = clamp(0.5 - (s.x - at.x) / h * 3.0 * (i < 5 ? 1.0 : -1.0), 0.0, 1.0);
        vec3 fc = vec3(0.014, 0.034, 0.050) + amb * 0.05 + (vec3(0.10, 0.15, 0.28) + amb * 0.36) * f.y * (0.35 + 0.65 * side);
        c = mix(c, fc * dim, f.x); g *= 1.0 - f.x;
    }

    // ---- smoke from the chimney, leaning with the air and catching the light of the sky
    {
        float sy = s.y - (cb.y + 0.268), sx = s.x - (cb.x + 0.105);
        if (sy > 0.0 && sy < 0.42) {
            float mid = 0.035 * sin(sy * 13.0 - TAU * fract(u_time * 0.045)) * rise(0.0, 0.2, sy) + 0.32 * sy * sy;
            float wide = 0.010 + 0.13 * sy;
            float puff = vnoise(vec2(sx * 26.0 / (1.0 + 4.0 * sy), sy * 21.0 - clock(0.85))) * 0.6 + 0.4 * vnoise(vec2(sx * 60.0, sy * 48.0 - clock(1.7)));
            float sm = bell((sx - mid) / wide) * rise(0.18, 0.62, puff) * rise(0.42, 0.10, sy) * 0.72;
            c = mix(c, (vec3(0.24, 0.28, 0.42) + amb * 0.26 + LAMP * 0.30 * fall(sy * 26.0)) * dim, sm); g *= 1.0 - sm;
        }
    }

    // ---- the cabin
    vec2 b = s - cb;
    if (abs(b.x) < 0.245 && b.y > -0.02 && b.y < 0.285) {
        float glow = 0.0;
        // chimney of field stones with a cap of snow
        a = edge(box(b - vec2(0.105, 0.215), vec2(0.021, 0.052)));
        vec3 k = mix(vec3(0.13, 0.12, 0.15), vec3(0.25, 0.23, 0.25), h2(floor(b * vec2(62.0, 72.0)) + 9.0)) + amb * 0.05;
        k = mix(k, snow * 1.25, edge(b.y - 0.257));
        c = mix(c, k * dim, a); g *= 1.0 - a;
        // log walls: round logs, dark between them, their ends crossing at the corners
        float lg = fract(b.y * 58.0), corner = step(0.183, abs(b.x));
        a = edge(box(b - vec2(0.0, 0.055), vec2(0.196 + 0.006 * step(0.5, fract(b.y * 29.0)), 0.060)));
        k = vec3(0.25, 0.135, 0.075) * (0.42 + 0.95 * lg * (1.6 - lg)) * mix(1.0, 1.35, corner) + amb * 0.025;
        // two windows with a cross of bars and a curtain at each side, and a door with a small pane
        vec2 w = vec2(abs(b.x + 0.050) - 0.070, b.y - 0.060);
        float pane = box(w, vec2(0.036, 0.030)), door = box(b - vec2(0.110, 0.040), vec2(0.026, 0.042));
        k += LAMP * 0.30 * fall(-pane * 42.0) * step(pane, 0.0);
        k = mix(k, vec3(0.42, 0.29, 0.19) + LAMP * 0.18, edge(pane + 0.0085));
        float bars = max(bell(w.x * 330.0), bell((w.y - 0.002) * 260.0)), drape = rise(0.017, 0.030, abs(w.x) + 0.18 * w.y);
        vec3 room = mix(vec3(1.00, 0.74, 0.34), vec3(1.00, 0.55, 0.20), rise(0.0, 0.03, abs(w.y + 0.004))) * (0.97 + 0.03 * wave(3.1, 0.0) * wave(1.7, 0.4));
        // someone passes behind the left window now and then
        float who = (fract(u_time / 59.0) - 0.5) * 1.7 + 0.120;
        room *= 1.0 - 0.72 * step(b.x, -0.05) * max(edge(0.0105 - length(b + vec2(who, -0.066))), edge(box(b + vec2(who, -0.036), vec2(0.0145, 0.021))));
        room = mix(room, vec3(0.80, 0.20, 0.12), 0.65 * drape) * (1.0 - 0.75 * bars);
        float on = edge(pane); k = mix(k, room, on); glow = max(glow, on * 0.55 * (1.0 - bars));
        k = mix(k, vec3(0.46, 0.11, 0.09) * (0.80 + 0.25 * step(0.5, fract(b.x * 95.0))), edge(door));
        on = edge(box(b - vec2(0.110, 0.062), vec2(0.011, 0.010))); k = mix(k, LAMP, on); glow = max(glow, on * 0.5);
        // a wreath on the door
        k = mix(k, vec3(0.10, 0.42, 0.18), bell((length((b - vec2(0.110, 0.036)) * vec2(1.0, 1.0)) - 0.010) * 330.0));
        // firewood stacked against the wall
        vec2 lw = fract(b * vec2(62.0, 62.0) + vec2(0.5 * step(0.5, fract(b.y * 31.0)), 0.0)) - 0.5;
        on = edge(min(box(b - vec2(0.166, 0.014), vec2(0.026, 0.030)), 1.0)); k = mix(k, vec3(0.52, 0.33, 0.18) * (1.15 - 1.7 * length(lw)), on);
        c = mix(c, k * dim, a); g = mix(g, glow * dim, a);
        // the roof, thick with snow, icicles under the eave
        float ry = (b.y - 0.108) / 0.096, over = 0.232 - 0.050 * ry;
        a = edge(min(over - abs(b.x), min(b.y - 0.108, 0.204 + 0.006 * vnoise(vec2(b.x * 40.0, 2.0)) - b.y)));
        k = (vec3(0.17, 0.23, 0.42) + amb * (0.30 + 0.34 * ry + 0.18 * vnoise(b * vec2(24.0, 60.0)))) * (1.0 - 0.30 * bell((ry - 0.02) * 9.0));
        c = mix(c, k * dim, a); g *= 1.0 - a;
        float iu = b.x * 78.0, il = 0.007 + 0.014 * h1(floor(iu) + 50.0);
        a = edge(il * (1.0 - 2.0 * abs(fract(iu) - 0.5)) - (0.108 - b.y)) * step(b.y, 0.109) * step(abs(b.x), 0.226);
        c = mix(c, (vec3(0.34, 0.44, 0.60) + amb * 0.25) * dim, a * 0.8);
        // old coloured bulbs on a sagging wire
        float bu = (b.x + 0.225) / 0.0322, bi = floor(bu), sag = 0.0945 - 0.010 * abs(sin(b.x / 0.0966 * 3.14159));
        vec3 bc = mod(bi, 4.0) < 0.5 ? vec3(1.0, 0.16, 0.12) : mod(bi, 4.0) < 1.5 ? vec3(1.0, 0.74, 0.14) : mod(bi, 4.0) < 2.5 ? vec3(0.16, 1.0, 0.36) : vec3(0.25, 0.48, 1.0);
        a = bell(length(vec2((fract(bu) - 0.5) * 0.0322, (b.y - sag) * 0.85)) * 165.0) * step(abs(b.x), 0.225) * (0.80 + 0.20 * wave(5.0 + 2.0 * mod(bi, 3.0), h1(bi)));
        c = mix(c, bc * 1.1 * dim, min(a * 1.3, 1.0)); g = max(g, a * dim);
    }

    // ---- a snowman beside it
    {
        vec2 o = s - vec2(0.205, -0.182);
        if (abs(o.x) < 0.06 && o.y > -0.02 && o.y < 0.13) {
            float d = min(min(length(o - vec2(0.0, 0.022)) - 0.030, length(o - vec2(0.0, 0.062)) - 0.0215), length(o - vec2(0.0, 0.093)) - 0.0155);
            vec3 k = vec3(0.30, 0.38, 0.56) + amb * 0.30 + LAMP * 0.45 * rise(-0.01, 0.03, o.x);
            k = mix(k, vec3(0.80, 0.14, 0.12), edge(box(o - vec2(0.0, 0.079), vec2(0.017, 0.0045))));
            a = edge(-d); c = mix(c, k * dim, a); g *= 1.0 - a;
            a = max(edge(box(o - vec2(0.0, 0.106), vec2(0.018, 0.003))), edge(box(o - vec2(0.0, 0.116), vec2(0.0115, 0.011))));
            c = mix(c, vec3(0.03, 0.03, 0.05) * dim, a);
        }
    }

    // ---- out on the ice: someone with a child, a dog, a lantern, all looking up
    {
        vec2 o = p - vec2(-0.165, -0.318);
        o.x += wob * 0.010 * step(o.y, 0.0);
        float under = step(o.y, 0.0), fd = mix(1.0, 0.42, under);
        o.y = abs(o.y);
        // the pool of lantern light
        vec2 lp = vec2(0.098, 0.020);
        float flick = 0.94 + 0.06 * wave(1.3, 0.0) * wave(0.83, 0.2);
        float shine = bell(length((p - vec2(-0.067, -0.322)) * vec2(1.0, 2.7)) / 0.135);
        c += LAMP * 0.50 * shine * flick * step(p.y, foot + 0.02) * (0.6 + 0.8 * vnoise(fl * 6.0));
        if (abs(o.x) < 0.19 && o.y < 0.20) {
            float warm = fall(length(o - lp) * 13.0) * flick;
            vec3 rim = amb * 0.55;
            // the grown-up: boots, trousers, a long red coat, a knitted hat; one arm round the child
            float bre = 0.0010 * wave(4.3, 0.0);
            float leg = max(0.0110 - abs(abs(o.x + 0.004) - 0.0122), -1.0);
            a = edge(min(leg, 0.075 - o.y));
            c = mix(c, (vec3(0.10, 0.15, 0.30) + LAMP * 0.40 * warm) * fd, a); g *= 1.0 - a;
            float cw = 0.0315 - 0.10 * max(o.y - 0.058, 0.0) + 0.008 * rise(0.075, 0.055, o.y) - 0.9 * max(o.y - 0.128, 0.0);
            a = edge(min(cw - abs(o.x + 0.004), min(o.y - 0.050, 0.146 + bre - o.y)));
            float plaid = 0.78 + 0.22 * step(0.5, fract(o.x * 62.0)) + 0.18 * step(0.5, fract(o.y * 50.0));
            c = mix(c, (vec3(0.40, 0.060, 0.055) * plaid + LAMP * vec3(0.9, 0.5, 0.5) * 0.75 * warm + rim * rise(0.012, 0.030, abs(o.x + 0.004)) * 0.7) * fd, a); g *= 1.0 - a;
            vec2 ar = line(o, vec2(0.020, 0.126), vec2(0.045, 0.088));
            a = edge(0.0095 - ar.x); c = mix(c, (vec3(0.46, 0.075, 0.065) + LAMP * 0.45 * warm) * fd, a);
            vec2 hd = o - vec2(-0.004, 0.158 + bre);
            a = edge(0.0155 - length(hd * vec2(1.0, 0.92))); c = mix(c, (mix(vec3(0.22, 0.13, 0.09), vec3(0.72, 0.68, 0.58), step(-0.003, hd.y)) + rim * 0.45 * rise(0.0, 0.015, hd.y)) * fd, a); g *= 1.0 - a;
            a = edge(0.0058 - length(hd - vec2(0.0, 0.0195))); c = mix(c, (vec3(0.80, 0.76, 0.66) + rim * 0.3) * fd, a);
            // the child: a yellow snowsuit, a blue hat; now and then an arm goes up to point
            float pt = fract(u_time / 27.0) * 27.0, aim = rise(9.0, 10.2, pt) * rise(17.0, 15.8, pt);
            vec2 k = o - vec2(0.050, 0.0);
            a = max(edge(min(0.0072 - abs(abs(k.x) - 0.0085), 0.040 - k.y)), edge(min(0.0205 - 0.12 * max(k.y - 0.04, 0.0) - abs(k.x), min(k.y - 0.026, 0.080 - k.y))));
            vec2 ha = mix(vec2(0.026, 0.040), vec2(0.034, 0.118), aim);
            a = max(a, edge(0.0070 - line(k, vec2(0.014, 0.072), ha).x));
            c = mix(c, (vec3(0.62, 0.42, 0.09) + LAMP * 0.75 * warm + rim * 0.4 * rise(0.008, 0.02, abs(k.x))) * fd, a); g *= 1.0 - a;
            vec2 kh = k - vec2(0.0, 0.092);
            a = edge(0.0140 - length(kh)); c = mix(c, (vec3(0.13, 0.28, 0.62) + rim * 0.4 + LAMP * 0.2 * warm) * fd, a); g *= 1.0 - a;
            a = edge(0.0060 - length(kh - vec2(0.0, 0.0165))); c = mix(c, (vec3(0.85, 0.86, 0.90)) * fd, a);
            // the dog, sitting, its tail sweeping the ice
            vec2 dg = o - vec2(-0.072, 0.0);
            float dd = min(length((dg - vec2(-0.004, 0.020)) * vec2(0.86, 1.0)) - 0.0205, line(dg, vec2(0.004, 0.026), vec2(0.010, 0.050)).x - 0.0150);
            dd = min(dd, min(length(dg - vec2(0.012, 0.066)) - 0.0140, line(dg, vec2(0.014, 0.066), vec2(0.031, 0.072)).x - 0.0068));
            dd = min(dd, min(line(dg, vec2(0.003, 0.072), vec2(-0.004, 0.056)).x - 0.0055, line(dg, vec2(0.018, 0.010), vec2(0.022, 0.004)).x - 0.0065));
            dd = min(dd, line(dg, vec2(-0.018, 0.010), vec2(-0.046, 0.020 + 0.009 * wave(1.1, 0.0) * rise(0.2, 0.6, wave(13.0, 0.0)))).x - 0.0055);
            a = edge(-dd); c = mix(c, (mix(vec3(0.44, 0.27, 0.12), vec3(0.74, 0.60, 0.42), rise(0.006, 0.016, dg.x) * rise(0.06, 0.03, dg.y)) + LAMP * 0.55 * warm + rim * 0.35 * rise(-0.008, 0.0, dd)) * fd, a); g *= 1.0 - a;
            // the lantern
            vec2 ln = o - lp;
            a = edge(0.012 - length(ln * vec2(1.0, 0.72))); c = mix(c, vec3(1.0, 0.82, 0.42) * flick * mix(1.0, 0.7, under), a); g = max(g, a * 0.9);
            a = max(edge(box(ln - vec2(0.0, 0.0185), vec2(0.010, 0.0035))), edge(box(ln + vec2(0.0, 0.0180), vec2(0.012, 0.0032))));
            a = max(a, bell((length(ln - vec2(0.0, 0.024)) - 0.0125) * 330.0) * step(0.024, ln.y));
            c = mix(c, vec3(0.10, 0.07, 0.06), a); g *= 1.0 - a;
        }
    }

    // ---- the bank at our feet: deep snow with glints in it, dry reeds, and a tall fir at the left edge
    float by = -0.440 + 0.085 * rise(0.25, 0.95, abs(nr.x + 0.05)) + 0.018 * vnoise(vec2(nr.x * 5.0 + 3.0, 4.0));
    {
        float ru = nr.x * 42.0, rr = h1(floor(ru) + 600.0);
        float lean = (rr - 0.5) * 0.35 * (nr.y - by) + 0.0025 * wave(7.0, rr) * rise(0.0, 0.08, nr.y - by);
        float reed = step(0.60, rr) * step(0.30, abs(nr.x - 0.12)) * edge(0.0022 - abs((fract(ru) - 0.5) / 42.0 - lean)) * edge(by + 0.035 + 0.075 * fract(rr * 17.0) - nr.y);
        c = mix(c, vec3(0.20, 0.17, 0.16) + amb * 0.10, reed * 0.9); g *= 1.0 - reed;
    }
    a = edge(by - nr.y);
    float dune = vnoise(vec2(nr.x * 7.0 + nr.y * 9.0, nr.y * 34.0));
    vec3 bank = vec3(0.090, 0.135, 0.270) + amb * (0.10 + 0.34 * rise(0.35, 0.85, dune) + 0.30 * bell((by - nr.y) / 0.013));
    vec2 gk = floor(nr * vec2(120.0, 90.0));
    float gr = h2(gk + 40.0);
    bank += step(0.982, gr) * 0.75 * max(wave(4.0 + 3.0 * fract(gr * 71.0), gr * 57.0), 0.0);
    c = mix(c, bank, a); g *= 1.0 - a;
    vec2 f = fir(nr - vec2(-0.88, -0.60), 1.42, 5.0);
    c = mix(c, vec3(0.010, 0.022, 0.036) + amb * 0.03 + (vec3(0.10, 0.15, 0.29) + amb * 0.40) * f.y * rise(-1.0, -0.62, nr.x), f.x); g *= 1.0 - f.x;

    return vec4(clamp(c, 0.0, 1.4), clamp(g, 0.0, 1.0));
}
